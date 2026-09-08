-- Keep future public objects private until the migration that creates them
-- explicitly grants the minimum Data API access they require.
-- Existing objects and their grants are intentionally unchanged.

alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated, service_role;

alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated, service_role;

alter default privileges for role postgres in schema public
  revoke all on functions from anon, authenticated, service_role;

alter default privileges for role postgres in schema public
  revoke execute on functions from public;

-- Supabase-managed objects can be owned by supabase_admin. Its default ACL is
-- platform-managed and cannot be changed by a postgres-owned migration. Keep
-- "Automatically expose new tables and functions" disabled in Data API
-- settings; migrations must still grant every app-facing object explicitly.
