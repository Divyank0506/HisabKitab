-- ============================================================================
-- 007: Full Edit Support for LDG_PersonLedger (PR_LDG_PersonLedger_Update)
-- ============================================================================
-- Allows editing ALL fields: Direction, PersonName, Phone, PrincipalAmount,
-- AccountID, OccurredAt, DueDate, Note — with atomic account balance reversal
-- and automatic Status recalculation (open / partial / settled).
-- Drops old 6-parameter overload to avoid PostgREST PGRST203 ambiguity.
-- ============================================================================

drop function if exists public."PR_LDG_PersonLedger_Update"(
  text, int, text, text, date, text
);

create or replace function public."PR_LDG_PersonLedger_Update"(
  p_Token text,
  p_PersonLedgerID int,
  p_PersonName text,
  p_Direction text,
  p_PrincipalAmount numeric,
  p_AccountID int,
  p_PhoneNumber text default null,
  p_OccurredAt timestamptz default null,
  p_DueDate date default null,
  p_Note text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_OldDirection text;
  v_OldAmount numeric;
  v_OldAccountID int;
  v_SettledAmount numeric;
  v_OwnerCheck int;
  v_OldDelta numeric;
  v_NewDelta numeric;
  v_NewStatus text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_PrincipalAmount is null or p_PrincipalAmount <= 0 then
    raise exception 'VALIDATION: Amount must be positive';
  end if;

  if p_Direction not in ('holding_for_them', 'lent_to_them') then
    raise exception 'VALIDATION: Invalid ledger direction';
  end if;

  select l."Direction", l."PrincipalAmount", l."AccountID", l."SettledAmount"
    into v_OldDirection, v_OldAmount, v_OldAccountID, v_SettledAmount
  from public."LDG_PersonLedger" l
  where l."PersonLedgerID" = p_PersonLedgerID
    and l."UserID" = v_UserID
  for update;

  if v_OldAccountID is null then
    raise exception 'NOT_FOUND: Ledger entry not found';
  end if;

  if p_PrincipalAmount < coalesce(v_SettledAmount, 0) then
    raise exception 'VALIDATION: Amount cannot be less than already settled amount';
  end if;

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Account not found';
  end if;

  -- Reverse old balance impact
  v_OldDelta := case when v_OldDirection = 'holding_for_them' then v_OldAmount else -v_OldAmount end;
  update public."ACC_Account"
     set "Balance" = "Balance" - v_OldDelta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = v_OldAccountID
     and "UserID" = v_UserID;

  -- Apply new balance impact
  v_NewDelta := case when p_Direction = 'holding_for_them' then p_PrincipalAmount else -p_PrincipalAmount end;
  update public."ACC_Account"
     set "Balance" = "Balance" + v_NewDelta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  -- Recalculate status
  if coalesce(v_SettledAmount, 0) >= p_PrincipalAmount then
    v_NewStatus := 'settled';
  elsif coalesce(v_SettledAmount, 0) > 0 then
    v_NewStatus := 'partial';
  else
    v_NewStatus := 'open';
  end if;

  update public."LDG_PersonLedger"
     set "PersonName" = trim(p_PersonName),
         "Direction" = p_Direction,
         "PrincipalAmount" = p_PrincipalAmount,
         "AccountID" = p_AccountID,
         "PhoneNumber" = nullif(trim(p_PhoneNumber), ''),
         "OccurredAt" = coalesce(p_OccurredAt, "OccurredAt"),
         "DueDate" = p_DueDate,
         "Status" = v_NewStatus,
         "Note" = nullif(trim(p_Note), ''),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;
