-- ============================================================================
-- 012: Credit Card Account Type, Limit, Billing Cycle & EMI Tracker
-- ============================================================================
-- Rules enforced (SCHEMA_AND_SP_RULES.md):
--   * 3-letter module prefix: CRD_CreditCardEmi
--   * PascalCase table/column names, int identity <Entity>ID PK
--   * Audit columns: CreatedByUserID, Created, ModifiedByUserID, Modified
--   * SPs: PR_<TableName>_<Operation>
--   * No DISTINCT + GROUP BY in a single SP, no inner subqueries
-- ============================================================================

-- 1. Extend ACC_Account to allow 'credit_card' + Limit / BillingDay / DueDay
do $$
declare
  v_ConstraintName text;
begin
  select c.conname
    into v_ConstraintName
  from pg_constraint c
  where c.conrelid = 'public."ACC_Account"'::regclass
    and c.contype = 'c'
    and pg_get_constraintdef(c.oid) ilike '%AccountType%';

  if v_ConstraintName is not null then
    execute format('alter table public."ACC_Account" drop constraint %I', v_ConstraintName);
  end if;
end;
$$;

alter table public."ACC_Account"
  add constraint acc_account_type_check
  check ("AccountType" in ('cash', 'bank', 'upi', 'shop_cash', 'broker', 'credit_card', 'other'));

alter table public."ACC_Account"
  add column if not exists "CreditLimit" numeric(14, 2) default null check ("CreditLimit" is null or "CreditLimit" >= 0),
  add column if not exists "BillingDay" int default null check ("BillingDay" is null or ("BillingDay" between 1 and 28)),
  add column if not exists "DueDay" int default null check ("DueDay" is null or ("DueDay" between 1 and 28));

-- 2. Update PR_ACC_Account_Insert & PR_ACC_Account_Update (drop old overloads cleanly)
drop function if exists public."PR_ACC_Account_Insert"(text, text, text, numeric);
drop function if exists public."PR_ACC_Account_Update"(text, int, text, text, numeric);
drop function if exists public."PR_ACC_Account_Update"(text, int, text, text);

create or replace function public."PR_ACC_Account_Insert"(
  p_Token text,
  p_AccountName text,
  p_AccountType text,
  p_Balance numeric default 0,
  p_CreditLimit numeric default null,
  p_BillingDay int default null,
  p_DueDay int default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_AccountID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  insert into public."ACC_Account" (
    "UserID", "AccountName", "AccountType", "Balance",
    "CreditLimit", "BillingDay", "DueDay",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, trim(p_AccountName), p_AccountType, coalesce(p_Balance, 0),
    p_CreditLimit, p_BillingDay, p_DueDay,
    v_UserID, v_UserID
  )
  returning "AccountID" into v_AccountID;

  return v_AccountID;
end;
$$;

create or replace function public."PR_ACC_Account_Update"(
  p_Token text,
  p_AccountID int,
  p_AccountName text,
  p_AccountType text,
  p_Balance numeric default null,
  p_CreditLimit numeric default null,
  p_BillingDay int default null,
  p_DueDay int default null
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

  update public."ACC_Account"
     set "AccountName" = trim(p_AccountName),
         "AccountType" = p_AccountType,
         "Balance" = coalesce(p_Balance, "Balance"),
         "CreditLimit" = case when p_AccountType = 'credit_card' then p_CreditLimit else null end,
         "BillingDay" = case when p_AccountType = 'credit_card' then p_BillingDay else null end,
         "DueDay" = case when p_AccountType = 'credit_card' then p_DueDay else null end,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return true;
end;
$$;

-- 3. Create CRD_CreditCardEmi table
create table if not exists public."CRD_CreditCardEmi" (
  "CreditCardEmiID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "AccountID" int not null references public."ACC_Account"("AccountID") on delete cascade,
  "Title" text not null,
  "PersonName" text,
  "IsForFriend" boolean not null default false,
  "PrincipalAmount" numeric(14, 2) not null check ("PrincipalAmount" > 0),
  "MonthlyAmount" numeric(14, 2) not null check ("MonthlyAmount" > 0),
  "InterestAndGstPerMonth" numeric(12, 2) not null default 0 check ("InterestAndGstPerMonth" >= 0),
  "TenureMonths" int not null check ("TenureMonths" > 0),
  "PaidMonths" int not null default 0 check ("PaidMonths" >= 0),
  "StartDate" date not null default current_date,
  "Status" text not null default 'active' check ("Status" in ('active', 'closed')),
  "LinkedPersonLedgerID" int references public."LDG_PersonLedger"("PersonLedgerID") on delete set null,
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index if not exists idx_crd_emi_user_account
  on public."CRD_CreditCardEmi"("UserID", "AccountID");

-- 4. Stored Procedures for CRD_CreditCardEmi
create or replace function public."PR_CRD_CreditCardEmi_SelectByUser"(
  p_Token text
)
returns setof public."CRD_CreditCardEmi"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select e.*
  from public."CRD_CreditCardEmi" e
  where e."UserID" = v_UserID
  order by e."Status" asc, e."StartDate" desc;
end;
$$;

create or replace function public."PR_CRD_CreditCardEmi_Insert"(
  p_Token text,
  p_AccountID int,
  p_Title text,
  p_PrincipalAmount numeric,
  p_MonthlyAmount numeric,
  p_TenureMonths int,
  p_InterestAndGstPerMonth numeric default 0,
  p_PaidMonths int default 0,
  p_StartDate date default current_date,
  p_IsForFriend boolean default false,
  p_PersonName text default null,
  p_Note text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_EmiID int;
  v_OwnerCheck int;
  v_Status text;
  v_LedgerID int := null;
  v_TotalRepay numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Credit card account not found';
  end if;

  if p_PrincipalAmount is null or p_PrincipalAmount <= 0 then
    raise exception 'VALIDATION: Principal amount must be positive';
  end if;

  if p_MonthlyAmount is null or p_MonthlyAmount <= 0 then
    raise exception 'VALIDATION: Monthly EMI amount must be positive';
  end if;

  if p_TenureMonths is null or p_TenureMonths <= 0 then
    raise exception 'VALIDATION: Tenure must be at least 1 month';
  end if;

  if coalesce(p_PaidMonths, 0) >= p_TenureMonths then
    v_Status := 'closed';
  else
    v_Status := 'active';
  end if;

  -- If this EMI is for a friend, optionally link a To Receive entry in People Ledger
  -- (p_AdjustBalance = false so card balance isn't double-counted!)
  if coalesce(p_IsForFriend, false) = true and nullif(trim(p_PersonName), '') is not null then
    v_TotalRepay := p_MonthlyAmount * p_TenureMonths;
    insert into public."LDG_PersonLedger" (
      "UserID", "PersonName", "Direction", "PrincipalAmount",
      "SettledAmount", "AccountID", "OccurredAt", "Status", "Note",
      "CreatedByUserID", "ModifiedByUserID"
    ) values (
      v_UserID, trim(p_PersonName), 'lent_to_them', v_TotalRepay,
      least(v_TotalRepay, coalesce(p_PaidMonths, 0) * p_MonthlyAmount),
      p_AccountID, coalesce(p_StartDate, current_date)::timestamptz,
      case when coalesce(p_PaidMonths, 0) >= p_TenureMonths then 'settled'
           when coalesce(p_PaidMonths, 0) > 0 then 'partial'
           else 'open' end,
      concat('Credit Card EMI: ', trim(p_Title)),
      v_UserID, v_UserID
    )
    returning "PersonLedgerID" into v_LedgerID;
  end if;

  insert into public."CRD_CreditCardEmi" (
    "UserID", "AccountID", "Title", "PersonName", "IsForFriend",
    "PrincipalAmount", "MonthlyAmount", "InterestAndGstPerMonth",
    "TenureMonths", "PaidMonths", "StartDate", "Status",
    "LinkedPersonLedgerID", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_AccountID, trim(p_Title), nullif(trim(p_PersonName), ''), coalesce(p_IsForFriend, false),
    p_PrincipalAmount, p_MonthlyAmount, coalesce(p_InterestAndGstPerMonth, 0),
    p_TenureMonths, least(p_TenureMonths, greatest(0, coalesce(p_PaidMonths, 0))),
    coalesce(p_StartDate, current_date), v_Status,
    v_LedgerID, nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "CreditCardEmiID" into v_EmiID;

  return v_EmiID;
end;
$$;

create or replace function public."PR_CRD_CreditCardEmi_MarkPaid"(
  p_Token text,
  p_CreditCardEmiID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_Tenure int;
  v_Paid int;
  v_NewPaid int;
  v_NewStatus text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select e."TenureMonths", e."PaidMonths"
    into v_Tenure, v_Paid
  from public."CRD_CreditCardEmi" e
  where e."CreditCardEmiID" = p_CreditCardEmiID
    and e."UserID" = v_UserID
  for update;

  if v_Tenure is null then
    raise exception 'NOT_FOUND: EMI record not found';
  end if;

  v_NewPaid := least(v_Tenure, coalesce(v_Paid, 0) + 1);
  if v_NewPaid >= v_Tenure then
    v_NewStatus := 'closed';
  else
    v_NewStatus := 'active';
  end if;

  update public."CRD_CreditCardEmi"
     set "PaidMonths" = v_NewPaid,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "CreditCardEmiID" = p_CreditCardEmiID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_CRD_CreditCardEmi_Delete"(
  p_Token text,
  p_CreditCardEmiID int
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

  delete from public."CRD_CreditCardEmi"
   where "CreditCardEmiID" = p_CreditCardEmiID
     and "UserID" = v_UserID;

  return true;
end;
$$;
