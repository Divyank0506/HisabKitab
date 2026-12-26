-- ============================================================================
-- 010: Safe Account Delete with Linked Record Usage Check
-- ============================================================================
-- Rules enforced:
--   * PR_<TableName>_<Operation>
--   * No DISTINCT + GROUP BY in a single SP
--   * No inner queries (subqueries)
-- ============================================================================

create or replace function public."PR_ACC_Account_GetUsageCount"(
  p_Token text,
  p_AccountID int
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_OwnerCheck int;
  v_TxnCount int := 0;
  v_LedgerCount int := 0;
  v_PayCount int := 0;
  v_InvCount int := 0;
  v_TripExpCount int := 0;
  v_TripAdvCount int := 0;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Account not found';
  end if;

  select count(*) into v_TxnCount
  from public."TXN_Transaction" t
  where t."UserID" = v_UserID
    and (t."AccountID" = p_AccountID or t."TransferToAccountID" = p_AccountID);

  select count(*) into v_LedgerCount
  from public."LDG_PersonLedger" l
  where l."UserID" = v_UserID
    and l."AccountID" = p_AccountID;

  select count(*) into v_PayCount
  from public."LDG_PersonLedgerPayment" p
  where p."UserID" = v_UserID
    and p."AccountID" = p_AccountID;

  select count(*) into v_InvCount
  from public."INV_InvestmentTransaction" i
  where i."UserID" = v_UserID
    and i."AccountID" = p_AccountID;

  select count(*) into v_TripExpCount
  from public."TRP_TripExpense" te
  where te."UserID" = v_UserID
    and te."AccountID" = p_AccountID;

  select count(*) into v_TripAdvCount
  from public."TRP_TripAdvance" ta
  where ta."UserID" = v_UserID
    and ta."AccountID" = p_AccountID;

  return v_TxnCount + v_LedgerCount + v_PayCount + v_InvCount + v_TripExpCount + v_TripAdvCount;
end;
$$;

create or replace function public."PR_ACC_Account_Delete"(
  p_Token text,
  p_AccountID int,
  p_ForceDelete boolean default false
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_OwnerCheck int;
  v_UsageCount int := 0;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID
  for update;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Account not found';
  end if;

  v_UsageCount := public."PR_ACC_Account_GetUsageCount"(p_Token, p_AccountID);

  if v_UsageCount > 0 and coalesce(p_ForceDelete, false) = false then
    raise exception 'IN_USE: Account is used in % record(s)', v_UsageCount;
  end if;

  -- Clean up linked rows when confirmed
  if v_UsageCount > 0 then
    delete from public."TXN_Transaction"
     where "UserID" = v_UserID
       and ("AccountID" = p_AccountID or "TransferToAccountID" = p_AccountID);

    delete from public."LDG_PersonLedgerPayment"
     where "UserID" = v_UserID
       and "AccountID" = p_AccountID;

    delete from public."LDG_PersonLedger"
     where "UserID" = v_UserID
       and "AccountID" = p_AccountID;

    delete from public."INV_InvestmentTransaction"
     where "UserID" = v_UserID
       and "AccountID" = p_AccountID;

    update public."TRP_TripExpense"
       set "AccountID" = null,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "UserID" = v_UserID
       and "AccountID" = p_AccountID;

    update public."TRP_TripAdvance"
       set "AccountID" = null,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "UserID" = v_UserID
       and "AccountID" = p_AccountID;
  end if;

  delete from public."ACC_Account"
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return true;
end;
$$;
