alter table public.calendar_events
  add column if not exists calendar_id text not null default 'primary',
  add column if not exists calendar_name text,
  add column if not exists calendar_color text;

alter table public.calendar_events
  drop constraint if exists calendar_events_user_id_google_event_id_key;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.calendar_events'::regclass
      and conname = 'calendar_events_user_calendar_google_event_key'
  ) then
    alter table public.calendar_events
      add constraint calendar_events_user_calendar_google_event_key
      unique (user_id, calendar_id, google_event_id);
  end if;
end $$;

create index if not exists calendar_events_user_calendar_starts_idx
  on public.calendar_events (user_id, calendar_id, starts_at);

grant select, insert, update, delete on public.calendar_events to authenticated;;
