-- ============================================================================
-- 008: Edit & Delete Support for LDG_PersonLedgerPayment
-- ============================================================================
-- Allows editing Amount, AccountID, PaidAt (Date), and Note on any returned /
-- received settlement payment, or deleting it — with atomic balance reversal
-- and automatic SettledAmount + Status recalculation on LDG_PersonLedger.
-- ============================================================================

create or replace function public."PR_LDG_PersonLedgerPayment_Update"(
  p_Token text,
  p_PersonLedgerPaymentID int,
  p_AccountID int,
  p_Amount numeric,
  p_PaidAt timestamptz default null,
  p_Note text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_LedgerID int;
  v_OldAccountID int;
  v_OldAmount numeric;
  v_Direction text;
  v_Principal numeric;
  v_Settled numeric;
  v_NewSettled numeric;
  v_OwnerCheck int;
  v_OldDelta numeric;
  v_NewDelta numeric;
  v_NewStatus text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_Amount is null or p_Amount <= 0 then
    raise exception 'VALIDATION: Amount must be positive';
  end if;

  select p."PersonLedgerID", p."AccountID", p."Amount"
    into v_LedgerID, v_OldAccountID, v_OldAmount
  from public."LDG_PersonLedgerPayment" p
  where p."PersonLedgerPaymentID" = p_PersonLedgerPaymentID
    and p."UserID" = v_UserID
  for update;

  if v_LedgerID is null then
    raise exception 'NOT_FOUND: Payment record not found';
  end if;

  select l."Direction", l."PrincipalAmount", l."SettledAmount"
    into v_Direction, v_Principal, v_Settled
  from public."LDG_PersonLedger" l
  where l."PersonLedgerID" = v_LedgerID
    and l."UserID" = v_UserID
  for update;

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Account not found';
  end if;

  v_NewSettled := coalesce(v_Settled, 0) - v_OldAmount + p_Amount;
  if v_NewSettled < 0 then
    v_NewSettled := 0;
  end if;
  if v_NewSettled > v_Principal then
    raise exception 'VALIDATION: Total paid cannot exceed principal amount';
  end if;

  -- Reverse old payment balance effect
  v_OldDelta := case when v_Direction = 'holding_for_them' then -v_OldAmount else v_OldAmount end;
  update public."ACC_Account"
     set "Balance" = "Balance" - v_OldDelta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = v_OldAccountID
     and "UserID" = v_UserID;

  -- Apply new payment balance effect
  v_NewDelta := case when v_Direction = 'holding_for_them' then -p_Amount else p_Amount end;
  update public."ACC_Account"
     set "Balance" = "Balance" + v_NewDelta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  -- Update payment record
  update public."LDG_PersonLedgerPayment"
     set "AccountID" = p_AccountID,
         "Amount" = p_Amount,
         "PaidAt" = coalesce(p_PaidAt, "PaidAt"),
         "Note" = nullif(trim(p_Note), ''),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerPaymentID" = p_PersonLedgerPaymentID
     and "UserID" = v_UserID;

  -- Update parent ledger settled amount & status
  if v_NewSettled >= v_Principal then
    v_NewStatus := 'settled';
  elsif v_NewSettled > 0 then
    v_NewStatus := 'partial';
  else
    v_NewStatus := 'open';
  end if;

  update public."LDG_PersonLedger"
     set "SettledAmount" = v_NewSettled,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = v_LedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_LDG_PersonLedgerPayment_Delete"(
  p_Token text,
  p_PersonLedgerPaymentID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_LedgerID int;
  v_AccountID int;
  v_Amount numeric;
  v_Direction text;
  v_Principal numeric;
  v_Settled numeric;
  v_NewSettled numeric;
  v_Delta numeric;
  v_NewStatus text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select p."PersonLedgerID", p."AccountID", p."Amount"
    into v_LedgerID, v_AccountID, v_Amount
  from public."LDG_PersonLedgerPayment" p
  where p."PersonLedgerPaymentID" = p_PersonLedgerPaymentID
    and p."UserID" = v_UserID
  for update;

  if v_LedgerID is null then
    raise exception 'NOT_FOUND: Payment record not found';
  end if;

  select l."Direction", l."PrincipalAmount", l."SettledAmount"
    into v_Direction, v_Principal, v_Settled
  from public."LDG_PersonLedger" l
  where l."PersonLedgerID" = v_LedgerID
    and l."UserID" = v_UserID
  for update;

  -- Reverse payment balance effect
  v_Delta := case when v_Direction = 'holding_for_them' then -v_Amount else v_Amount end;
  update public."ACC_Account"
     set "Balance" = "Balance" - v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = v_AccountID
     and "UserID" = v_UserID;

  delete from public."LDG_PersonLedgerPayment"
   where "PersonLedgerPaymentID" = p_PersonLedgerPaymentID
     and "UserID" = v_UserID;

  v_NewSettled := greatest(0, coalesce(v_Settled, 0) - v_Amount);
  if v_NewSettled >= v_Principal then
    v_NewStatus := 'settled';
  elsif v_NewSettled > 0 then
    v_NewStatus := 'partial';
  else
    v_NewStatus := 'open';
  end if;

  update public."LDG_PersonLedger"
     set "SettledAmount" = v_NewSettled,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = v_LedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;
