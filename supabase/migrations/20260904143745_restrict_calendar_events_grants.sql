-- Align public.calendar_events privileges with public.todos.
--
-- calendar_events was created under Supabase's default privileges, which grant
-- the full ALL set to anon and authenticated. That left TRUNCATE held by both
-- roles. TRUNCATE is not subject to row level security, so it would empty the
-- table for every user regardless of the policies on it. PostgREST never emits
-- TRUNCATE, so this was not reachable over the app's HTTP surface, but the
-- grant violates least privilege and is withdrawn here.
--
-- service_role was also missing the four DML privileges on this table, which
-- would make administrative cleanup of calendar rows fail. It is granted them
-- here so the table matches public.todos.

revoke all on public.calendar_events from anon;

revoke truncate, references, trigger on public.calendar_events from authenticated;

grant select, insert, update, delete on public.calendar_events to service_role;
