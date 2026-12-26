# Money Manager — Database Schema v2 Reference

> Sources: [`002_schema_v2.sql`](./migrations/002_schema_v2.sql) & [`003_stored_procedures_v2.sql`](./migrations/003_stored_procedures_v2.sql)  
> Follows [`SCHEMA_AND_SP_RULES.md`](./SCHEMA_AND_SP_RULES.md): 3-letter module prefixes, `PascalCase` tables & columns, `int` `<Entity>ID` primary keys, audit columns (`CreatedByUserID`, `Created`, `ModifiedByUserID`, `Modified`) on every table, and authenticated `PR_<TableName>_<Operation>` stored procedures.

---

## Standard Audit Columns (Present on Every Table)
| Column | Type | Constraints / Default |
| :--- | :--- | :--- |
| `CreatedByUserID` | `int` | `references "SEC_User"("UserID")` |
| `Created` | `timestamptz` | `not null default now()` |
| `ModifiedByUserID` | `int` | `references "SEC_User"("UserID")` |
| `Modified` | `timestamptz` | `not null default now()` |

---

## 1. `SEC_` (Security, Users, Sessions & Global Config)
- **`SEC_User`**: `UserID` (`int` PK), `Username` (`text`, unique), `PasswordHash` (`text`), `FullName`, `Email` (unique), `PhoneNumber`, `PhotoURL`, `IsActive`, `LastLoginAt` + audit columns.
- **`SEC_UserSession`**: `UserSessionID` (`int` PK), `UserID` (`int` FK), `TokenHash` (`text`, unique), `ExpiresAt`, `IsRevoked` + audit columns.
- **`SEC_GlobalConfig`**: `GlobalConfigID` (`int` PK), `ConfigKey` (`text`, unique), `ConfigValue`, `Description` + audit columns.

## 2. `ACC_` (Accounts)
- **`ACC_Account`**: `AccountID` (`int` PK), `UserID` (`int` FK), `AccountName`, `AccountType` (`cash | bank | upi | wallet | other`), `Balance` (`numeric(14,2)`), `IsActive` + audit columns.

## 3. `TXN_` (Categories & Transactions)
- **`TXN_Category`**: `CategoryID` (`int` PK), `UserID` (`int` FK), `CategoryName`, `CategoryKind` (`income | expense`), `IconName`, `ColorHex`, `IsDefault` + audit columns.
- **`TXN_Transaction`**: `TransactionID` (`int` PK), `UserID` (`int` FK), `AccountID` (`int` FK), `TransferToAccountID` (`int` FK), `CategoryID` (`int` FK), `TripID` (`int` FK), `TransactionKind` (`income | expense | transfer`), `Amount` (`numeric(14,2)`), `OccurredAt`, `Note` + audit columns.

## 4. `LDG_` (Sachavva mate & Lending)
- **`LDG_PersonLedger`**: `PersonLedgerID` (`int` PK), `UserID` (`int` FK), `PersonName`, `PhoneNumber`, `Direction` (`holding_for_them | lent_to_them`), `PrincipalAmount`, `SettledAmount`, `AccountID` (`int` FK), `OccurredAt`, `DueDate`, `Status` (`open | partial | settled`), `Note` + audit columns.
- **`LDG_PersonLedgerPayment`**: `PersonLedgerPaymentID` (`int` PK), `UserID` (`int` FK), `PersonLedgerID` (`int` FK), `AccountID` (`int` FK), `Amount`, `PaidAt`, `Note` + audit columns.

## 5. `INV_` (Investments — Share Market, SIP & Gold)
- **`INV_Investment`**: `InvestmentID` (`int` PK), `UserID` (`int` FK), `AssetType` (`stock | sip | gold | other`), `Symbol`, `AssetName`, `Exchange`, `CurrentPrice` (`numeric(14,4)`), `SipDayOfMonth`, `Note` + audit columns.
- **`INV_InvestmentTransaction`**: `InvestmentTransactionID` (`int` PK), `UserID` (`int` FK), `InvestmentID` (`int` FK), `AccountID` (`int` FK), `TxType` (`buy | sell | dividend`), `Quantity` (`numeric(16,6)`), `PricePerUnit` (`numeric(14,4)`), `Charges`, `TotalAmount`, `OccurredAt`, `Note` + audit columns.

## 6. `TRP_` (Trips & Group Splitting)
- **`TRP_Trip`**: `TripID` (`int` PK), `UserID` (`int` FK), `TripName`, `Destination`, `StartDate`, `EndDate`, `IsGroupTrip`, `Budget`, `Status` (`active | settled`), `Note` + audit columns.
- **`TRP_TripMember`**: `TripMemberID` (`int` PK), `UserID` (`int` FK), `TripID` (`int` FK), `MemberName`, `IsSelf` + audit columns.
- **`TRP_TripExpense`**: `TripExpenseID` (`int` PK), `UserID` (`int` FK), `TripID` (`int` FK), `PaidByTripMemberID` (`int` FK), `AccountID` (`int` FK), `CategoryID` (`int` FK), `Description`, `Amount`, `SplitType` (`equal | custom`), `OccurredAt` + audit columns.
- **`TRP_TripExpenseSplit`**: `TripExpenseSplitID` (`int` PK), `UserID` (`int` FK), `TripExpenseID` (`int` FK), `TripMemberID` (`int` FK), `ShareAmount`, `SettledAmount`, `IsSettled`, `LinkedPersonLedgerID` (`int` FK), `SettledAt` + audit columns.
- **`TRP_TripAdvance`**: `TripAdvanceID` (`int` PK), `UserID` (`int` FK), `TripID` (`int` FK), `TripMemberID` (`int` FK), `AccountID` (`int` FK), `Amount`, `ReceivedAt`, `Note` + audit columns.

---

## Stored Procedures (`PR_<TableName>_<Operation>`)
- **Auth**: `PR_SEC_User_Insert`, `PR_SEC_User_Login`, `PR_SEC_User_Logout`, `PR_SEC_User_Update`, `PR_SEC_UserSession_Validate`
- **Accounts**: `PR_ACC_Account_SelectByUser`, `PR_ACC_Account_Insert`
- **Transactions**: `PR_TXN_Transaction_Insert`
- **Person Ledger**: `PR_LDG_PersonLedger_Insert`, `PR_LDG_PersonLedgerPayment_Insert`
- **Investments**: `PR_INV_InvestmentTransaction_Insert`
