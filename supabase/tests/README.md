# Todo conflict regression checks

`todo_conflict_resolution.sql` is a **local/disposable database** suite. Run
after all migrations with `psql -v ON_ERROR_STOP=1 -f ...`. It creates an auth
fixture within a transaction and rolls it back. Do not run against production.

It covers stale upsert, completion cancellation, independent date changes,
deletion versus stale update, a deletion arriving before an old create,
INSERT cancellation normalization, timezone-equivalent ties, authenticated
trigger execution and cross-account RLS rejection.

## Local verification (2026-09-07)

All eight migrations were applied to a fresh PostgreSQL 17.6 database, followed
by the SQL suite with `ON_ERROR_STOP=1`: passed, test fixtures rolled back.
The test ran in an isolated Docker container without external networking/ports.
`local_bootstrap.sql` supplies only minimal Auth tables/roles for vanilla
PostgreSQL; this does not test live Supabase Auth, PostgREST or production state.
The old baseline emits a harmless SET LOCAL warning outside a transaction.
PostgreSQL 16 cannot replay the historical MAINTAIN grants; use 17 or newer.

## Deployment order

1. Verify the SQL suite on PostgreSQL. Flutter tests alone do not verify a trigger.
2. Compare deployed migration history with the local history.
3. Apply `20260906100453_todo_conflict_resolution.sql` to the intended project.
4. Verify the trigger and `date_changes` column before distributing a new app.

The new app requires `date_changes`; do not release it before the migration.
Production migration was applied on 2026-09-07 to `[production-project-omitted]`.
Local and remote histories both contain eight migrations. Post-apply checks
confirmed the new column/trigger, enabled RLS and all four Todo policies.
Row counts remained 21 Todos and 287 legacy Calendar copies.
The rollout includes support for old clients' array-only complete/undo writes.

## Conflict rules and limitations

- General fields use the supplied UTC edit timestamp; a late, older write is
  rejected by the row trigger. The old server-arrival-time trigger is replaced.
- Date changes keep timestamped true **and false** values per date; independent
  dates merge. False wins equal timestamps. Date-change entries are retained.
  Size grows with distinct dates, not each toggle (the key is overwritten).
  Do not prune old false values based only on age or agreement with the current
  set: a returning stale device could restore the old true value. Compaction
  needs an acknowledged synchronization checkpoint or a stale-client cutoff.
- A deletion wins equal timestamps. An explicit newer edit can restore an item.
  Server tombstones must be retained while stale clients can return.
- Missing local rows never implicitly delete server rows. Deletions are explicit.
- Device clocks must be reasonably accurate. Existing historical server timestamps
  cannot be converted back into the user's original offline edit time.
- The trigger translates older clients' array changes into timestamped records,
  but older clients still have their old local merge behavior. Full guarantees require the new client on both
  devices; existing clients must be included in staged rollout testing.
- Flutter's serialized operation queue prevents overlapping writes within this
  screen. It is not a cross-device transaction; the database trigger is essential.

Rollback: keep the new column (older clients ignore it). Reverting to the old
timestamp trigger reintroduces conflict risk, so stop distribution and inspect
data before any rollback. Do not drop rows or columns as a rollback shortcut.
