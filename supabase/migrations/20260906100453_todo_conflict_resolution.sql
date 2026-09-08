-- Apply before releasing the client that sends date_changes.
begin;

alter table public.todos add column if not exists date_changes jsonb not null default '{}';

create or replace function private.resolve_todo_conflict()
returns trigger language plpgsql set search_path = '' as $$
declare
  incoming public.todos;
  changes jsonb;
  entry record;
  day date;
  previous_change jsonb;
  key text;
  old_time timestamptz;
  new_time timestamptz;
  legacy_update boolean := false;
begin
  incoming := new;
  if tg_op = 'UPDATE' then
    legacy_update := incoming.date_changes = old.date_changes;
  end if;
  if jsonb_typeof(incoming.date_changes) <> 'object' then
    raise exception 'date_changes must be an object';
  end if;
  -- Seed old clients' positive values. Explicit false values in date_changes
  -- represent cancellation and must never be replaced by a set union.
  foreach day in array incoming.completed_dates loop
    key := 'c:' || day::text;
    if not (incoming.date_changes ? key) then
      incoming.date_changes := incoming.date_changes || jsonb_build_object(key,
        jsonb_build_object('at', incoming.updated_at, 'value', true));
    end if;
  end loop;
  foreach day in array incoming.excluded_dates loop
    key := 'e:' || day::text;
    if not (incoming.date_changes ? key) then
      incoming.date_changes := incoming.date_changes || jsonb_build_object(key,
        jsonb_build_object('at', incoming.updated_at, 'value', true));
    end if;
  end loop;
  changes := '{}';
  if tg_op = 'UPDATE' then

  -- Older clients update the arrays but do not send date_changes. Preserve
  -- their completion/cancellation actions during the staged rollout.
  if legacy_update then
    for day in select unnest(old.completed_dates || incoming.completed_dates) loop
      if (day = any(old.completed_dates)) <> (day = any(incoming.completed_dates)) then
        incoming.date_changes := incoming.date_changes || jsonb_build_object('c:' || day::text,
          jsonb_build_object('at', incoming.updated_at, 'value', day = any(incoming.completed_dates)));
      end if;
    end loop;
    for day in select unnest(old.excluded_dates || incoming.excluded_dates) loop
      if (day = any(old.excluded_dates)) <> (day = any(incoming.excluded_dates)) then
        incoming.date_changes := incoming.date_changes || jsonb_build_object('e:' || day::text,
          jsonb_build_object('at', incoming.updated_at, 'value', day = any(incoming.excluded_dates)));
      end if;
    end loop;
  end if;
  old_time := greatest(old.updated_at, old.deleted_at);
  new_time := greatest(incoming.updated_at, incoming.deleted_at);
  -- Deletion wins a tie; an explicit newer edit may restore an item.
  if old.deleted_at is not null and new_time <= old_time then return old; end if;
  if incoming.deleted_at is not null then
    if new_time < old_time then return old; end if;
    new := old;
    new.deleted_at := incoming.deleted_at;
    new.updated_at := new_time;
    return new;
  end if;

  changes := old.date_changes;
  foreach day in array old.completed_dates loop
    key := 'c:' || day::text;
    if not (changes ? key) then
      changes := changes || jsonb_build_object(key,
        jsonb_build_object('at', old.updated_at, 'value', true));
    end if;
  end loop;
  foreach day in array old.excluded_dates loop
    key := 'e:' || day::text;
    if not (changes ? key) then
      changes := changes || jsonb_build_object(key,
        jsonb_build_object('at', old.updated_at, 'value', true));
    end if;
  end loop;
  end if;
  for entry in select * from jsonb_each(incoming.date_changes) loop
    if entry.key !~ '^[ce]:[0-9]{4}-[0-9]{2}-[0-9]{2}$'
       or jsonb_typeof(entry.value->'value') is distinct from 'boolean'
       or entry.value->>'at' is null then
      raise exception 'Invalid date change';
    end if;
    perform substring(entry.key from 3)::date;
    perform (entry.value->>'at')::timestamptz;
    previous_change := changes->entry.key;
    if previous_change is null
       or (entry.value->>'at')::timestamptz > (previous_change->>'at')::timestamptz
       or ((entry.value->>'at')::timestamptz = (previous_change->>'at')::timestamptz
           and (entry.value->>'value')::boolean = false) then
      changes := changes || jsonb_build_object(entry.key, entry.value);
    end if;
  end loop;
  if tg_op = 'UPDATE' and new_time <= old_time then new := old; else new := incoming; end if;
  if tg_op = 'UPDATE' then new.created_at := old.created_at; end if;
  new.date_changes := changes;
  select coalesce(array_agg(substring(j.key from 3)::date order by j.key), '{}'::date[])
    into new.completed_dates from jsonb_each(changes) j
    where j.key like 'c:%' and (j.value->>'value')::boolean;
  select coalesce(array_agg(substring(j.key from 3)::date order by j.key), '{}'::date[])
    into new.excluded_dates from jsonb_each(changes) j
    where j.key like 'e:%' and (j.value->>'value')::boolean;
  return new;
end;
$$;

-- No SECURITY DEFINER: table ownership policies still govern all writes.
revoke all on function private.resolve_todo_conflict() from public;
drop trigger if exists todos_set_updated_at on public.todos;
create trigger todos_resolve_conflict before insert or update on public.todos
for each row execute function private.resolve_todo_conflict();

commit;
