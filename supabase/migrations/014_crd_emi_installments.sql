-- ============================================================================
-- 014: Manual Month-by-Month Credit Card EMI Installment Schedule
-- ============================================================================
-- Rules enforced (SCHEMA_AND_SP_RULES.md):
--   * 3-letter prefix: CRD_CreditCardEmiInstallment
--   * PascalCase quoted identifiers, int identity PK
--   * Audit columns: CreatedByUserID, Created, ModifiedByUserID, Modified
--   * SPs: PR_<TableName>_<Operation>
--   * No DISTINCT + GROUP BY in a single SP, no inner subqueries
-- ============================================================================

create table if not exists public."CRD_CreditCardEmiInstallment" (
  "CreditCardEmiInstallmentID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "CreditCardEmiID" int not null references public."CRD_CreditCardEmi"("CreditCardEmiID") on delete cascade,
  "MonthNumber" int not null check ("MonthNumber" >= 1),
  "DueDate" date not null default current_date,
  "PrincipalAmount" numeric(14, 2) not null default 0 check ("PrincipalAmount" >= 0),
  "InterestAmount" numeric(14, 2) not null default 0 check ("InterestAmount" >= 0),
  "GstAmount" numeric(12, 2) not null default 0 check ("GstAmount" >= 0),
  "OtherFees" numeric(12, 2) not null default 0 check ("OtherFees" >= 0),
  "IsPaid" boolean not null default false,
  "PaidAt" timestamptz,
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index if not exists idx_crd_emi_inst_emi_month
  on public."CRD_CreditCardEmiInstallment"("CreditCardEmiID", "MonthNumber");

create or replace function public."PR_CRD_CreditCardEmiInstallment_SelectByEmi"(
  p_Token text,
  p_CreditCardEmiID int
)
returns setof public."CRD_CreditCardEmiInstallment"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select i.*
  from public."CRD_CreditCardEmiInstallment" i
  where i."UserID" = v_UserID
    and i."CreditCardEmiID" = p_CreditCardEmiID
  order by i."MonthNumber" asc, i."DueDate" asc;
end;
$$;

create or replace function public."PR_CRD_CreditCardEmiInstallment_Upsert"(
  p_Token text,
  p_CreditCardEmiID int,
  p_MonthNumber int,
  p_DueDate date,
  p_PrincipalAmount numeric default 0,
  p_InterestAmount numeric default 0,
  p_GstAmount numeric default 0,
  p_OtherFees numeric default 0,
  p_Note text default null,
  p_InstallmentID int default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_EmiCheck int;
  v_InstID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select e."CreditCardEmiID"
    into v_EmiCheck
  from public."CRD_CreditCardEmi" e
  where e."CreditCardEmiID" = p_CreditCardEmiID
    and e."UserID" = v_UserID;

  if v_EmiCheck is null then
    raise exception 'NOT_FOUND: EMI record not found';
  end if;

  if p_InstallmentID is not null then
    update public."CRD_CreditCardEmiInstallment"
       set "MonthNumber" = p_MonthNumber,
           "DueDate" = coalesce(p_DueDate, "DueDate"),
           "PrincipalAmount" = coalesce(p_PrincipalAmount, 0),
           "InterestAmount" = coalesce(p_InterestAmount, 0),
           "GstAmount" = coalesce(p_GstAmount, 0),
           "OtherFees" = coalesce(p_OtherFees, 0),
           "Note" = nullif(trim(p_Note), ''),
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "CreditCardEmiInstallmentID" = p_InstallmentID
       and "UserID" = v_UserID
    returning "CreditCardEmiInstallmentID" into v_InstID;
  else
    insert into public."CRD_CreditCardEmiInstallment" (
      "UserID", "CreditCardEmiID", "MonthNumber", "DueDate",
      "PrincipalAmount", "InterestAmount", "GstAmount", "OtherFees",
      "IsPaid", "Note", "CreatedByUserID", "ModifiedByUserID"
    ) values (
      v_UserID, p_CreditCardEmiID, p_MonthNumber, coalesce(p_DueDate, current_date),
      coalesce(p_PrincipalAmount, 0), coalesce(p_InterestAmount, 0),
      coalesce(p_GstAmount, 0), coalesce(p_OtherFees, 0),
      false, nullif(trim(p_Note), ''), v_UserID, v_UserID
    )
    returning "CreditCardEmiInstallmentID" into v_InstID;
  end if;

  return v_InstID;
end;
$$;

create or replace function public."PR_CRD_CreditCardEmiInstallment_TogglePaid"(
  p_Token text,
  p_InstallmentID int,
  p_IsPaid boolean
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_EmiID int;
  v_Tenure int;
  v_PaidCount int := 0;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  update public."CRD_CreditCardEmiInstallment"
     set "IsPaid" = coalesce(p_IsPaid, false),
         "PaidAt" = case when coalesce(p_IsPaid, false) then now() else null end,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "CreditCardEmiInstallmentID" = p_InstallmentID
     and "UserID" = v_UserID
  returning "CreditCardEmiID" into v_EmiID;

  if v_EmiID is null then
    raise exception 'NOT_FOUND: Installment not found';
  end if;

  select e."TenureMonths"
    into v_Tenure
  from public."CRD_CreditCardEmi" e
  where e."CreditCardEmiID" = v_EmiID
    and e."UserID" = v_UserID;

  select count(*)
    into v_PaidCount
  from public."CRD_CreditCardEmiInstallment" i
  where i."CreditCardEmiID" = v_EmiID
    and i."UserID" = v_UserID
    and i."IsPaid" = true;

  update public."CRD_CreditCardEmi"
     set "PaidMonths" = least(v_Tenure, v_PaidCount),
         "Status" = case when v_PaidCount >= v_Tenure then 'closed' else 'active' end,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "CreditCardEmiID" = v_EmiID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_CRD_CreditCardEmiInstallment_Delete"(
  p_Token text,
  p_InstallmentID int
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

  delete from public."CRD_CreditCardEmiInstallment"
   where "CreditCardEmiInstallmentID" = p_InstallmentID
     and "UserID" = v_UserID;

  return true;
end;
$$;
