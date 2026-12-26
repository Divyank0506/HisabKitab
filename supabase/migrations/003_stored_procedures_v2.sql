-- Money Manager v2 Stored Procedures (SPs)
-- Rules enforced:
--   1. Naming: PR_<TableName>_<Operation>
--   2. No DISTINCT and GROUP BY in a single SP
--   3. No inner queries (subqueries) — uses explicit JOINs or SELECT INTO variables
--   4. All post-login SPs validate p_Token via PR_SEC_UserSession_Validate

-- ============================================================================
-- HELPER: Validate Session Token -> returns active UserID or raises 401 error
-- ============================================================================
create or replace function public."PR_SEC_UserSession_Validate"(
  p_Token text
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_IsActive boolean;
begin
  if p_Token is null or length(trim(p_Token)) = 0 then
    raise exception 'UNAUTHORIZED: Missing session token';
  end if;

  select s."UserID", u."IsActive"
    into v_UserID, v_IsActive
  from public."SEC_UserSession" s
  inner join public."SEC_User" u
    on u."UserID" = s."UserID"
  where s."TokenHash" = encode(digest(p_Token, 'sha256'), 'hex')
    and s."IsRevoked" = false
    and s."ExpiresAt" > now()
  limit 1;

  if v_UserID is null or coalesce(v_IsActive, false) = false then
    raise exception 'UNAUTHORIZED: Invalid or expired session token';
  end if;

  return v_UserID;
end;
$$;

-- ============================================================================
-- 1. SEC_User: Register (Insert), Login, SelectByToken, Update
-- ============================================================================
create or replace function public."PR_SEC_User_Insert"(
  p_Username text,
  p_Password text,
  p_FullName text default null,
  p_Email text default null,
  p_PhoneNumber text default null,
  p_PhotoURL text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  if p_Username is null or length(trim(p_Username)) < 3 then
    raise exception 'VALIDATION: Username must be at least 3 characters';
  end if;
  if p_Password is null or length(p_Password) < 6 then
    raise exception 'VALIDATION: Password must be at least 6 characters';
  end if;

  insert into public."SEC_User" (
    "Username", "PasswordHash", "FullName", "Email", "PhoneNumber", "PhotoURL"
  ) values (
    trim(p_Username),
    crypt(p_Password, gen_salt('bf')),
    nullif(trim(p_FullName), ''),
    nullif(trim(p_Email), ''),
    nullif(trim(p_PhoneNumber), ''),
    nullif(trim(p_PhotoURL), '')
  )
  returning "UserID" into v_UserID;

  update public."SEC_User"
     set "CreatedByUserID" = v_UserID,
         "ModifiedByUserID" = v_UserID
   where "UserID" = v_UserID;

  -- Seed default accounts for the new user
  insert into public."ACC_Account" (
    "UserID", "AccountName", "AccountType", "Balance", "CreatedByUserID", "ModifiedByUserID"
  ) values
    (v_UserID, 'Cash', 'cash', 0, v_UserID, v_UserID),
    (v_UserID, 'Bank Account', 'bank', 0, v_UserID, v_UserID),
    (v_UserID, 'UPI', 'upi', 0, v_UserID, v_UserID),
    (v_UserID, 'Shop Cashbox', 'cash', 0, v_UserID, v_UserID),
    (v_UserID, 'Share Market Wallet', 'broker', 0, v_UserID, v_UserID);

  -- Seed default income & expense categories
  insert into public."TXN_Category" (
    "UserID", "CategoryName", "CategoryKind", "IconName", "ColorHex", "IsDefault", "CreatedByUserID", "ModifiedByUserID"
  ) values
    (v_UserID, 'Salary', 'income', 'work', '#2E7D32', true, v_UserID, v_UserID),
    (v_UserID, 'Shop Income', 'income', 'storefront', '#00897B', true, v_UserID, v_UserID),
    (v_UserID, 'Cashback', 'income', 'redeem', '#00ACC1', true, v_UserID, v_UserID),
    (v_UserID, 'Other Income', 'income', 'attach_money', '#43A047', true, v_UserID, v_UserID),
    (v_UserID, 'Bills', 'expense', 'receipt_long', '#E53935', true, v_UserID, v_UserID),
    (v_UserID, 'Travelling', 'expense', 'directions_car', '#1E88E5', true, v_UserID, v_UserID),
    (v_UserID, 'Food', 'expense', 'restaurant', '#FB8C00', true, v_UserID, v_UserID),
    (v_UserID, 'Movie', 'expense', 'movie', '#8E24AA', true, v_UserID, v_UserID),
    (v_UserID, 'Shopping', 'expense', 'shopping_bag', '#D81B60', true, v_UserID, v_UserID),
    (v_UserID, 'Health', 'expense', 'medical_services', '#00ACC1', true, v_UserID, v_UserID),
    (v_UserID, 'Other Expense', 'expense', 'category', '#546E7A', true, v_UserID, v_UserID);

  return v_UserID;
end;
$$;

create or replace function public."PR_SEC_User_Login"(
  p_Username text,
  p_Password text
)
returns table (
  "UserID" int,
  "Token" text,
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
  v_PasswordHash text;
  v_IsActive boolean;
  v_Token text;
  v_Username text;
  v_FullName text;
  v_Email text;
  v_PhoneNumber text;
  v_PhotoURL text;
begin
  select u."UserID", u."PasswordHash", u."IsActive", u."Username",
         u."FullName", u."Email", u."PhoneNumber", u."PhotoURL"
    into v_UserID, v_PasswordHash, v_IsActive, v_Username,
         v_FullName, v_Email, v_PhoneNumber, v_PhotoURL
  from public."SEC_User" u
  where u."Username" = trim(p_Username)
  limit 1;

  if v_UserID is null or v_PasswordHash <> crypt(p_Password, v_PasswordHash) then
    raise exception 'UNAUTHORIZED: Invalid username or password';
  end if;

  if coalesce(v_IsActive, false) = false then
    raise exception 'UNAUTHORIZED: Account is disabled';
  end if;

  v_Token := encode(gen_random_bytes(32), 'hex');

  insert into public."SEC_UserSession" (
    "UserID", "TokenHash", "ExpiresAt", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID,
    encode(digest(v_Token, 'sha256'), 'hex'),
    now() + interval '30 days',
    v_UserID,
    v_UserID
  );

  update public."SEC_User" u
     set "LastLoginAt" = now(),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where u."UserID" = v_UserID;

  return query
  select v_UserID, v_Token, v_Username, v_FullName, v_Email, v_PhoneNumber, v_PhotoURL;
end;
$$;

create or replace function public."PR_SEC_User_Logout"(
  p_Token text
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

  update public."SEC_UserSession"
     set "IsRevoked" = true,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "TokenHash" = encode(digest(p_Token, 'sha256'), 'hex')
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_SEC_User_Update"(
  p_Token text,
  p_FullName text default null,
  p_Email text default null,
  p_PhoneNumber text default null,
  p_PhotoURL text default null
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

  update public."SEC_User"
     set "FullName" = coalesce(nullif(trim(p_FullName), ''), "FullName"),
         "Email" = coalesce(nullif(trim(p_Email), ''), "Email"),
         "PhoneNumber" = coalesce(nullif(trim(p_PhoneNumber), ''), "PhoneNumber"),
         "PhotoURL" = coalesce(nullif(trim(p_PhotoURL), ''), "PhotoURL"),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "UserID" = v_UserID;

  return true;
end;
$$;

-- ============================================================================
-- 2. ACC_Account: Insert & SelectByUser
-- ============================================================================
create or replace function public."PR_ACC_Account_SelectByUser"(
  p_Token text
)
returns setof public."ACC_Account"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select a.*
  from public."ACC_Account" a
  where a."UserID" = v_UserID
    and a."IsActive" = true
  order by a."AccountID" asc;
end;
$$;

create or replace function public."PR_ACC_Account_Insert"(
  p_Token text,
  p_AccountName text,
  p_AccountType text,
  p_Balance numeric default 0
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
    "UserID", "AccountName", "AccountType", "Balance", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, trim(p_AccountName), p_AccountType, coalesce(p_Balance, 0), v_UserID, v_UserID
  )
  returning "AccountID" into v_AccountID;

  return v_AccountID;
end;
$$;

-- ============================================================================
-- 3. TXN_Transaction: Insert (Atomic Income / Expense / Transfer) & SelectByUser
-- ============================================================================
create or replace function public."PR_TXN_Transaction_Insert"(
  p_Token text,
  p_AccountID int,
  p_TransactionKind text,
  p_Amount numeric,
  p_CategoryID int default null,
  p_TransferToAccountID int default null,
  p_TripID int default null,
  p_OccurredAt timestamptz default now(),
  p_Note text default null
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

  return v_TransactionID;
end;
$$;

-- ============================================================================
-- 4. LDG_PersonLedger: Insert & Payment Insert (Sachavva mate & Lending)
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
  p_Note text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_LedgerID int;
  v_Delta numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  if p_PrincipalAmount is null or p_PrincipalAmount <= 0 then
    raise exception 'VALIDATION: Principal amount must be positive';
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

  v_Delta := case when p_Direction = 'holding_for_them' then p_PrincipalAmount else -p_PrincipalAmount end;

  update public."ACC_Account"
     set "Balance" = "Balance" + v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return v_LedgerID;
end;
$$;

create or replace function public."PR_LDG_PersonLedgerPayment_Insert"(
  p_Token text,
  p_PersonLedgerID int,
  p_AccountID int,
  p_Amount numeric,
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
  v_NewSettled numeric;
  v_NewStatus text;
  v_Delta numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select l."Direction", l."PrincipalAmount", l."SettledAmount"
    into v_Direction, v_Principal, v_Settled
  from public."LDG_PersonLedger" l
  where l."PersonLedgerID" = p_PersonLedgerID
    and l."UserID" = v_UserID
  for update;

  if v_Direction is null then
    raise exception 'NOT_FOUND: Person ledger not found';
  end if;
  if p_Amount <= 0 or (v_Settled + p_Amount) > v_Principal then
    raise exception 'VALIDATION: Invalid settlement amount';
  end if;

  insert into public."LDG_PersonLedgerPayment" (
    "UserID", "PersonLedgerID", "AccountID", "Amount", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_PersonLedgerID, p_AccountID, p_Amount, nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "PersonLedgerPaymentID" into v_PaymentID;

  v_NewSettled := v_Settled + p_Amount;
  v_NewStatus := case when v_NewSettled >= v_Principal then 'settled' else 'partial' end;

  update public."LDG_PersonLedger"
     set "SettledAmount" = v_NewSettled,
         "Status" = v_NewStatus,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "PersonLedgerID" = p_PersonLedgerID;

  v_Delta := case when v_Direction = 'holding_for_them' then -p_Amount else p_Amount end;

  update public."ACC_Account"
     set "Balance" = "Balance" + v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return v_PaymentID;
end;
$$;

-- ============================================================================
-- 5. INV_InvestmentTransaction: Insert (Share / SIP / Gold Lot + Balance)
-- ============================================================================
create or replace function public."PR_INV_InvestmentTransaction_Insert"(
  p_Token text,
  p_InvestmentID int,
  p_AccountID int,
  p_TxType text,
  p_Quantity numeric,
  p_PricePerUnit numeric,
  p_Charges numeric default 0,
  p_OccurredAt timestamptz default now(),
  p_Note text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_InvTxID int;
  v_TotalAmount numeric;
  v_Delta numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  v_TotalAmount := case
    when p_TxType = 'buy' then (p_Quantity * p_PricePerUnit) + coalesce(p_Charges, 0)
    when p_TxType = 'sell' then (p_Quantity * p_PricePerUnit) - coalesce(p_Charges, 0)
    else p_Quantity * p_PricePerUnit
  end;

  if v_TotalAmount <= 0 then
    raise exception 'VALIDATION: Total amount must be positive';
  end if;

  insert into public."INV_InvestmentTransaction" (
    "UserID", "InvestmentID", "AccountID", "TxType", "Quantity",
    "PricePerUnit", "Charges", "TotalAmount", "OccurredAt", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_InvestmentID, p_AccountID, p_TxType, p_Quantity,
    p_PricePerUnit, coalesce(p_Charges, 0), v_TotalAmount,
    coalesce(p_OccurredAt, now()), nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "InvestmentTransactionID" into v_InvTxID;

  v_Delta := case when p_TxType = 'buy' then -v_TotalAmount else v_TotalAmount end;

  update public."ACC_Account"
     set "Balance" = "Balance" + v_Delta,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "AccountID" = p_AccountID
     and "UserID" = v_UserID;

  return v_InvTxID;
end;
$$;

-- ============================================================================
-- 6. TXN_Category & TXN_Transaction Select/Insert SPs
-- ============================================================================
create or replace function public."PR_TXN_Category_SelectByUser"(
  p_Token text
)
returns setof public."TXN_Category"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select c.*
  from public."TXN_Category" c
  where c."UserID" = v_UserID
  order by c."CategoryKind" asc, c."CategoryName" asc;
end;
$$;

create or replace function public."PR_TXN_Category_Insert"(
  p_Token text,
  p_CategoryName text,
  p_CategoryKind text
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_CategoryID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  insert into public."TXN_Category" (
    "UserID", "CategoryName", "CategoryKind", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, trim(p_CategoryName), p_CategoryKind, v_UserID, v_UserID
  )
  returning "CategoryID" into v_CategoryID;

  return v_CategoryID;
end;
$$;

create or replace function public."PR_TXN_Transaction_SelectByUser"(
  p_Token text,
  p_Limit int default 100
)
returns setof public."TXN_Transaction"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select t.*
  from public."TXN_Transaction" t
  where t."UserID" = v_UserID
  order by t."OccurredAt" desc
  limit coalesce(p_Limit, 100);
end;
$$;

-- ============================================================================
-- 7. LDG_PersonLedger Select SP
-- ============================================================================
create or replace function public."PR_LDG_PersonLedger_SelectByUser"(
  p_Token text
)
returns setof public."LDG_PersonLedger"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select l.*
  from public."LDG_PersonLedger" l
  where l."UserID" = v_UserID
  order by l."OccurredAt" desc;
end;
$$;

-- ============================================================================
-- 8. INV_Investment Select / Insert / UpdatePrice & Transaction Select SPs
-- ============================================================================
create or replace function public."PR_INV_Investment_SelectByUser"(
  p_Token text
)
returns setof public."INV_Investment"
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
  from public."INV_Investment" i
  where i."UserID" = v_UserID
  order by i."Created" desc;
end;
$$;

create or replace function public."PR_INV_Investment_Insert"(
  p_Token text,
  p_AssetType text,
  p_AssetName text,
  p_Symbol text default null,
  p_Exchange text default null,
  p_CurrentPrice numeric default 0,
  p_SipDayOfMonth int default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_InvestmentID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  insert into public."INV_Investment" (
    "UserID", "AssetType", "Symbol", "AssetName", "Exchange",
    "CurrentPrice", "SipDayOfMonth", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID,
    p_AssetType,
    upper(nullif(trim(p_Symbol), '')),
    trim(p_AssetName),
    upper(nullif(trim(p_Exchange), '')),
    coalesce(p_CurrentPrice, 0),
    p_SipDayOfMonth,
    v_UserID,
    v_UserID
  )
  returning "InvestmentID" into v_InvestmentID;

  return v_InvestmentID;
end;
$$;

create or replace function public."PR_INV_Investment_UpdatePrice"(
  p_Token text,
  p_InvestmentID int,
  p_CurrentPrice numeric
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
     set "CurrentPrice" = p_CurrentPrice,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "InvestmentID" = p_InvestmentID
     and "UserID" = v_UserID;

  return true;
end;
$$;

create or replace function public."PR_INV_InvestmentTransaction_SelectByUser"(
  p_Token text
)
returns setof public."INV_InvestmentTransaction"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select it.*
  from public."INV_InvestmentTransaction" it
  where it."UserID" = v_UserID
  order by it."OccurredAt" asc;
end;
$$;

-- ============================================================================
-- 9. TRP_Trip & Related SPs (No subqueries, uses explicit JOINs)
-- ============================================================================
create or replace function public."PR_TRP_Trip_SelectByUser"(
  p_Token text
)
returns setof public."TRP_Trip"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select t.*
  from public."TRP_Trip" t
  where t."UserID" = v_UserID
  order by t."StartDate" desc;
end;
$$;

create or replace function public."PR_TRP_Trip_SelectByID"(
  p_Token text,
  p_TripID int
)
returns setof public."TRP_Trip"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select t.*
  from public."TRP_Trip" t
  where t."TripID" = p_TripID
    and t."UserID" = v_UserID;
end;
$$;

create or replace function public."PR_TRP_Trip_Insert"(
  p_Token text,
  p_TripName text,
  p_Destination text default null,
  p_StartDate date default current_date,
  p_EndDate date default null,
  p_IsGroupTrip boolean default false,
  p_Budget numeric default null,
  p_OtherMemberNames text[] default '{}'
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_TripID int;
  v_MemberName text;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  insert into public."TRP_Trip" (
    "UserID", "TripName", "Destination", "StartDate", "EndDate",
    "IsGroupTrip", "Budget", "Status", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, trim(p_TripName), nullif(trim(p_Destination), ''),
    coalesce(p_StartDate, current_date), p_EndDate,
    coalesce(p_IsGroupTrip, false), p_Budget, 'active', v_UserID, v_UserID
  )
  returning "TripID" into v_TripID;

  insert into public."TRP_TripMember" (
    "UserID", "TripID", "MemberName", "IsSelf", "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, v_TripID, 'You', true, v_UserID, v_UserID
  );

  if p_OtherMemberNames is not null then
    foreach v_MemberName in array p_OtherMemberNames loop
      if length(trim(v_MemberName)) > 0 then
        insert into public."TRP_TripMember" (
          "UserID", "TripID", "MemberName", "IsSelf", "CreatedByUserID", "ModifiedByUserID"
        ) values (
          v_UserID, v_TripID, trim(v_MemberName), false, v_UserID, v_UserID
        );
      end if;
    end loop;
  end if;

  return v_TripID;
end;
$$;

create or replace function public."PR_TRP_TripMember_SelectByTrip"(
  p_Token text,
  p_TripID int
)
returns setof public."TRP_TripMember"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select m.*
  from public."TRP_TripMember" m
  where m."TripID" = p_TripID
    and m."UserID" = v_UserID
  order by m."IsSelf" desc, m."TripMemberID" asc;
end;
$$;

create or replace function public."PR_TRP_TripAdvance_SelectByTrip"(
  p_Token text,
  p_TripID int
)
returns setof public."TRP_TripAdvance"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select a.*
  from public."TRP_TripAdvance" a
  where a."TripID" = p_TripID
    and a."UserID" = v_UserID
  order by a."ReceivedAt" desc;
end;
$$;

create or replace function public."PR_TRP_TripAdvance_Insert"(
  p_Token text,
  p_TripID int,
  p_TripMemberID int,
  p_Amount numeric,
  p_AccountID int default null,
  p_Note text default null
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_AdvanceID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  insert into public."TRP_TripAdvance" (
    "UserID", "TripID", "TripMemberID", "AccountID", "Amount", "Note",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_TripID, p_TripMemberID, p_AccountID, p_Amount, nullif(trim(p_Note), ''),
    v_UserID, v_UserID
  )
  returning "TripAdvanceID" into v_AdvanceID;

  if p_AccountID is not null then
    update public."ACC_Account"
       set "Balance" = "Balance" + p_Amount,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = p_AccountID
       and "UserID" = v_UserID;
  end if;

  return v_AdvanceID;
end;
$$;

create or replace function public."PR_TRP_TripExpense_SelectByTrip"(
  p_Token text,
  p_TripID int
)
returns setof public."TRP_TripExpense"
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
  from public."TRP_TripExpense" e
  where e."TripID" = p_TripID
    and e."UserID" = v_UserID
  order by e."OccurredAt" desc;
end;
$$;

create or replace function public."PR_TRP_TripExpenseSplit_SelectByTrip"(
  p_Token text,
  p_TripID int
)
returns setof public."TRP_TripExpenseSplit"
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  return query
  select s.*
  from public."TRP_TripExpenseSplit" s
  inner join public."TRP_TripExpense" e
    on e."TripExpenseID" = s."TripExpenseID"
  where e."TripID" = p_TripID
    and s."UserID" = v_UserID;
end;
$$;

create or replace function public."PR_TRP_TripExpense_Insert"(
  p_Token text,
  p_TripID int,
  p_PaidByTripMemberID int,
  p_Description text,
  p_Amount numeric,
  p_SplitType text default 'equal',
  p_AccountID int default null,
  p_CategoryID int default null,
  p_MemberShares jsonb default '[]'::jsonb,
  p_OccurredAt timestamptz default now()
)
returns int
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_ExpenseID int;
  v_IsSelf boolean;
  v_ShareItem jsonb;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select m."IsSelf"
    into v_IsSelf
  from public."TRP_TripMember" m
  where m."TripMemberID" = p_PaidByTripMemberID
    and m."TripID" = p_TripID
    and m."UserID" = v_UserID;

  insert into public."TRP_TripExpense" (
    "UserID", "TripID", "PaidByTripMemberID", "AccountID", "CategoryID",
    "Description", "Amount", "SplitType", "OccurredAt",
    "CreatedByUserID", "ModifiedByUserID"
  ) values (
    v_UserID, p_TripID, p_PaidByTripMemberID, p_AccountID, p_CategoryID,
    trim(p_Description), p_Amount, p_SplitType, coalesce(p_OccurredAt, now()),
    v_UserID, v_UserID
  )
  returning "TripExpenseID" into v_ExpenseID;

  for v_ShareItem in select * from jsonb_array_elements(p_MemberShares) loop
    insert into public."TRP_TripExpenseSplit" (
      "UserID", "TripExpenseID", "TripMemberID", "ShareAmount",
      "CreatedByUserID", "ModifiedByUserID"
    ) values (
      v_UserID,
      v_ExpenseID,
      (v_ShareItem ->> 'TripMemberID')::int,
      (v_ShareItem ->> 'ShareAmount')::numeric,
      v_UserID,
      v_UserID
    );
  end loop;

  if coalesce(v_IsSelf, false) = true and p_AccountID is not null then
    update public."ACC_Account"
       set "Balance" = "Balance" - p_Amount,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = p_AccountID
       and "UserID" = v_UserID;
  end if;

  return v_ExpenseID;
end;
$$;

create or replace function public."PR_TRP_Trip_Settle"(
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
     set "Status" = 'settled',
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "TripID" = p_TripID
     and "UserID" = v_UserID;

  return true;
end;
$$;
