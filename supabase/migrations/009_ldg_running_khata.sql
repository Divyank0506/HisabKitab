-- ============================================================================
-- 009: Running Passbook / Khata Support for LDG_PersonLedgerPayment
-- ============================================================================
-- Adds "EntryKind" ('settlement' | 'topup') to LDG_PersonLedgerPayment so a
-- single person card tracks EVERY transaction in chronological order:
--   * 'settlement' (default): Already Given / Already Received (reduces remaining)
--   * 'topup'               : Taken Again / Given Again (increases total & remaining)
-- ============================================================================

alter table public."LDG_PersonLedgerPayment"
  add column if not exists "EntryKind" text not null default 'settlement'
  check ("EntryKind" in ('settlement', 'topup'));

create or replace function public."PR_LDG_PersonLedgerPayment_AddTopUp"(
  p_Token text,
  p_PersonLedgerID int,
  p_AccountID int,
  p_Amount numeric,
  p_PaidAt timestamptz default null,
  p_Note text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_PaymentID int;
  v_Direction text;
  v_Principal numeric;
  v_Settled numeric;
  v_NewPrincipal numeric;
  v_OwnerCheck int;
  v_Delta numeric;
  v_NewStatus text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_Amount is null or p_Amount <= 0 then
    raise exception 'VALIDATION: Amount must be positive';
  end if;

  select l."Direction", l."PrincipalAmount", l."SettledAmount"
    into v_Direction, v_Principal, v_Settled
  from public."LDG_PersonLedger" l
  where l."PersonLedgerID" = p_PersonLedgerID
    and l."UserID" = v_UserID
  for update;

  if v_Direction is null then
    raise exception 'NOT_FOUND: Ledger entry not found';
  end if;

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Account not found';
  end if;

  insert into public."LDG_PersonLedgerPayment" (
    "UserID", "PersonLedgerID", "AccountID", "Amount", "PaidAt", "Note",
    "EntryKind", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_PersonLedgerID, p_AccountID, p_Amount,
    coalesce(p_PaidAt, now()), nullif(trim(p_Note), ''),
    'topup', v_UserID, v_UserID
  )
  returning "PersonLedgerPaymentID" into v_PaymentID;

  v_NewPrincipal := v_Principal + p_Amount;
  if coalesce(v_Settled, 0) > 0 then
    v_NewStatus := 'partial';
  else
    v_NewStatus := 'open';
  end if;

  update public."LDG_PersonLedger"
     set "PrincipalAmount" = v_NewPrincipal,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  -- Top-up increases balance for To Pay (holding_for_them), decreases for To Receive (lent_to_them)
  v_Delta := case when v_Direction = 'holding_for_them' then p_Amount else -p_Amount end;
  update public."ACC_Account"
     set "Balance" = "Balance" + v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return v_PaymentID;
end;
$$;

-- Make Update aware of EntryKind ('topup' vs 'settlement')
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
  v_EntryKind text;
  v_Direction text;
  v_Principal numeric;
  v_Settled numeric;
  v_NewPrincipal numeric;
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

  select p."PersonLedgerID", p."AccountID", p."Amount", coalesce(p."EntryKind", 'settlement')
    into v_LedgerID, v_OldAccountID, v_OldAmount, v_EntryKind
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

  v_NewPrincipal := v_Principal;
  v_NewSettled := coalesce(v_Settled, 0);

  if v_EntryKind = 'topup' then
    v_NewPrincipal := v_Principal - v_OldAmount + p_Amount;
    if v_NewPrincipal < v_NewSettled then
      raise exception 'VALIDATION: Total cannot be less than already settled amount';
    end if;
    v_OldDelta := case when v_Direction = 'holding_for_them' then v_OldAmount else -v_OldAmount end;
    v_NewDelta := case when v_Direction = 'holding_for_them' then p_Amount else -p_Amount end;
  else
    v_NewSettled := greatest(0, v_NewSettled - v_OldAmount + p_Amount);
    if v_NewSettled > v_Principal then
      raise exception 'VALIDATION: Total paid cannot exceed principal amount';
    end if;
    v_OldDelta := case when v_Direction = 'holding_for_them' then -v_OldAmount else v_OldAmount end;
    v_NewDelta := case when v_Direction = 'holding_for_them' then -p_Amount else p_Amount end;
  end if;

  update public."ACC_Account"
     set "Balance" = "Balance" - v_OldDelta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = v_OldAccountID
     and "UserID" = v_UserID;

  update public."ACC_Account"
     set "Balance" = "Balance" + v_NewDelta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  update public."LDG_PersonLedgerPayment"
     set "AccountID" = p_AccountID,
         "Amount" = p_Amount,
         "PaidAt" = coalesce(p_PaidAt, "PaidAt"),
         "Note" = nullif(trim(p_Note), ''),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerPaymentID" = p_PersonLedgerPaymentID
     and "UserID" = v_UserID;

  if v_NewSettled >= v_NewPrincipal then
    v_NewStatus := 'settled';
  elsif v_NewSettled > 0 then
    v_NewStatus := 'partial';
  else
    v_NewStatus := 'open';
  end if;

  update public."LDG_PersonLedger"
     set "PrincipalAmount" = v_NewPrincipal,
         "SettledAmount" = v_NewSettled,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = v_LedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;

-- Make Delete aware of EntryKind ('topup' vs 'settlement')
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
  v_EntryKind text;
  v_Direction text;
  v_Principal numeric;
  v_Settled numeric;
  v_NewPrincipal numeric;
  v_NewSettled numeric;
  v_Delta numeric;
  v_NewStatus text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select p."PersonLedgerID", p."AccountID", p."Amount", coalesce(p."EntryKind", 'settlement')
    into v_LedgerID, v_AccountID, v_Amount, v_EntryKind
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

  v_NewPrincipal := v_Principal;
  v_NewSettled := coalesce(v_Settled, 0);

  if v_EntryKind = 'topup' then
    v_NewPrincipal := v_Principal - v_Amount;
    if v_NewPrincipal < v_NewSettled then
      raise exception 'VALIDATION: Cannot delete top-up below already settled amount';
    end if;
    v_Delta := case when v_Direction = 'holding_for_them' then v_Amount else -v_Amount end;
  else
    v_NewSettled := greatest(0, v_NewSettled - v_Amount);
    v_Delta := case when v_Direction = 'holding_for_them' then -v_Amount else v_Amount end;
  end if;

  update public."ACC_Account"
     set "Balance" = "Balance" - v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = v_AccountID
     and "UserID" = v_UserID;

  delete from public."LDG_PersonLedgerPayment"
   where "PersonLedgerPaymentID" = p_PersonLedgerPaymentID
     and "UserID" = v_UserID;

  if v_NewSettled >= v_NewPrincipal then
    v_NewStatus := 'settled';
  elsif v_NewSettled > 0 then
    v_NewStatus := 'partial';
  else
    v_NewStatus := 'open';
  end if;

  update public."LDG_PersonLedger"
     set "PrincipalAmount" = v_NewPrincipal,
         "SettledAmount" = v_NewSettled,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = v_LedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;
