-- Money Manager v2 Enhancements & Bug-Fix Stored Procedures
-- Rules enforced:
--   * PR_<TableName>_<Operation>
--   * No DISTINCT + GROUP BY in a single SP
--   * No inner queries (subqueries)

-- ============================================================================
-- 1. SEC_User: SelectByToken & ChangePassword
-- ============================================================================
create or replace function public."PR_SEC_User_SelectByToken"(
  p_Token text
)
returns table (
  "UserID" int,
  "Username" text,
  "FullName" text,
  "Email" text,
  "PhoneNumber" text,
  "PhotoURL" text
)
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select u."UserID", u."Username", u."FullName", u."Email", u."PhoneNumber", u."PhotoURL"
  from public."SEC_User" u
  where u."UserID" = v_UserID;
end;
$$;

create or replace function public."PR_SEC_User_ChangePassword"(
  p_Token text,
  p_CurrentPassword text,
  p_NewPassword text
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_Hash text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_NewPassword is null or length(p_NewPassword) < 6 then
    raise exception 'VALIDATION: New password must be at least 6 characters';
  end if;

  select u."PasswordHash"
    into v_Hash
  from public."SEC_User" u
  where u."UserID" = v_UserID;

  if v_Hash is null or v_Hash <> crypt(p_CurrentPassword, v_Hash) then
    raise exception 'UNAUTHORIZED: Current password is incorrect';
  end if;

  update public."SEC_User"
     set "PasswordHash" = crypt(p_NewPassword, gen_salt('bf')),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "UserID" = v_UserID;

  return true;
end;
$$;

-- ============================================================================
-- 2. TXN_Transaction: Delete (Atomic balance reversal)
-- ============================================================================
create or replace function public."PR_TXN_Transaction_Delete"(
  p_Token text,
  p_TransactionID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_AccountID int;
  v_ToAccountID int;
  v_Kind text;
  v_Amount numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select t."AccountID", t."TransferToAccountID", t."TransactionKind", t."Amount"
    into v_AccountID, v_ToAccountID, v_Kind, v_Amount
  from public."TXN_Transaction" t
  where t."TransactionID" = p_TransactionID
    and t."UserID" = v_UserID
  for update;

  if v_AccountID is null then
    raise exception 'NOT_FOUND: Transaction not found';
  end if;

  if v_Kind = 'income' then
    update public."ACC_Account"
       set "Balance" = "Balance" - v_Amount,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = v_AccountID and "UserID" = v_UserID;
  elsif v_Kind = 'expense' then
    update public."ACC_Account"
       set "Balance" = "Balance" + v_Amount,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = v_AccountID and "UserID" = v_UserID;
  elsif v_Kind = 'transfer' then
    update public."ACC_Account"
       set "Balance" = "Balance" + v_Amount,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = v_AccountID and "UserID" = v_UserID;

    if v_ToAccountID is not null then
      update public."ACC_Account"
         set "Balance" = "Balance" - v_Amount,
             "ModifiedByUserID" = v_UserID,
             "Modified" = now()
       where "AccountID" = v_ToAccountID and "UserID" = v_UserID;
    end if;
  end if;

  delete from public."TXN_Transaction"
   where "TransactionID" = p_TransactionID
     and "UserID" = v_UserID;

  return true;
end;
$$;

-- ============================================================================
-- 3. LDG_PersonLedger: Fix Account check + optional p_AdjustBalance + Payments Select + Delete
-- ============================================================================
create or replace function public."PR_LDG_PersonLedger_Insert"(
  p_Token text,
  p_PersonName text,
  p_Direction text,
  p_PrincipalAmount numeric,
  p_AccountID int,
  p_PhoneNumber text default null,
  p_OccurredAt timestamptz default now(),
  p_DueDate date default null,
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
  v_LedgerID int;
  v_OwnerCheck int;
  v_Delta numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_PrincipalAmount is null or p_PrincipalAmount <= 0 then
    raise exception 'VALIDATION: Principal amount must be positive';
  end if;

  select a."AccountID"
    into v_OwnerCheck
  from public."ACC_Account" a
  where a."AccountID" = p_AccountID
    and a."UserID" = v_UserID;

  if v_OwnerCheck is null then
    raise exception 'NOT_FOUND: Account not found';
  end if;

  insert into public."LDG_PersonLedger" (
    "UserID", "PersonName", "PhoneNumber", "Direction", "PrincipalAmount",
    "SettledAmount", "AccountID", "OccurredAt", "DueDate", "Status", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, trim(p_PersonName), nullif(trim(p_PhoneNumber), ''), p_Direction,
    p_PrincipalAmount, 0, p_AccountID, coalesce(p_OccurredAt, now()), p_DueDate,
    'open', nullif(trim(p_Note), ''), v_UserID, v_UserID
  )
  returning "PersonLedgerID" into v_LedgerID;

  if coalesce(p_AdjustBalance, true) = true then
    v_Delta := case when p_Direction = 'holding_for_them' then p_PrincipalAmount else -p_PrincipalAmount end;

    update public."ACC_Account"
       set "Balance" = "Balance" + v_Delta,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = p_AccountID
       and "UserID" = v_UserID;
  end if;

  return v_LedgerID;
end;
$$;

create or replace function public."PR_LDG_PersonLedgerPayment_SelectByLedger"(
  p_Token text,
  p_PersonLedgerID int
)
returns setof public."LDG_PersonLedgerPayment"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select p.*
  from public."LDG_PersonLedgerPayment" p
  where p."PersonLedgerID" = p_PersonLedgerID
    and p."UserID" = v_UserID
  order by p."PaidAt" desc;
end;
$$;

-- ============================================================================
-- 4. INV_InvestmentTransaction: Delete (Reverses balance)
-- ============================================================================
create or replace function public."PR_INV_InvestmentTransaction_Delete"(
  p_Token text,
  p_InvestmentTransactionID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_AccountID int;
  v_TxType text;
  v_TotalAmount numeric;
  v_Delta numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select it."AccountID", it."TxType", it."TotalAmount"
    into v_AccountID, v_TxType, v_TotalAmount
  from public."INV_InvestmentTransaction" it
  where it."InvestmentTransactionID" = p_InvestmentTransactionID
    and it."UserID" = v_UserID
  for update;

  if v_AccountID is null then
    raise exception 'NOT_FOUND: Investment transaction not found';
  end if;

  v_Delta := case when v_TxType = 'buy' then v_TotalAmount else -v_TotalAmount end;

  update public."ACC_Account"
     set "Balance" = "Balance" + v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = v_AccountID
     and "UserID" = v_UserID;

  delete from public."INV_InvestmentTransaction"
   where "InvestmentTransactionID" = p_InvestmentTransactionID
     and "UserID" = v_UserID;

  return true;
end;
$$;

-- ============================================================================
-- 5. TRP_Trip: Add Member & Reopen Settled Trip
-- ============================================================================
create or replace function public."PR_TRP_TripMember_Insert"(
  p_Token text,
  p_TripID int,
  p_MemberName text
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_MemberID int;
  v_TripCheck int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select t."TripID"
    into v_TripCheck
  from public."TRP_Trip" t
  where t."TripID" = p_TripID
    and t."UserID" = v_UserID;

  if v_TripCheck is null then
    raise exception 'NOT_FOUND: Trip not found';
  end if;

  insert into public."TRP_TripMember" (
    "UserID", "TripID", "MemberName", "IsSelf", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_TripID, trim(p_MemberName), false, v_UserID, v_UserID
  )
  returning "TripMemberID" into v_MemberID;

  return v_MemberID;
end;
$$;

create or replace function public."PR_TRP_Trip_Reopen"(
  p_Token text,
  p_TripID int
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

  update public."TRP_Trip"
     set "Status" = 'active',
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "TripID" = p_TripID
     and "UserID" = v_UserID;

  return true;
end;
$$;

-- ============================================================================
-- 6. UPDATE SPs across ACC_Account, TXN_Transaction, LDG_PersonLedger, INV_Investment, TRP_Trip
-- ============================================================================
create or replace function public."PR_ACC_Account_Update"(
  p_Token text,
  p_AccountID int,
  p_AccountName text,
  p_AccountType text,
  p_Balance numeric default null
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
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_TXN_Transaction_Update"(
  p_Token text,
  p_TransactionID int,
  p_AccountID int,
  p_TransactionKind text,
  p_Amount numeric,
  p_CategoryID int default null,
  p_TransferToAccountID int default null,
  p_OccurredAt timestamptz default now(),
  p_Note text default null
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_OldAccountID int;
  v_OldToAccountID int;
  v_OldKind text;
  v_OldAmount numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_Amount is null or p_Amount <= 0 then
    raise exception 'VALIDATION: Amount must be positive';
  end if;

  select t."AccountID", t."TransferToAccountID", t."TransactionKind", t."Amount"
    into v_OldAccountID, v_OldToAccountID, v_OldKind, v_OldAmount
  from public."TXN_Transaction" t
  where t."TransactionID" = p_TransactionID
    and t."UserID" = v_UserID
  for update;

  if v_OldAccountID is null then
    raise exception 'NOT_FOUND: Transaction not found';
  end if;

  -- Reverse old balance effect
  if v_OldKind = 'income' then
    update public."ACC_Account" set "Balance" = "Balance" - v_OldAmount
     where "AccountID" = v_OldAccountID and "UserID" = v_UserID;
  elsif v_OldKind = 'expense' then
    update public."ACC_Account" set "Balance" = "Balance" + v_OldAmount
     where "AccountID" = v_OldAccountID and "UserID" = v_UserID;
  elsif v_OldKind = 'transfer' then
    update public."ACC_Account" set "Balance" = "Balance" + v_OldAmount
     where "AccountID" = v_OldAccountID and "UserID" = v_UserID;
    if v_OldToAccountID is not null then
      update public."ACC_Account" set "Balance" = "Balance" - v_OldAmount
       where "AccountID" = v_OldToAccountID and "UserID" = v_UserID;
    end if;
  end if;

  update public."TXN_Transaction"
     set "AccountID" = p_AccountID,
         "TransferToAccountID" = p_TransferToAccountID,
         "CategoryID" = p_CategoryID,
         "TransactionKind" = p_TransactionKind,
         "Amount" = p_Amount,
         "OccurredAt" = coalesce(p_OccurredAt, now()),
         "Note" = nullif(trim(p_Note), ''),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "TransactionID" = p_TransactionID
     and "UserID" = v_UserID;

  -- Apply new balance effect
  if p_TransactionKind = 'income' then
    update public."ACC_Account" set "Balance" = "Balance" + p_Amount, "ModifiedByUserID" = v_UserID, "Modified" = now()
     where "AccountID" = p_AccountID and "UserID" = v_UserID;
  elsif p_TransactionKind = 'expense' then
    update public."ACC_Account" set "Balance" = "Balance" - p_Amount, "ModifiedByUserID" = v_UserID, "Modified" = now()
     where "AccountID" = p_AccountID and "UserID" = v_UserID;
  elsif p_TransactionKind = 'transfer' and p_TransferToAccountID is not null then
    update public."ACC_Account" set "Balance" = "Balance" - p_Amount, "ModifiedByUserID" = v_UserID, "Modified" = now()
     where "AccountID" = p_AccountID and "UserID" = v_UserID;
    update public."ACC_Account" set "Balance" = "Balance" + p_Amount, "ModifiedByUserID" = v_UserID, "Modified" = now()
     where "AccountID" = p_TransferToAccountID and "UserID" = v_UserID;
  end if;

  return true;
end;
$$;

create or replace function public."PR_LDG_PersonLedger_Update"(
  p_Token text,
  p_PersonLedgerID int,
  p_PersonName text,
  p_PhoneNumber text default null,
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
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  update public."LDG_PersonLedger"
     set "PersonName" = trim(p_PersonName),
         "PhoneNumber" = nullif(trim(p_PhoneNumber), ''),
         "DueDate" = p_DueDate,
         "Note" = nullif(trim(p_Note), ''),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_INV_Investment_Update"(
  p_Token text,
  p_InvestmentID int,
  p_AssetName text,
  p_Symbol text default null,
  p_CurrentPrice numeric default 0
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

  update public."INV_Investment"
     set "AssetName" = trim(p_AssetName),
         "Symbol" = upper(nullif(trim(p_Symbol), '')),
         "CurrentPrice" = coalesce(p_CurrentPrice, 0),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "InvestmentID" = p_InvestmentID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_TRP_Trip_Update"(
  p_Token text,
  p_TripID int,
  p_TripName text,
  p_Destination text default null,
  p_Budget numeric default null,
  p_StartDate date default null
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

  update public."TRP_Trip"
     set "TripName" = trim(p_TripName),
         "Destination" = nullif(trim(p_Destination), ''),
         "Budget" = p_Budget,
         "StartDate" = coalesce(p_StartDate, "StartDate"),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "TripID" = p_TripID
     and "UserID" = v_UserID;

  return true;
end;
$$;
