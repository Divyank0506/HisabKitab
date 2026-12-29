-- ============================================================================
-- 015: Safe Delete Support for LDG_PersonLedger (PR_LDG_PersonLedger_Delete)
-- ============================================================================
-- Reverses the balance impact of the parent entry AND every linked payment
-- (both 'settlement' and 'topup' rows) on their respective accounts, unlinks
-- any Credit Card EMI / Trip Split references, and deletes the ledger entry.
-- ============================================================================

create or replace function public."PR_LDG_PersonLedger_Delete"(
  p_Token text,
  p_PersonLedgerID int
)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_UserID int;
  v_Direction text;
  v_Principal numeric;
  v_AccountID int;
  v_TopUpTotal numeric := 0;
  v_BasePrincipal numeric;
  v_Pay record;
  v_Delta numeric;
begin
  v_UserID := public."PR_SEC_UserSession_Validate"(p_Token);

  select l."Direction", l."PrincipalAmount", l."AccountID"
    into v_Direction, v_Principal, v_AccountID
  from public."LDG_PersonLedger" l
  where l."PersonLedgerID" = p_PersonLedgerID
    and l."UserID" = v_UserID
  for update;

  if v_Direction is null then
    raise exception 'NOT_FOUND: Ledger entry not found';
  end if;

  -- Reverse each child payment (settlement or topup) on its own account
  for v_Pay in
    select p."AccountID", p."Amount", coalesce(p."EntryKind", 'settlement') as "EntryKind"
    from public."LDG_PersonLedgerPayment" p
    where p."PersonLedgerID" = p_PersonLedgerID
      and p."UserID" = v_UserID
  loop
    if v_Pay."EntryKind" = 'topup' then
      v_TopUpTotal := v_TopUpTotal + v_Pay."Amount";
      v_Delta := case when v_Direction = 'holding_for_them' then v_Pay."Amount" else -v_Pay."Amount" end;
    else
      v_Delta := case when v_Direction = 'holding_for_them' then -v_Pay."Amount" else v_Pay."Amount" end;
    end if;

    update public."ACC_Account"
       set "Balance" = "Balance" - v_Delta,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = v_Pay."AccountID"
       and "UserID" = v_UserID;
  end loop;

  -- Reverse original base principal (total principal minus any topup rows)
  v_BasePrincipal := greatest(0, v_Principal - v_TopUpTotal);
  if v_BasePrincipal > 0 then
    v_Delta := case when v_Direction = 'holding_for_them' then v_BasePrincipal else -v_BasePrincipal end;
    update public."ACC_Account"
       set "Balance" = "Balance" - v_Delta,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = v_AccountID
       and "UserID" = v_UserID;
  end if;

  -- Unlink any Credit Card EMI / Trip Split references
  update public."CRD_CreditCardEmi"
     set "LinkedPersonLedgerID" = null,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "LinkedPersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  update public."TRP_TripExpenseSplit"
     set "LinkedPersonLedgerID" = null,
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "LinkedPersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  delete from public."LDG_PersonLedgerPayment"
   where "PersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  delete from public."LDG_PersonLedger"
   where "PersonLedgerID" = p_PersonLedgerID
     and "UserID" = v_UserID;

  return true;
end;
$$;
