-- =========================================================
-- Attendance fixes. Safe to re-run. Changes no attendance or devotee data.
-- Run after devotee_profile_revamp.sql and the sheet_export migration.
-- =========================================================
begin;

-- ---------------------------------------------------------
-- 1. Percentages count only the sessions a devotee was marked in
--
-- Before, every session since the joining date counted, marked or not. A
-- devotee back from dormant was therefore absent for the whole time away,
-- and past sessions changed whenever somebody went dormant or left.
-- The roster already decides who gets a mark, so the marks are the record.
-- ---------------------------------------------------------
create or replace view public.attendance_summary_by_location with (security_invoker = true) as
 with counts as (
   select s.id as session_id, s.location_id, s.session_date,
          count(m.id) as total_members,
          count(m.id) filter (where a.present) as present_count
     from public.sessions s
     left join public.attendance a on a.session_id = s.id
     left join public.members m on m.id = a.member_id and m.joined_on <= s.session_date
    where s.event_id is null
    group by s.id, s.location_id, s.session_date
 )
 select c.location_id, l.name as location_name, c.session_date,
        case when c.total_members = 0 then 0::numeric
             else round(c.present_count::numeric / c.total_members::numeric * 100::numeric, 2) end as avg_attendance_percentage,
        c.present_count, c.total_members
   from counts c join public.locations l on l.id = c.location_id;

create or replace view public.attendance_summary_by_member with (security_invoker = true) as
 with totals as (
   select m.id as member_id, m.full_name, m.location_id,
          count(s.id) as total_sessions,
          count(s.id) filter (where a.present) as attended_sessions
     from public.members m
     left join public.attendance a on a.member_id = m.id
     left join public.sessions s
       on s.id = a.session_id and s.event_id is null and s.session_date >= m.joined_on
    where m.status = 'active'
    group by m.id, m.full_name, m.location_id
 )
 select t.member_id, t.full_name, t.location_id, l.name as location_name,
        t.total_sessions, t.attended_sessions,
        case when t.total_sessions = 0 then 0::numeric
             else round(t.attended_sessions::numeric / t.total_sessions::numeric * 100::numeric, 2) end as attendance_percentage
   from totals t join public.locations l on l.id = t.location_id;

-- The Google Sheet export uses the same rule. Its columns are unchanged.
create or replace view private.sheet_export as
with reg as (
  select m.id as member_id, s.id as session_id, s.session_date, a.present,
         row_number() over (partition by m.id order by s.session_date desc) as rn
  from public.members m
  join public.attendance a on a.member_id = m.id
  join public.sessions s
    on s.id = a.session_id
   and s.session_date >= m.joined_on
   and s.event_id is null
), stats as (
  select r.member_id,
         count(*)                                        as total_sessions,
         count(*) filter (where r.present)               as attended_sessions,
         max(r.session_date) filter (where r.present)    as last_attended,
         count(*) filter (where r.present and r.rn <= 4) as attended_last_4,
         count(*) filter (where r.present and r.rn <= 8) as attended_last_8,
         count(*) filter (where r.rn <= 8)               as eligible_last_8
    from reg r
   group by r.member_id
), events as (
  select a.member_id, count(*) as events_attended
    from public.attendance a join public.sessions s on s.id = a.session_id
   where a.present and s.event_id is not null
   group by a.member_id
)
select
  o.member_id, o.location_name, o.location_kind, o.full_name, o.phone,
  o.devotee_type, o.status, o.status_changed_on, o.joined_on,
  o.current_rounds, o.rounds_recorded_on,
  o.occupation_status, o.org_name, o.job_role, o.work_city,
  o.study_institution, o.study_course, o.study_year,
  o.highest_qualification, o.qualification_field,
  coalesce(st.total_sessions, 0)    as total_sessions,
  coalesce(st.attended_sessions, 0) as attended_sessions,
  case when coalesce(st.total_sessions, 0) = 0 then null
       else round(100.0 * st.attended_sessions / st.total_sessions, 1) end as attendance_pct,
  coalesce(st.attended_last_4, 0)   as attended_last_4,
  st.last_attended,
  coalesce(ev.events_attended, 0)   as events_attended,
  (o.status = 'active' and coalesce(st.eligible_last_8, 0) >= 8 and coalesce(st.attended_last_8, 0) = 0) as maybe_dormant
from public.member_overview o
left join stats  st on st.member_id = o.member_id
left join events ev on ev.member_id = o.member_id;

-- ---------------------------------------------------------
-- 2. Only super admins can delete sessions and marks
--
-- The app never offered this to location admins, but the "for all" policies
-- allowed it. A restrictive policy narrows deletes and leaves reading,
-- marking and editing exactly as they were.
-- ---------------------------------------------------------
drop policy if exists sessions_delete_super_admin on public.sessions;
create policy sessions_delete_super_admin on public.sessions
  as restrictive for delete to authenticated
  using (private."current_role"() = 'super_admin');

drop policy if exists attendance_delete_super_admin on public.attendance;
create policy attendance_delete_super_admin on public.attendance
  as restrictive for delete to authenticated
  using (private."current_role"() = 'super_admin');

commit;
