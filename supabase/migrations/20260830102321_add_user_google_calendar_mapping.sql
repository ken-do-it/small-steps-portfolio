
create table public.google_calendar_connections (
  user_id uuid primary key references auth.users(id) on delete cascade,
  calendar_id text not null default 'primary',
  calendar_email text,
  sync_enabled boolean not null default false,
  sync_direction text not null default 'app_to_google'
    check (sync_direction in ('app_to_google')),
  connected_at timestamptz,
  last_synced_at timestamptz,
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.google_calendar_connections enable row level security;

create policy "Users can read own calendar connection"
on public.google_calendar_connections for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users can insert own calendar connection"
on public.google_calendar_connections for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "Users can update own calendar connection"
on public.google_calendar_connections for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "Users can delete own calendar connection"
on public.google_calendar_connections for delete
to authenticated
using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.google_calendar_connections to authenticated;
revoke all on public.google_calendar_connections from anon;

create table public.google_calendar_event_links (
  user_id uuid not null,
  todo_id text not null,
  google_event_id text not null,
  calendar_id text not null default 'primary',
  google_etag text,
  last_synced_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, todo_id),
  constraint google_calendar_event_links_todo_fkey
    foreign key (todo_id, user_id)
    references public.todos(id, user_id)
    on delete cascade,
  constraint google_calendar_event_links_event_unique
    unique (user_id, calendar_id, google_event_id)
);

alter table public.google_calendar_event_links enable row level security;

create policy "Users can read own calendar event links"
on public.google_calendar_event_links for select
to authenticated
using ((select auth.uid()) = user_id);

create policy "Users can insert own calendar event links"
on public.google_calendar_event_links for insert
to authenticated
with check ((select auth.uid()) = user_id);

create policy "Users can update own calendar event links"
on public.google_calendar_event_links for update
to authenticated
using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);

create policy "Users can delete own calendar event links"
on public.google_calendar_event_links for delete
to authenticated
using ((select auth.uid()) = user_id);

grant select, insert, update, delete on public.google_calendar_event_links to authenticated;
revoke all on public.google_calendar_event_links from anon;
;
