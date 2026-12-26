# Schema & Stored Procedure (SP) Rules

---

## 1. Schema & Naming Rules
- **Table naming**:
  - Format: `<3-LETTER-PREFIX>_<MeaningfulSingularName>` in `PascalCase`
  - Examples: `SEC_User`, `SEC_GlobalConfig`, `ACC_Account`, `TXN_Category`, `TXN_Transaction`, `LDG_PersonLedger`, `LDG_PersonLedgerPayment`, `INV_Investment`, `INV_InvestmentTransaction`, `TRP_Trip`, `TRP_TripMember`, `TRP_TripExpense`, `TRP_TripExpenseSplit`, `TRP_TripAdvance`
  - Module Prefixes:
    - `SEC_` — Security / Users / Global Config
    - `ACC_` — Accounts (Cash, Bank, UPI, Shop Cashbox)
    - `TXN_` — Categories & Income/Expense/Transfer Transactions
    - `LDG_` — Person Ledgers (Sachavva mate & Lending)
    - `INV_` — Investments (Share Market, SIP, Gold)
    - `TRP_` — Trips & Group Splitting
- **Column naming**:
  - `PascalCase` (e.g., `UserID`, `GlobalConfigID`, `AccountName`, `Amount`, `OccurredAt`)
  - *(Note: In PostgreSQL, quote identifiers `"..."` to preserve exact `PascalCase` in SQL and Supabase PostgREST queries.)*
- **Primary Key format**:
  - Name: `<EntityName>ID` (e.g., `UserID` for `SEC_User`, `GlobalConfigID` for `SEC_GlobalConfig`, `AccountID` for `ACC_Account`)
  - Data type: `int` (`integer generated always as identity primary key`)
- **Foreign Key naming**:
  - Matches referenced PK name (or `<Role><EntityName>ID` when a table has multiple FKs to the same table, e.g. `FromAccountID`, `ToAccountID`, `PaidByTripMemberID`)
  - Data type: `int`
- **Numeric / Currency format**:
  - `numeric(14, 2)` for currency amounts, `numeric(16, 6)` for investment quantities, `numeric(14, 4)` for unit prices
- **Date & Timestamp format**:
  - `timestamptz` for date+time, `date` for date-only
- **Standard Audit Columns on EVERY table**:
  - `CreatedByUserID` (`int`, references `SEC_User(UserID)`)
  - `Created` (`timestamptz not null default now()`)
  - `ModifiedByUserID` (`int`, references `SEC_User(UserID)`)
  - `Modified` (`timestamptz not null default now()`)

---

## 1A. `SEC_User` & `SEC_GlobalConfig` Requirements
- **`SEC_User`**:
  - `UserID` (`int`, PK)
  - `Username` (`text`, unique, not null)
  - `PasswordHash` (`text`, not null — hashed via `pgcrypto` `crypt(..., gen_salt('bf'))`, never plain text)
  - `FullName` (`text`)
  - `Email` (`text`, unique)
  - `PhoneNumber` (`text`)
  - `PhotoURL` (`text`)
  - `IsActive` (`boolean not null default true`)
  - `LastLoginAt` (`timestamptz`)
  - `AuthUID` (`uuid unique`, optional link to `auth.users(id)` if using Supabase JWT)
  - Standard audit columns (`CreatedByUserID`, `Created`, `ModifiedByUserID`, `Modified`)
- **`SEC_UserSession`** *(if using custom token/session auth)*:
  - `UserSessionID` (`int`, PK), `UserID` (`int`, FK -> `SEC_User`), `TokenHash` (`text`), `ExpiresAt` (`timestamptz`), `IsRevoked` (`boolean`), + audit columns
- **`SEC_GlobalConfig`**:
  - `GlobalConfigID` (`int`, PK), `ConfigKey` (`text`, unique), `ConfigValue` (`text`), `Description` (`text`), + audit columns

---

## 2. Stored Procedure (SP) & Authenticated API Rules
- **Authentication & Authorization (Mandatory for all post-login APIs)**:
  - Login API (`SEC_User` Register / Login with `Username` + `Password`) issues an authenticated session / JWT token.
  - **Every API / SP after login is authenticated**: must validate the caller's token/session (`auth.uid()` or `SEC_UserSession`), resolve the active `UserID`, and enforce `UserID` ownership on all reads/writes (plus populate `CreatedByUserID` / `ModifiedByUserID`).
  - Unauthenticated requests must be rejected (`401 Unauthorized` / exception).
- **SP naming convention**:
  - Format: `PR_<TableName>_<Operation>`
  - Examples: `PR_SEC_User_Insert`, `PR_SEC_User_Login`, `PR_SEC_User_Update`, `PR_ACC_Account_Insert`, `PR_TXN_Transaction_Insert`, `PR_LDG_PersonLedger_Insert`, `PR_LDG_PersonLedgerPayment_Insert`, `PR_INV_InvestmentTransaction_Insert`, `PR_TRP_TripExpense_Insert`, `PR_TRP_Trip_Settle`
- **Query restrictions inside SPs (MANDATORY)**:
  - **No `DISTINCT` + `GROUP BY` in a single SP**: Never use both `DISTINCT` and `GROUP BY` inside the same stored procedure.
  - **No inner queries (subqueries)**: Do not write nested `SELECT` subqueries (e.g., `WHERE id IN (SELECT ...)` or scalar `(SELECT ...)`). Use explicit `JOIN`s or `SELECT ... INTO v_var` variables instead.
- **Where business logic lives**: *(e.g. all inserts/updates/balance adjustments/settlements run via SPs)*
  - 
- **Parameter & Return format**:
  - 
- **Error handling & validation**:
  - 
- **Transaction & Concurrency safety**:
  - 
- **Security (`SECURITY DEFINER` vs `SECURITY INVOKER`)**:
  - 

---

## 3. List of Required SPs
- [ ] `PR_SEC_User_Insert` / `PR_SEC_User_Login` / `PR_SEC_User_SelectByID` / `PR_SEC_User_Update`
- [ ] `PR_SEC_GlobalConfig_SelectAll` / `PR_SEC_GlobalConfig_Upsert`
- [ ] `PR_ACC_Account_Insert` / `PR_ACC_Account_SelectByUser` / `PR_ACC_Account_AdjustBalance`
- [ ] `PR_TXN_Category_SelectByUser` / `PR_TXN_Category_Insert`
- [ ] `PR_TXN_Transaction_Insert` / `PR_TXN_Transaction_SelectByUser`
- [ ] `PR_LDG_PersonLedger_Insert` / `PR_LDG_PersonLedger_SelectByUser` / `PR_LDG_PersonLedgerPayment_Insert`
- [ ] `PR_INV_Investment_Insert` / `PR_INV_Investment_UpdatePrice` / `PR_INV_InvestmentTransaction_Insert`
- [ ] `PR_TRP_Trip_Insert` / `PR_TRP_TripAdvance_Insert` / `PR_TRP_TripExpense_Insert` / `PR_TRP_Trip_Settle`

---

## 4. Additional Rules / Notes
- 
