begin;

-- Keep legacy attendance rows and enforce account ownership on every browser request.
alter table public.attendance enable row level security;
revoke all on table public.attendance from public, anon, authenticated;
grant select, delete on table public.attendance to authenticated;
grant insert (user_id, attendance_date, subject_id, status),
      update (user_id, attendance_date, subject_id, status)
  on table public.attendance to authenticated;

-- A restrictive policy continues to apply when an older permissive policy is present.
create policy attendance_tracker_owner_boundary on public.attendance
  as restrictive for all to public
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy attendance_tracker_owner_access on public.attendance
  as permissive for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Published signups depend on the owner policy and the semester settings migration.
do $$
begin
  if to_regclass('public.attendance_semesters') is null then
    raise exception 'Apply the attendance_semesters migration first';
  end if;
end
$$;

create function public.attendance_signup_ready()
returns boolean
language sql
stable
set search_path = ''
as $$ select true $$;

revoke all on function public.attendance_signup_ready() from public;
grant execute on function public.attendance_signup_ready() to anon, authenticated;

commit;
