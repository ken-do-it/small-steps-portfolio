-- Run ONLY in a disposable/local database after migrations, with ON_ERROR_STOP.
-- All fixture data is rolled back. Tests exercise the real upsert trigger.
begin;
insert into auth.users(id) values ('00000000-0000-0000-0000-000000000034');

insert into public.todos(user_id,id,title,scheduled_date,updated_at)
values ('00000000-0000-0000-0000-000000000034','conflict-test','new','2026-09-06','2026-09-06 10:00:00Z');
insert into public.todos(user_id,id,title,scheduled_date,updated_at)
values ('00000000-0000-0000-0000-000000000034','conflict-test','stale','2026-09-06','2026-09-06 09:00:00Z')
on conflict(user_id,id) do update set title=excluded.title, updated_at=excluded.updated_at;
do $$ begin
  if not exists(select 1 from public.todos where id='conflict-test' and title='new'
     and updated_at='2026-09-06 10:00:00Z') then raise exception 'stale edit won'; end if;
end $$;

update public.todos set completed_dates=array['2026-09-06']::date[],
  date_changes='{"c:2026-09-06":{"at":"2026-09-06T11:00:00Z","value":true}}',
  updated_at='2026-09-06 11:00:00Z' where id='conflict-test';
update public.todos set completed_dates='{}',
  date_changes='{"c:2026-09-06":{"at":"2026-09-06T12:00:00Z","value":false}}',
  updated_at='2026-09-06 12:00:00Z' where id='conflict-test';
update public.todos set completed_dates=array['2026-09-06']::date[],
  date_changes='{"c:2026-09-06":{"at":"2026-09-06T11:00:00Z","value":true}}',
  updated_at='2026-09-06 11:00:00Z' where id='conflict-test';
do $$ begin
  if exists(select 1 from public.todos where id='conflict-test' and cardinality(completed_dates)<>0)
    then raise exception 'completion cancellation lost'; end if;
end $$;

-- An older general edit may carry an independent completion on another date.
update public.todos set completed_dates=array['2026-09-07']::date[],
  date_changes='{"c:2026-09-07":{"at":"2026-09-06T11:30:00Z","value":true}}',
  title='older title', updated_at='2026-09-06 11:30:00Z' where id='conflict-test';
do $$ begin
  if not exists(select 1 from public.todos where id='conflict-test' and title='new'
    and completed_dates=array['2026-09-07']::date[]) then raise exception 'independent completion lost'; end if;
end $$;

update public.todos set deleted_at='2026-09-06 13:00:00Z',updated_at='2026-09-06 13:00:00Z'
where id='conflict-test';
insert into public.todos(user_id,id,title,scheduled_date,updated_at,deleted_at)
values ('00000000-0000-0000-0000-000000000034','conflict-test','resurrection','2026-09-06','2026-09-06 12:30:00Z',null)
on conflict(user_id,id) do update set title=excluded.title, updated_at=excluded.updated_at,deleted_at=null;
do $$ begin
  if exists(select 1 from public.todos where id='conflict-test' and deleted_at is null)
    then raise exception 'stale item resurrected'; end if;
end $$;

-- A tombstone arriving before the first create must also block a delayed insert.
insert into public.todos(user_id,id,title,scheduled_date,updated_at,deleted_at)
values ('00000000-0000-0000-0000-000000000034','delete-first','Deleted todo','1970-01-01','2026-09-06 13:00:00Z','2026-09-06 13:00:00Z');
insert into public.todos(user_id,id,title,scheduled_date,updated_at,deleted_at)
values ('00000000-0000-0000-0000-000000000034','delete-first','delayed','2026-09-06','2026-09-06 12:00:00Z',null)
on conflict(user_id,id) do update set title=excluded.title, updated_at=excluded.updated_at,deleted_at=null;
do $$ begin
  if exists(select 1 from public.todos where id='delete-first' and deleted_at is null)
    then raise exception 'late create resurrected'; end if;
end $$;
-- INSERT must validate and derive arrays just as UPDATE does.
insert into public.todos(user_id,id,title,scheduled_date,updated_at,completed_dates,date_changes)
values ('00000000-0000-0000-0000-000000000034','insert-cancel','cancel','2026-09-06','2026-09-06 12:00:00Z',
array['2026-09-06']::date[], '{"c:2026-09-06":{"at":"2026-09-06T12:00:00+00:00","value":false}}');
do $$ begin
  if exists(select 1 from public.todos where id='insert-cancel' and cardinality(completed_dates)<>0)
    then raise exception 'INSERT ignored explicit cancellation'; end if;
end $$;
update public.todos set completed_dates=array['2026-09-06']::date[],
date_changes='{"c:2026-09-06":{"at":"2026-09-06T12:00:00Z","value":true}}'
where id='insert-cancel';
do $$ begin
  if exists(select 1 from public.todos where id='insert-cancel' and cardinality(completed_dates)<>0)
    then raise exception 'timezone tie resurrected completion'; end if;
end $$;

-- Exercise the trigger as the actual client role, including RLS isolation.
insert into public.todos(user_id,id,title,scheduled_date,updated_at,completed_dates)
values ('00000000-0000-0000-0000-000000000034','old-client','legacy','2026-09-06','2026-09-06 10:00:00Z',array['2026-09-06']::date[]);
update public.todos set completed_dates='{}',updated_at='2026-09-06 11:00:00Z' where id='old-client';
do $$ begin
  if exists(select 1 from public.todos where id='old-client' and cardinality(completed_dates)<>0)
    then raise exception 'old client cannot cancel completion'; end if;
end $$;
update public.todos set completed_dates=array['2026-09-06']::date[],updated_at='2026-09-06 12:00:00Z' where id='old-client';
do $$ begin
  if not exists(select 1 from public.todos where id='old-client' and cardinality(completed_dates)=1)
    then raise exception 'old client cannot complete again'; end if;
end $$;

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000034',true);
set local role authenticated;
insert into public.todos(user_id,id,title,scheduled_date,updated_at)
values ('00000000-0000-0000-0000-000000000034','role-test','own','2026-09-06','2026-09-06 14:00:00Z');
update public.todos set title='own newer',updated_at='2026-09-06 15:00:00Z' where id='role-test';
do $$ begin
  if not exists(select 1 from public.todos where id='role-test' and title='own newer')
    then raise exception 'authenticated trigger failed'; end if;
  begin
    insert into public.todos(user_id,id,title,scheduled_date,updated_at)
    values ('00000000-0000-0000-0000-000000000035','forbidden','other','2026-09-06',now());
    raise exception 'cross-account insert unexpectedly allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
rollback;
