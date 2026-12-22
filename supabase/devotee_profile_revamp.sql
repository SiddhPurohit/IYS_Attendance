-- IYS devotee model revamp.  DRAFT, NOT APPLIED.
-- Supabase becomes the one source of truth for devotees; the Google Sheet is a
-- read-only report generated from it (see 02_sheet_export.sql).
-- Drops members.is_active (replaced by status). Ship with the app update that reads status;
-- the current app build stops working against this schema.

-- 1. Types ------------------------------------------------------------------
create type public.member_status       as enum ('active', 'dormant', 'left');
create type public.devotee_type        as enum ('youth', 'grihastha');
create type public.location_kind       as enum ('centre', 'group');
create type public.occupation_status   as enum ('student', 'working', 'self_employed', 'homemaker', 'not_working', 'retired');
create type public.qualification_level as enum ('school', 'diploma', 'graduate', 'postgraduate', 'doctorate', 'professional');

-- 2. Locations: centres run weekly programs; groups (e.g. a counsellor's group) only hold people
alter table public.locations
  add column kind public.location_kind not null default 'centre';

-- 3. Members: type, status (replaces is_active, which is dropped), spouse link, notes
alter table public.members
  add column devotee_type      public.devotee_type  not null default 'youth',
  add column status            public.member_status not null default 'active',
  add column status_changed_on date                 not null default current_date,
  add column status_note       text,
  add column spouse_member_id  uuid references public.members(id) on delete set null,
  add column notes             text,
  add column updated_at        timestamptz          not null default now(),
  add constraint members_spouse_not_self check (spouse_member_id is distinct from id);

-- Carry over the old flag, then drop it: status is the only source from here on.
update public.members
   set status = case when is_active then 'active' else 'dormant' end::public.member_status,
       status_changed_on = created_at::date;

create index members_location_status_idx on public.members (location_id, status);

-- status_changed_on and updated_at are set by the database, not the app.
create or replace function private.members_touch()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and new.status is distinct from old.status then
    new.status_changed_on := current_date;
  end if;
  new.updated_at := now();
  new.updated_by := coalesce(auth.uid(), new.updated_by);
  return new;
end $$;

create trigger members_touch
  before insert or update on public.members
  for each row execute function private.members_touch();

-- Two existing views read is_active, so they are recreated on status before the drop.
create or replace view public.attendance_summary_by_location with (security_invoker = true) as
 with eligible as (
   select s.id as session_id, m.id as member_id
     from public.sessions s
     join public.members m
       on m.location_id = s.location_id and m.status = 'active' and m.joined_on <= s.session_date
    where s.event_id is null
 ), counts as (
   select s.id as session_id, s.location_id, s.session_date,
          count(e.member_id) as total_members,
          count(a.id) filter (where a.present = true) as present_count
     from public.sessions s
     left join eligible e on e.session_id = s.id
     left join public.attendance a on a.session_id = e.session_id and a.member_id = e.member_id
    where s.event_id is null
    group by s.id, s.location_id, s.session_date
 )
 select c.location_id, l.name as location_name, c.session_date,
        case when c.total_members = 0 then 0::numeric
             else round(c.present_count::numeric / c.total_members::numeric * 100::numeric, 2) end as avg_attendance_percentage,
        c.present_count, c.total_members
   from counts c join public.locations l on l.id = c.location_id;

create or replace view public.attendance_summary_by_member with (security_invoker = true) as
 with eligible as (
   select m.id as member_id, s.id as session_id
     from public.members m
     join public.sessions s on s.location_id = m.location_id and s.session_date >= m.joined_on
    where m.status = 'active' and s.event_id is null
 ), totals as (
   select m.id as member_id, m.full_name, m.location_id,
          count(e.session_id) as total_sessions,
          count(a.id) filter (where a.present = true) as attended_sessions
     from public.members m
     left join eligible e on e.member_id = m.id
     left join public.attendance a on a.session_id = e.session_id and a.member_id = m.id
    where m.status = 'active'
    group by m.id, m.full_name, m.location_id
 )
 select t.member_id, t.full_name, t.location_id, l.name as location_name,
        t.total_sessions, t.attended_sessions,
        case when t.total_sessions = 0 then 0::numeric
             else round(t.attended_sessions::numeric / t.total_sessions::numeric * 100::numeric, 2) end as attendance_percentage
   from totals t join public.locations l on l.id = t.location_id;

alter table public.members drop column is_active;

-- Records are never deleted by admins: they set status instead. Only a super admin can delete.
drop policy members_scoped on public.members;
create policy members_read on public.members for select to authenticated
  using (private."current_role"() = 'super_admin' or location_id in (select private.accessible_locations()));
create policy members_insert on public.members for insert to authenticated
  with check (private."current_role"() = 'super_admin' or location_id in (select private.accessible_locations()));
create policy members_update on public.members for update to authenticated
  using      (private."current_role"() = 'super_admin' or location_id in (select private.accessible_locations()))
  with check (private."current_role"() = 'super_admin' or location_id in (select private.accessible_locations()));
create policy members_delete on public.members for delete to authenticated
  using (private."current_role"() = 'super_admin');

-- 4. Work and education, on members itself (admins see them, so no separate table) ----
alter table public.members
  add column occupation_status         public.occupation_status,
  -- working / self-employed
  add column org_name                  text,
  add column job_role                  text,
  add column work_city                 text,
  -- student (school pupils: study_course = 'School', study_year = class)
  add column study_institution         text,
  add column study_course              text,
  add column study_year                smallint check (study_year between 1 and 12),
  -- everyone: highest qualification completed
  add column highest_qualification     public.qualification_level,
  add column qualification_field       text,
  add column qualification_institution text,
  add column qualification_year        smallint check (qualification_year between 1950 and 2100),
  add column updated_by                uuid references public.profiles(id);

-- 5. Chanting: one row each time a devotee's daily rounds change ------------------
create table public.chanting_updates (
  id          uuid primary key default extensions.uuid_generate_v4(),
  member_id   uuid not null references public.members(id),
  rounds      smallint not null check (rounds between 0 and 64),
  recorded_on date not null default current_date,
  note        text,
  recorded_by uuid references public.profiles(id) default auth.uid(),
  created_at  timestamptz not null default now(),
  unique (member_id, recorded_on)
);
create index chanting_updates_member_idx on public.chanting_updates (member_id, recorded_on desc);

-- 6. RLS for chanting_updates: same location scoping as members; delete is super admin only
alter table public.chanting_updates enable row level security;

do $$
declare t text;
begin
  foreach t in array array['chanting_updates'] loop
    execute format($f$
      create policy %1$s_read on public.%1$I for select to authenticated
        using (private."current_role"() = 'super_admin' or exists (
          select 1 from public.members m where m.id = %1$I.member_id
             and m.location_id in (select private.accessible_locations())));
      create policy %1$s_insert on public.%1$I for insert to authenticated
        with check (private."current_role"() = 'super_admin' or exists (
          select 1 from public.members m where m.id = %1$I.member_id
             and m.location_id in (select private.accessible_locations())));
      create policy %1$s_update on public.%1$I for update to authenticated
        using (private."current_role"() = 'super_admin' or exists (
          select 1 from public.members m where m.id = %1$I.member_id
             and m.location_id in (select private.accessible_locations())))
        with check (private."current_role"() = 'super_admin' or exists (
          select 1 from public.members m where m.id = %1$I.member_id
             and m.location_id in (select private.accessible_locations())));
      create policy %1$s_delete on public.%1$I for delete to authenticated
        using (private."current_role"() = 'super_admin');
    $f$, t);
  end loop;
end $$;

revoke all on public.chanting_updates from anon, public;
grant select, insert, update, delete on public.chanting_updates to authenticated, service_role;

-- 7. One view the app (and the report) reads: member + location + current rounds -----
create view public.member_overview with (security_invoker = true) as
select
  m.id as member_id, m.full_name, m.phone, m.email, m.dob,
  m.location_id, l.name as location_name, l.kind as location_kind,
  m.devotee_type, m.status, m.status_changed_on, m.status_note, m.joined_on,
  m.spouse_member_id, m.notes,
  c.rounds as current_rounds, c.recorded_on as rounds_recorded_on,
  m.occupation_status, m.org_name, m.job_role, m.work_city,
  m.study_institution, m.study_course, m.study_year,
  m.highest_qualification, m.qualification_field, m.qualification_institution, m.qualification_year,
  m.updated_at, m.updated_by
from public.members m
join public.locations l on l.id = m.location_id
left join lateral (
  select cu.rounds, cu.recorded_on from public.chanting_updates cu
   where cu.member_id = m.id order by cu.recorded_on desc limit 1
) c on true;

-- Follow-up lists (yatras etc.): active devotees only; dormant and left are kept but never listed.
create view public.followup_candidates with (security_invoker = true) as
select member_id, full_name, phone, location_name, devotee_type, current_rounds, occupation_status
  from public.member_overview
 where status = 'active';

revoke all on public.member_overview, public.followup_candidates from anon, public;
grant select on public.member_overview, public.followup_candidates to authenticated, service_role;
