-- ============================================================================
-- 013: Add One-Time Processing Fee (+ GST) for 1st EMI Installment
-- ============================================================================
-- Adds "ProcessingFee" to CRD_CreditCardEmi.
-- When IsForFriend = true, the linked People Ledger (To Receive) total now
-- includes (MonthlyAmount + InterestAndGstPerMonth) * TenureMonths + ProcessingFee.
-- ============================================================================

alter table public."CRD_CreditCardEmi"
  add column if not exists "ProcessingFee" numeric(12, 2) not null default 0
  check ("ProcessingFee" >= 0);

drop function if exists public."PR_CRD_CreditCardEmi_Insert"(
  text, int, text, numeric, numeric, int, numeric, int, date, boolean, text, text
);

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
  p_Note text default null,
  p_ProcessingFee numeric default 0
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
  v_InitialSettled numeric;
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

  -- If this EMI is for a friend, auto-create To Receive in People Ledger
  -- including monthly Interest/GST and one-time Processing Fee (+ GST)
  if coalesce(p_IsForFriend, false) = true and nullif(trim(p_PersonName), '') is not null then
    v_TotalRepay := (p_MonthlyAmount + coalesce(p_InterestAndGstPerMonth, 0)) * p_TenureMonths
                    + coalesce(p_ProcessingFee, 0);
    if coalesce(p_PaidMonths, 0) > 0 then
      v_InitialSettled := least(
        v_TotalRepay,
        (p_MonthlyAmount + coalesce(p_InterestAndGstPerMonth, 0)) * coalesce(p_PaidMonths, 0)
        + coalesce(p_ProcessingFee, 0)
      );
    else
      v_InitialSettled := 0;
    end if;

    insert into public."LDG_PersonLedger" (
      "UserID", "PersonName", "Direction", "PrincipalAmount",
      "SettledAmount", "AccountID", "OccurredAt", "Status", "Note",
      "CreatedByUserID", "ModifiedByUserID"
    ) values (
      v_UserID, trim(p_PersonName), 'lent_to_them', v_TotalRepay,
      v_InitialSettled,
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
    "ProcessingFee",
    "TenureMonths", "PaidMonths", "StartDate", "Status",
    "LinkedPersonLedgerID", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_AccountID, trim(p_Title), nullif(trim(p_PersonName), ''), coalesce(p_IsForFriend, false),
    p_PrincipalAmount, p_MonthlyAmount, coalesce(p_InterestAndGstPerMonth, 0),
    coalesce(p_ProcessingFee, 0),
    p_TenureMonths, least(p_TenureMonths, greatest(0, coalesce(p_PaidMonths, 0))),
    coalesce(p_StartDate, current_date), v_Status,
    v_LedgerID, nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "CreditCardEmiID" into v_EmiID;

  return v_EmiID;
end;
$$;
