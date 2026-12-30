-- Move a youth devotee to grihastha when they marry, and add or link the
-- spouse, in one step ("Mark as married" on the devotee page).
--
-- The couple stays at the husband's centre: a new spouse is added there.
-- Attendance history needs nothing: attendance rows hang off member_id, and
-- the summary views and the sheet export count a devotee's own rows.
--
-- Adds only columns and appends them at the END of the two views (the only
-- change CREATE OR REPLACE VIEW allows), so the current app build and the
-- nightly sheet sync keep working before and after.
begin;

-- 1. When the type last changed (set by the trigger) and the wedding date.
alter table public.members
  add column devotee_type_changed_on date,
  add column married_on date;

comment on column public.members.devotee_type_changed_on is
  'Day devotee_type last changed, e.g. youth to grihastha. Set by the database.';
comment on column public.members.married_on is
  'Wedding date, if an admin entered it.';

-- 2. One person can be the spouse of at most one devotee.
create unique index members_spouse_unique
  on public.members (spouse_member_id)
  where spouse_member_id is not null;

-- 3. The touch trigger also stamps a change of type.
create or replace function private.members_touch()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and new.status is distinct from old.status then
    new.status_changed_on := current_date;
  end if;
  if tg_op = 'UPDATE' and new.devotee_type is distinct from old.devotee_type then
    new.devotee_type_changed_on := current_date;
  end if;
  new.updated_at := now();
  new.updated_by := coalesce(auth.uid(), new.updated_by);
  return new;
end $$;

-- 4. Mark a devotee as married. Pass p_spouse to link an existing devotee,
-- or p_spouse_name (and optionally p_spouse_phone) to add the spouse as a new
-- devotee at the same centre. Both become grihastha and point at each other.
-- Returns the spouse's id. SECURITY INVOKER: the admin's own RLS applies, so
-- an admin can only do this for devotees at centres they hold.
create or replace function public.mark_married(
  p_member       uuid,
  p_spouse       uuid default null,
  p_spouse_name  text default null,
  p_spouse_phone text default null,
  p_married_on   date default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_member  public.members%rowtype;
  v_spouse  uuid := p_spouse;
  v_linked  uuid;
  v_rows    int;
begin
  select * into v_member from public.members where id = p_member for update;
  if not found then
    raise exception 'Devotee not found, or not at a centre you hold.';
  end if;
  if v_member.spouse_member_id is not null then
    raise exception '% is already linked to a spouse.', v_member.full_name;
  end if;
  if p_married_on is not null and p_married_on > current_date then
    raise exception 'The wedding date cannot be in the future.';
  end if;

  if v_spouse is null then
    if coalesce(btrim(p_spouse_name), '') = '' then
      raise exception 'Give the spouse''s name, or pick an existing devotee.';
    end if;
    insert into public.members
      (full_name, phone, location_id, devotee_type, joined_on, city,
       married_on, created_by)
    values
      (btrim(p_spouse_name), nullif(btrim(p_spouse_phone), ''),
       v_member.location_id, 'grihastha', current_date, v_member.city,
       p_married_on, auth.uid())
    returning id into v_spouse;
  else
    if v_spouse = p_member then
      raise exception 'A devotee cannot be their own spouse.';
    end if;
    select spouse_member_id into v_linked
      from public.members where id = v_spouse for update;
    if not found then
      raise exception 'Spouse not found, or not at a centre you hold.';
    end if;
    if v_linked is not null then
      raise exception 'That devotee is already linked to a spouse.';
    end if;
  end if;

  -- Both rows in one statement, so neither is left half linked.
  update public.members
     set devotee_type     = 'grihastha',
         married_on       = coalesce(p_married_on, married_on),
         spouse_member_id = case when id = p_member then v_spouse else p_member end
   where id in (p_member, v_spouse);
  get diagnostics v_rows = row_count;
  if v_rows <> 2 then
    raise exception 'Could not update both devotees.';
  end if;

  return v_spouse;
end $$;

revoke all on function public.mark_married(uuid, uuid, text, text, date) from public, anon;
grant execute on function public.mark_married(uuid, uuid, text, text, date) to authenticated;

-- 5. member_overview: same columns as today, plus three at the end.
create or replace view public.member_overview with (security_invoker = true) as
select
  m.id as member_id, m.full_name, m.phone, m.email, m.dob,
  m.location_id, l.name as location_name, l.kind as location_kind,
  m.devotee_type, m.status, m.status_changed_on, m.status_note, m.joined_on,
  m.spouse_member_id, m.notes,
  c.rounds as current_rounds, c.recorded_on as rounds_recorded_on,
  m.occupation_status, m.org_name, m.job_role, m.city,
  m.study_institution, m.study_course, m.study_year,
  m.highest_qualification, m.qualification_field, m.qualification_institution, m.qualification_year,
  m.updated_at, m.updated_by,
  -- new
  m.devotee_type_changed_on, m.married_on, sp.full_name as spouse_name
from public.members m
join public.locations l on l.id = m.location_id
left join public.members sp on sp.id = m.spouse_member_id
left join lateral (
  select cu.rounds, cu.recorded_on from public.chanting_updates cu
   where cu.member_id = m.id order by cu.recorded_on desc limit 1
) c on true;

-- 6. Sheet export: same columns as today, plus spouse and wedding date at the
-- end. The Apps Script picks columns by name, so it ignores these until two
-- lines are added to DIRECTORY_COLS.
create or replace view private.sheet_export as
with reg as (
  select m.id as member_id, s.id as session_id, s.session_date, a.present,
         row_number() over (partition by m.id order by s.session_date desc) as rn
    from public.members m
    join public.attendance a on a.member_id = m.id
    join public.sessions s
      on s.id = a.session_id and s.session_date >= m.joined_on and s.event_id is null
), stats as (
  select r.member_id,
         count(*)                                         as total_sessions,
         count(*) filter (where r.present)                as attended_sessions,
         max(r.session_date) filter (where r.present)     as last_attended,
         count(*) filter (where r.present and r.rn <= 4)  as attended_last_4,
         count(*) filter (where r.present and r.rn <= 8)  as attended_last_8,
         count(*) filter (where r.rn <= 8)                as eligible_last_8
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
  o.occupation_status, o.org_name, o.job_role, o.city,
  o.study_institution, o.study_course, o.study_year,
  o.highest_qualification, o.qualification_field,
  coalesce(st.total_sessions, 0)    as total_sessions,
  coalesce(st.attended_sessions, 0) as attended_sessions,
  case when coalesce(st.total_sessions, 0) = 0 then null
       else round(100.0 * st.attended_sessions / st.total_sessions, 1) end as attendance_pct,
  coalesce(st.attended_last_4, 0)   as attended_last_4,
  st.last_attended,
  coalesce(ev.events_attended, 0)   as events_attended,
  (o.status = 'active' and coalesce(st.eligible_last_8, 0) >= 8
                       and coalesce(st.attended_last_8, 0) = 0) as maybe_dormant,
  -- new
  o.spouse_name, o.married_on
from public.member_overview o
left join stats  st on st.member_id = o.member_id
left join events ev on ev.member_id = o.member_id;

revoke all on private.sheet_export from public, anon, authenticated;

notify pgrst, 'reload schema';
commit;
