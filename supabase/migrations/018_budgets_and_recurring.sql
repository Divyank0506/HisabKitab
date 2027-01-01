-- ============================================================================
-- 018: Monthly Category Budgets (TXN_Budget) & Recurring Rules (TXN_RecurringRule)
-- ============================================================================
-- Rules enforced (SCHEMA_AND_SP_RULES.md):
--   * 3-letter module prefix: TXN_
--   * PascalCase quoted identifiers, int identity PK
--   * Audit columns: CreatedByUserID, Created, ModifiedByUserID, Modified
--   * SPs: PR_<TableName>_<Operation>
--   * No DISTINCT + GROUP BY in a single SP, no inner subqueries
-- ============================================================================

-- 1. Monthly Category Budgets
create table if not exists public."TXN_Budget" (
  "BudgetID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "CategoryID" int not null references public."TXN_Category"("CategoryID") on delete cascade,
  "MonthlyLimit" numeric(14, 2) not null check ("MonthlyLimit" > 0),
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now(),
  unique ("UserID", "CategoryID")
);

create or replace function public."PR_TXN_Budget_SelectByUser"(
  p_Token text
)
returns setof public."TXN_Budget"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select b.*
  from public."TXN_Budget" b
  where b."UserID" = v_UserID
  order by b."BudgetID" asc;
end;
$$;

create or replace function public."PR_TXN_Budget_Upsert"(
  p_Token text,
  p_CategoryID int,
  p_MonthlyLimit numeric
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_BudgetID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_MonthlyLimit is null or p_MonthlyLimit <= 0 then
    raise exception 'VALIDATION: Budget limit must be positive';
  end if;

  insert into public."TXN_Budget" (
    "UserID", "CategoryID", "MonthlyLimit", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_CategoryID, p_MonthlyLimit, v_UserID, v_UserID
  )
  on conflict ("UserID", "CategoryID") do update
    set "MonthlyLimit" = excluded."MonthlyLimit",
        "ModifiedByUserID" = v_UserID,
        "Modified" = now()
  returning "BudgetID" into v_BudgetID;

  return v_BudgetID;
end;
$$;

create or replace function public."PR_TXN_Budget_Delete"(
  p_Token text,
  p_BudgetID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  delete from public."TXN_Budget"
   where "BudgetID" = p_BudgetID
     and "UserID" = v_UserID;

  return true;
end;
$$;

-- 2. Recurring Entry Templates (Rent, Wi-Fi, Bills, SIP Dates)
create table if not exists public."TXN_RecurringRule" (
  "RecurringRuleID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "Title" text not null,
  "TransactionKind" text not null check ("TransactionKind" in ('income', 'expense')),
  "AccountID" int not null references public."ACC_Account"("AccountID") on delete cascade,
  "CategoryID" int references public."TXN_Category"("CategoryID") on delete set null,
  "Amount" numeric(14, 2) not null check ("Amount" > 0),
  "DayOfMonth" int not null check ("DayOfMonth" between 1 and 28),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create or replace function public."PR_TXN_RecurringRule_SelectByUser"(
  p_Token text
)
returns setof public."TXN_RecurringRule"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select r.*
  from public."TXN_RecurringRule" r
  where r."UserID" = v_UserID
  order by r."DayOfMonth" asc, r."Title" asc;
end;
$$;

create or replace function public."PR_TXN_RecurringRule_Insert"(
  p_Token text,
  p_Title text,
  p_TransactionKind text,
  p_AccountID int,
  p_Amount numeric,
  p_DayOfMonth int,
  p_CategoryID int default null,
  p_Note text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_RuleID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_Amount is null or p_Amount <= 0 then
    raise exception 'VALIDATION: Amount must be positive';
  end if;

  insert into public."TXN_RecurringRule" (
    "UserID", "Title", "TransactionKind", "AccountID", "CategoryID",
    "Amount", "DayOfMonth", "Note", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, trim(p_Title), p_TransactionKind, p_AccountID, p_CategoryID,
    p_Amount, greatest(1, least(28, p_DayOfMonth)), nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "RecurringRuleID" into v_RuleID;

  return v_RuleID;
end;
$$;

create or replace function public."PR_TXN_RecurringRule_Delete"(
  p_Token text,
  p_RecurringRuleID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  delete from public."TXN_RecurringRule"
   where "RecurringRuleID" = p_RecurringRuleID
     and "UserID" = v_UserID;

  return true;
end;
$$;
