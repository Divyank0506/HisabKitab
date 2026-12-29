-- ============================================================================
-- 017: Private In-App Update Config via SEC_GlobalConfig
-- ============================================================================
-- Lets your app check for new APK releases WITHOUT making your source repo
-- public or embedding any GitHub token in the APK.
--
-- Whenever you upload a new APK (to Supabase Storage, Google Drive, or a
-- separate public releases-only repo), just update these 3 rows:
--   update public."SEC_GlobalConfig" set "ConfigValue" = '1.0.1' where "ConfigKey" = 'app_latest_version';
--   update public."SEC_GlobalConfig" set "ConfigValue" = 'https://...' where "ConfigKey" = 'app_apk_url';
--   update public."SEC_GlobalConfig" set "ConfigValue" = 'Bug fixes & ...' where "ConfigKey" = 'app_release_notes';
-- ============================================================================

insert into public."SEC_GlobalConfig" ("ConfigKey", "ConfigValue", "Description")
values
  ('app_latest_version', '1.0.0', 'Latest released HisabKitab version (semver)'),
  ('app_apk_url',        '',      'Direct download URL for latest app-release.apk'),
  ('app_release_notes',  'Initial release of HisabKitab.', 'Short changelog shown in Check for Update dialog')
on conflict ("ConfigKey") do nothing;

create or replace function public."PR_SEC_GlobalConfig_SelectAppUpdate"()
returns table (
  "ConfigKey" text,
  "ConfigValue" text
)
language plpgsql
security definer
set search_path = public, extensions
as $$
begin
  return query
  select c."ConfigKey", c."ConfigValue"
  from public."SEC_GlobalConfig" c
  where c."ConfigKey" in ('app_latest_version', 'app_apk_url', 'app_release_notes');
end;
$$;
