-- ============================================================================
-- 011: Add p_AdjustBalance option to PR_INV_InvestmentTransaction_Insert
-- ============================================================================
-- Allows recording old/existing Gold, Share, or SIP purchases without
-- deducting from today's live ACC_Account."Balance".
-- Also drops the old 9-parameter overload to avoid PostgREST PGRST203 errors.
-- ============================================================================

drop function if exists public."PR_INV_InvestmentTransaction_Insert"(
  text, int, int, text, numeric, numeric, numeric, timestamptz, text
);

create or replace function public."PR_INV_InvestmentTransaction_Insert"(
  p_Token text,
  p_InvestmentID int,
  p_AccountID int,
  p_TxType text,
  p_Quantity numeric,
  p_PricePerUnit numeric,
  p_Charges numeric default 0,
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

  if coalesce(p_AdjustBalance, true) = true then
    v_Delta := case when p_TxType = 'buy' then -v_TotalAmount else v_TotalAmount end;

    update public."ACC_Account"
       set "Balance" = "Balance" + v_Delta,
           "ModifiedByUserID" = v_UserID,
           "Modified" = now()
     where "AccountID" = p_AccountID
       and "UserID" = v_UserID;
  end if;

  return v_InvTxID;
end;
$$;
