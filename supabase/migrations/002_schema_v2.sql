-- Money Manager v2 Schema
-- Follows SCHEMA_AND_SP_RULES.md:
--   * Table naming: <3-LETTER-PREFIX>_<MeaningfulSingularName> (PascalCase)
--   * Column naming: PascalCase
--   * Primary keys: <EntityName>ID (int generated always as identity)
--   * Audit columns on every table: CreatedByUserID, Created, ModifiedByUserID, Modified

create extension if not exists "pgcrypto";

-- ============================================================================
-- 1. SEC_ (Security, Users, Sessions, Global Config)
-- ============================================================================
create table public."SEC_User" (
  "UserID" int generated always as identity primary key,
  "Username" text not null unique,
  "PasswordHash" text not null,
  "FullName" text,
  "Email" text unique,
  "PhoneNumber" text,
  "PhotoURL" text,
  "IsActive" boolean not null default true,
  "LastLoginAt" timestamptz,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create table public."SEC_UserSession" (
  "UserSessionID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "TokenHash" text not null unique,
  "ExpiresAt" timestamptz not null,
  "IsRevoked" boolean not null default false,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_sec_usersession_userid on public."SEC_UserSession"("UserID");

create table public."SEC_GlobalConfig" (
  "GlobalConfigID" int generated always as identity primary key,
  "ConfigKey" text not null unique,
  "ConfigValue" text not null,
  "Description" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

-- ============================================================================
-- 2. ACC_ (Accounts: Cash, Bank, UPI, Shop Cashbox)
-- ============================================================================
create table public."ACC_Account" (
  "AccountID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "AccountName" text not null,
  "AccountType" text not null check ("AccountType" in ('cash', 'bank', 'upi', 'wallet', 'broker', 'other')),
  "Balance" numeric(14, 2) not null default 0,
  "IsActive" boolean not null default true,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_acc_account_userid on public."ACC_Account"("UserID");

-- ============================================================================
-- 3. TXN_ (Categories & Income/Expense/Transfer Transactions)
-- ============================================================================
create table public."TXN_Category" (
  "CategoryID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "CategoryName" text not null,
  "CategoryKind" text not null check ("CategoryKind" in ('income', 'expense')),
  "IconName" text not null default 'category',
  "ColorHex" text not null default '#607D8B',
  "IsDefault" boolean not null default false,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_txn_category_userid on public."TXN_Category"("UserID");

-- ============================================================================
-- 4. TRP_ (Trips) - declared before TXN_Transaction for FK reference
-- ============================================================================
create table public."TRP_Trip" (
  "TripID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "TripName" text not null,
  "Destination" text,
  "StartDate" date not null default current_date,
  "EndDate" date,
  "IsGroupTrip" boolean not null default false,
  "Budget" numeric(14, 2) check ("Budget" >= 0),
  "Status" text not null default 'active' check ("Status" in ('active', 'settled')),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_trp_trip_userid on public."TRP_Trip"("UserID");

create table public."TXN_Transaction" (
  "TransactionID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "AccountID" int not null references public."ACC_Account"("AccountID") on delete restrict,
  "TransferToAccountID" int references public."ACC_Account"("AccountID") on delete restrict,
  "CategoryID" int references public."TXN_Category"("CategoryID") on delete set null,
  "TripID" int references public."TRP_Trip"("TripID") on delete set null,
  "TransactionKind" text not null check ("TransactionKind" in ('income', 'expense', 'transfer')),
  "Amount" numeric(14, 2) not null check ("Amount" > 0),
  "OccurredAt" timestamptz not null default now(),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_txn_transaction_user_date on public."TXN_Transaction"("UserID", "OccurredAt" desc);

-- ============================================================================
-- 5. LDG_ (Sachavva mate / Safekeeping & Lending)
-- ============================================================================
create table public."LDG_PersonLedger" (
  "PersonLedgerID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "PersonName" text not null,
  "PhoneNumber" text,
  "Direction" text not null check ("Direction" in ('holding_for_them', 'lent_to_them')),
  "PrincipalAmount" numeric(14, 2) not null check ("PrincipalAmount" > 0),
  "SettledAmount" numeric(14, 2) not null default 0 check ("SettledAmount" >= 0),
  "AccountID" int not null references public."ACC_Account"("AccountID") on delete restrict,
  "OccurredAt" timestamptz not null default now(),
  "DueDate" date,
  "Status" text not null default 'open' check ("Status" in ('open', 'partial', 'settled')),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_ldg_personledger_user_status on public."LDG_PersonLedger"("UserID", "Status");

create table public."LDG_PersonLedgerPayment" (
  "PersonLedgerPaymentID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "PersonLedgerID" int not null references public."LDG_PersonLedger"("PersonLedgerID") on delete cascade,
  "AccountID" int not null references public."ACC_Account"("AccountID") on delete restrict,
  "Amount" numeric(14, 2) not null check ("Amount" > 0),
  "PaidAt" timestamptz not null default now(),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_ldg_payment_ledgerid on public."LDG_PersonLedgerPayment"("PersonLedgerID");

-- ============================================================================
-- 6. INV_ (Investments: Share Market, SIP, Gold — Lot-Level Price History)
-- ============================================================================
create table public."INV_Investment" (
  "InvestmentID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "AssetType" text not null check ("AssetType" in ('stock', 'sip', 'gold', 'other')),
  "Symbol" text,
  "AssetName" text not null,
  "Exchange" text,
  "CurrentPrice" numeric(14, 4) not null default 0 check ("CurrentPrice" >= 0),
  "SipDayOfMonth" int check ("SipDayOfMonth" between 1 and 28),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_inv_investment_user_type on public."INV_Investment"("UserID", "AssetType");

create table public."INV_InvestmentTransaction" (
  "InvestmentTransactionID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "InvestmentID" int not null references public."INV_Investment"("InvestmentID") on delete cascade,
  "AccountID" int not null references public."ACC_Account"("AccountID") on delete restrict,
  "TxType" text not null check ("TxType" in ('buy', 'sell', 'dividend')),
  "Quantity" numeric(16, 6) not null check ("Quantity" >= 0),
  "PricePerUnit" numeric(14, 4) not null check ("PricePerUnit" >= 0),
  "Charges" numeric(12, 2) not null default 0 check ("Charges" >= 0),
  "TotalAmount" numeric(14, 2) not null check ("TotalAmount" > 0),
  "OccurredAt" timestamptz not null default now(),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_inv_tx_investment_date on public."INV_InvestmentTransaction"("InvestmentID", "OccurredAt" desc);

-- ============================================================================
-- 7. TRP_ (Group Trip Members, Expenses, Splits & Advances)
-- ============================================================================
create table public."TRP_TripMember" (
  "TripMemberID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "TripID" int not null references public."TRP_Trip"("TripID") on delete cascade,
  "MemberName" text not null,
  "IsSelf" boolean not null default false,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_trp_member_tripid on public."TRP_TripMember"("TripID");

create table public."TRP_TripExpense" (
  "TripExpenseID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "TripID" int not null references public."TRP_Trip"("TripID") on delete cascade,
  "PaidByTripMemberID" int not null references public."TRP_TripMember"("TripMemberID") on delete restrict,
  "AccountID" int references public."ACC_Account"("AccountID") on delete set null,
  "CategoryID" int references public."TXN_Category"("CategoryID") on delete set null,
  "Description" text not null,
  "Amount" numeric(14, 2) not null check ("Amount" > 0),
  "SplitType" text not null default 'equal' check ("SplitType" in ('equal', 'custom')),
  "OccurredAt" timestamptz not null default now(),
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_trp_expense_tripid on public."TRP_TripExpense"("TripID");

create table public."TRP_TripExpenseSplit" (
  "TripExpenseSplitID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "TripExpenseID" int not null references public."TRP_TripExpense"("TripExpenseID") on delete cascade,
  "TripMemberID" int not null references public."TRP_TripMember"("TripMemberID") on delete cascade,
  "ShareAmount" numeric(14, 2) not null check ("ShareAmount" >= 0),
  "SettledAmount" numeric(14, 2) not null default 0 check ("SettledAmount" >= 0),
  "IsSettled" boolean not null default false,
  "LinkedPersonLedgerID" int references public."LDG_PersonLedger"("PersonLedgerID") on delete set null,
  "SettledAt" timestamptz,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_trp_split_expenseid on public."TRP_TripExpenseSplit"("TripExpenseID");

create table public."TRP_TripAdvance" (
  "TripAdvanceID" int generated always as identity primary key,
  "UserID" int not null references public."SEC_User"("UserID") on delete cascade,
  "TripID" int not null references public."TRP_Trip"("TripID") on delete cascade,
  "TripMemberID" int not null references public."TRP_TripMember"("TripMemberID") on delete cascade,
  "AccountID" int references public."ACC_Account"("AccountID") on delete set null,
  "Amount" numeric(14, 2) not null check ("Amount" > 0),
  "ReceivedAt" timestamptz not null default now(),
  "Note" text,
  "CreatedByUserID" int references public."SEC_User"("UserID"),
  "Created" timestamptz not null default now(),
  "ModifiedByUserID" int references public."SEC_User"("UserID"),
  "Modified" timestamptz not null default now()
);

create index idx_trp_advance_tripid on public."TRP_TripAdvance"("TripID");
