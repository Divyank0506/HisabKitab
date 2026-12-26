-- ============================================================================
-- 005: Add p_AdjustBalance option to PR_TXN_Transaction_Insert
-- ============================================================================
-- Allows recording old/historical income, expense, or transfer entries
-- without changing today's live ACC_Account."Balance".
-- Also drops the old 9-parameter overload to prevent PostgREST PGRST203 errors.
-- ============================================================================

drop function if exists public."PR_TXN_Transaction_Insert"(
  text, int, text, numeric, int, int, int, timestamptz, text
);

create or replace function public."PR_TXN_Transaction_Insert"(
  p_Token text,
  p_AccountID int,
  p_TransactionKind text,
  p_Amount numeric,
  p_CategoryID int default null,
  p_TransferToAccountID int default null,
  p_TripID int default null,
  p_OccurredAt timestamptz default now(),
  p_Note text default null,
  p_AdjustBalance boolean default true
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_TransactionID int;
  v_OwnerCheck int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_Amount is null or p_Amount <= 0 then
    raise exception 'VALIDATION: Amount must be positive';
  end if;

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID
  for update;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Source account not found';
  end if;

  if p_TransactionKind = 'transfer' then
    if p_TransferToAccountID is null or p_TransferToAccountID = p_AccountID then
      raise exception 'VALIDATION: Transfer requires a different destination account';
    end if;

    select a."AccountID"
      into v_OwnerCheck
    from public."ACC_Account" a
    where a."AccountID" = p_TransferToAccountID
      and a."UserID" = v_UserID
    for update;

    if v_OwnerCheck is null then
      raise exception 'NOT_FOUND: Destination account not found';
    end if;
  end if;

  insert into public."TXN_Transaction" (
    "UserID", "AccountID", "TransferToAccountID", "CategoryID", "TripID",
    "TransactionKind", "Amount", "OccurredAt", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_AccountID, p_TransferToAccountID, p_CategoryID, p_TripID,
    p_TransactionKind, p_Amount, coalesce(p_OccurredAt, now()), nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "TransactionID" into v_TransactionID;

  if coalesce(p_AdjustBalance, true) = true then
    if p_TransactionKind = 'income' then
      update public."ACC_Account"
         set "Balance" = "Balance" + p_Amount,
             "ModifiedByUserID" = v_UserID,
             "Modified" = now()
       where "AccountID" = p_AccountID;
    elsif p_TransactionKind = 'expense' then
      update public."ACC_Account"
         set "Balance" = "Balance" - p_Amount,
             "ModifiedByUserID" = v_UserID,
             "Modified" = now()
       where "AccountID" = p_AccountID;
    elsif p_TransactionKind = 'transfer' then
      update public."ACC_Account"
         set "Balance" = "Balance" - p_Amount,
             "ModifiedByUserID" = v_UserID,
             "Modified" = now()
       where "AccountID" = p_AccountID;

      update public."ACC_Account"
         set "Balance" = "Balance" + p_Amount,
             "ModifiedByUserID" = v_UserID,
             "Modified" = now()
       where "AccountID" = p_TransferToAccountID;
    end if;
  end if;

  return v_TransactionID;
end;
$$;
