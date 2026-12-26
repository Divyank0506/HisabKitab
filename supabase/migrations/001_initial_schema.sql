-- Money Manager: Initial Supabase PostgreSQL Schema
-- Covers: Accounts, Categories, Transactions, Person Ledgers (Sachavva mate & Lending),
-- Investments (Share Market, SIP, Gold with lot-level price history), and Trips (Solo & Group).

-- Enable UUID generation
create extension if not exists "pgcrypto";

-- ============================================================================
-- 1. ACCOUNTS (Cash, Bank, UPI, Shop Cashbox)
-- ============================================================================
create table public.accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  type text not null check (type in ('cash', 'bank', 'upi', 'wallet', 'other')),
  balance numeric(14, 2) not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_accounts_user_id on public.accounts(user_id);

-- ============================================================================
-- 2. CATEGORIES (Income & Expense)
-- ============================================================================
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  kind text not null check (kind in ('income', 'expense')),
  icon text not null default 'category',
  color_hex text not null default '#607D8B',
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);

create index idx_categories_user_id on public.categories(user_id);

-- ============================================================================
-- 3. TRIPS (Solo & Group Trips)
-- ============================================================================
create table public.trips (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  destination text,
  start_date date not null default current_date,
  end_date date,
  is_group_trip boolean not null default false,
  budget numeric(14, 2) check (budget >= 0),
  status text not null default 'active' check (status in ('active', 'settled')),
  note text,
  created_at timestamptz not null default now()
);

create index idx_trips_user_id on public.trips(user_id);

-- ============================================================================
-- 4. TRANSACTIONS (Income, Expense, Account Transfers)
-- ============================================================================
create table public.transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete restrict,
  transfer_to_account_id uuid references public.accounts(id) on delete restrict,
  category_id uuid references public.categories(id) on delete set null,
  trip_id uuid references public.trips(id) on delete set null,
  kind text not null check (kind in ('income', 'expense', 'transfer')),
  amount numeric(14, 2) not null check (amount > 0),
  occurred_at timestamptz not null default now(),
  note text,
  created_at timestamptz not null default now()
);

create index idx_transactions_user_date on public.transactions(user_id, occurred_at desc);
create index idx_transactions_trip_id on public.transactions(trip_id);

-- ============================================================================
-- 5. PERSON LEDGERS (Sachavva mate / Safekeeping & Lending)
-- ============================================================================
create table public.person_ledgers (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  person_name text not null,
  phone text,
  direction text not null check (direction in ('holding_for_them', 'lent_to_them')),
  principal_amount numeric(14, 2) not null check (principal_amount > 0),
  settled_amount numeric(14, 2) not null default 0 check (settled_amount >= 0),
  account_id uuid not null references public.accounts(id) on delete restrict,
  occurred_at timestamptz not null default now(),
  due_date date,
  status text not null default 'open' check (status in ('open', 'partial', 'settled')),
  note text,
  created_at timestamptz not null default now()
);

create index idx_person_ledgers_user_status on public.person_ledgers(user_id, status);

create table public.person_ledger_payments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  ledger_id uuid not null references public.person_ledgers(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete restrict,
  amount numeric(14, 2) not null check (amount > 0),
  paid_at timestamptz not null default now(),
  note text,
  created_at timestamptz not null default now()
);

create index idx_person_ledger_payments_ledger_id on public.person_ledger_payments(ledger_id);

-- ============================================================================
-- 6. INVESTMENTS (Share Market, SIP, Gold — Lot-Level Price History)
-- ============================================================================
create table public.investments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  asset_type text not null check (asset_type in ('stock', 'sip', 'gold', 'other')),
  symbol text,
  name text not null,
  exchange text,
  current_price numeric(14, 4) not null default 0 check (current_price >= 0),
  sip_day_of_month int check (sip_day_of_month between 1 and 28),
  note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index idx_investments_user_type on public.investments(user_id, asset_type);

create table public.investment_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  investment_id uuid not null references public.investments(id) on delete cascade,
  account_id uuid not null references public.accounts(id) on delete restrict,
  tx_type text not null check (tx_type in ('buy', 'sell', 'dividend')),
  quantity numeric(16, 6) not null check (quantity >= 0),
  price_per_unit numeric(14, 4) not null check (price_per_unit >= 0),
  charges numeric(12, 2) not null default 0 check (charges >= 0),
  total_amount numeric(14, 2) not null check (total_amount > 0),
  occurred_at timestamptz not null default now(),
  note text,
  created_at timestamptz not null default now()
);

create index idx_inv_tx_investment_date on public.investment_transactions(investment_id, occurred_at desc);

-- ============================================================================
-- 7. GROUP TRIP MEMBERS, EXPENSES & SPLITS
-- ============================================================================
create table public.trip_members (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  trip_id uuid not null references public.trips(id) on delete cascade,
  member_name text not null,
  is_self boolean not null default false,
  created_at timestamptz not null default now()
);

create index idx_trip_members_trip_id on public.trip_members(trip_id);

create table public.trip_expenses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  trip_id uuid not null references public.trips(id) on delete cascade,
  paid_by_member_id uuid not null references public.trip_members(id) on delete restrict,
  account_id uuid references public.accounts(id) on delete set null,
  category_id uuid references public.categories(id) on delete set null,
  description text not null,
  amount numeric(14, 2) not null check (amount > 0),
  split_type text not null default 'equal' check (split_type in ('equal', 'custom')),
  occurred_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index idx_trip_expenses_trip_id on public.trip_expenses(trip_id);

create table public.trip_expense_splits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  trip_expense_id uuid not null references public.trip_expenses(id) on delete cascade,
  member_id uuid not null references public.trip_members(id) on delete cascade,
  share_amount numeric(14, 2) not null check (share_amount >= 0),
  settled_amount numeric(14, 2) not null default 0 check (settled_amount >= 0),
  is_settled boolean not null default false,
  linked_ledger_id uuid references public.person_ledgers(id) on delete set null,
  settled_at timestamptz
);

create index idx_trip_splits_expense_id on public.trip_expense_splits(trip_expense_id);

-- Member advances / Trip pool contributions
create table public.trip_advances (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  trip_id uuid not null references public.trips(id) on delete cascade,
  member_id uuid not null references public.trip_members(id) on delete cascade,
  account_id uuid references public.accounts(id) on delete set null,
  amount numeric(14, 2) not null check (amount > 0),
  received_at timestamptz not null default now(),
  note text,
  created_at timestamptz not null default now()
);

create index idx_trip_advances_trip_id on public.trip_advances(trip_id);

-- ============================================================================
-- 8. ROW LEVEL SECURITY (RLS)
-- ============================================================================
alter table public.accounts enable row level security;
alter table public.categories enable row level security;
alter table public.trips enable row level security;
alter table public.transactions enable row level security;
alter table public.person_ledgers enable row level security;
alter table public.person_ledger_payments enable row level security;
alter table public.investments enable row level security;
alter table public.investment_transactions enable row level security;
alter table public.trip_members enable row level security;
alter table public.trip_expenses enable row level security;
alter table public.trip_expense_splits enable row level security;
alter table public.trip_advances enable row level security;

create policy "Users manage own accounts" on public.accounts
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own categories" on public.categories
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own trips" on public.trips
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own transactions" on public.transactions
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own person_ledgers" on public.person_ledgers
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own person_ledger_payments" on public.person_ledger_payments
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own investments" on public.investments
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own investment_transactions" on public.investment_transactions
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own trip_members" on public.trip_members
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own trip_expenses" on public.trip_expenses
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own trip_expense_splits" on public.trip_expense_splits
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "Users manage own trip_advances" on public.trip_advances
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- ============================================================================
-- 9. DEFAULT SEED FUNCTION FOR NEW USERS
-- ============================================================================
create or replace function public.handle_new_user_defaults()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Default Accounts
  insert into public.accounts (user_id, name, type, balance) values
    (new.id, 'Cash', 'cash', 0),
    (new.id, 'Bank Account', 'bank', 0),
    (new.id, 'Shop Cashbox', 'cash', 0);

  -- Default Income Categories
  insert into public.categories (user_id, name, kind, icon, color_hex, is_default) values
    (new.id, 'Salary', 'income', 'work', '#2E7D32', true),
    (new.id, 'Shop Income', 'income', 'storefront', '#00897B', true),
    (new.id, 'Other Income', 'income', 'attach_money', '#43A047', true);

  -- Default Expense Categories
  insert into public.categories (user_id, name, kind, icon, color_hex, is_default) values
    (new.id, 'Bills', 'expense', 'receipt_long', '#E53935', true),
    (new.id, 'Travelling', 'expense', 'directions_car', '#1E88E5', true),
    (new.id, 'Food', 'expense', 'restaurant', '#FB8C00', true),
    (new.id, 'Movie', 'expense', 'movie', '#8E24AA', true),
    (new.id, 'Shopping', 'expense', 'shopping_bag', '#D81B60', true),
    (new.id, 'Health', 'expense', 'medical_services', '#00ACC1', true),
    (new.id, 'Other Expense', 'expense', 'category', '#546E7A', true);

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_defaults on auth.users;
create trigger on_auth_user_created_defaults
  after insert on auth.users
  for each row execute function public.handle_new_user_defaults();
