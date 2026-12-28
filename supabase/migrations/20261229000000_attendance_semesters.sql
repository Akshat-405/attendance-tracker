begin;

-- The existing client stores session identifiers in attendance.subject_id.
-- Check that the same column can also hold the new namespaced identifiers.
do $$
begin
  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'attendance'
      and column_name = 'subject_id'
      and (
        data_type = 'text'
        or (data_type = 'character varying' and
            (character_maximum_length is null or character_maximum_length >= 127))
      )
  ) then
    raise exception 'Verify public.attendance.subject_id can store v2 semester keys before applying this migration';
  end if;
end
$$;

create table public.attendance_semesters (
  user_id uuid not null references auth.users (id) on delete cascade,
  semester_id text not null check (
    semester_id = 'odd-2026' or
    semester_id ~ '^s-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  ),
  config jsonb not null check (
    jsonb_typeof(config) = 'object'
    and config ?& array['name','start','end','subjects','sessions','holidays','retiredSubjects','retiredSessions']
    and jsonb_typeof(config->'name') = 'string'
    and jsonb_typeof(config->'start') = 'string'
    and jsonb_typeof(config->'end') = 'string'
    and jsonb_typeof(config->'subjects') = 'array'
    and jsonb_typeof(config->'sessions') = 'array'
    and jsonb_typeof(config->'holidays') = 'array'
    and jsonb_typeof(config->'retiredSubjects') = 'array'
    and jsonb_typeof(config->'retiredSessions') = 'array'
  ),
  revision integer not null default 1 check (revision > 0),
  primary key (user_id, semester_id)
);

alter table public.attendance_semesters enable row level security;
revoke all on table public.attendance_semesters from public, anon, authenticated;
grant select, insert on table public.attendance_semesters to authenticated;
grant update (config, revision) on table public.attendance_semesters to authenticated;

create policy "Read own semester settings" on public.attendance_semesters
  for select to authenticated using ((select auth.uid()) = user_id);

create policy "Create own semester settings" on public.attendance_semesters
  for insert to authenticated with check ((select auth.uid()) = user_id);

create policy "Update own semester settings" on public.attendance_semesters
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

commit;
