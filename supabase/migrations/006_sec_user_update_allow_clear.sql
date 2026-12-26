-- ============================================================================
-- 006: Allow clearing optional fields (Email, Phone, PhotoURL) in PR_SEC_User_Update
-- ============================================================================
-- Passing an empty string '' clears the column to NULL.
-- FullName stays protected (non-empty required in UI).
-- ============================================================================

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
         "Email" = nullif(trim(p_Email), ''),
         "PhoneNumber" = nullif(trim(p_PhoneNumber), ''),
         "PhotoURL" = nullif(trim(p_PhotoURL), ''),
         "ModifiedByUserID" = v_UserID,
         "Modified" = now()
   where "UserID" = v_UserID;

  return true;
end;
$$;
