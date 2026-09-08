# Supabase source of truth

Database schema changes are defined only in `migrations/`, in timestamp order.
Do not add or run standalone schema setup SQL files alongside the migrations,
because they can drift from later permission and policy changes.

Edge Function source is kept in `functions/<function-name>/index.ts`.

New `public` tables, sequences, and functions are private by default for
objects owned by `postgres`. Every app-facing object must grant only the roles
and operations it needs in the same migration that creates it. Also keep
**Data API > Automatically expose new tables and functions** disabled: defaults
owned by Supabase's internal `supabase_admin` role are platform-managed and
cannot be changed by this repository's migrations.

Before deploying database changes, compare local and linked migration history:

```sh
npx supabase migration list --linked
```

After pulling or adding migrations, verify that a local reset succeeds before
committing whenever Docker is available:

```sh
npx supabase db reset
```
