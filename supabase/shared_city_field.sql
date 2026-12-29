-- One shared "city" per devotee (where they are based), replacing work_city.
-- work_city was empty for every devotee when this ran, so nothing is lost.
-- Ship together with the app build that reads and writes `city`.
begin;
alter table public.members rename column work_city to city;
alter view public.member_overview rename column work_city to city;
alter view private.sheet_export rename column work_city to city;
comment on column public.members.city is
  'City or area the devotee is based in. Asked of everyone, students and Outstation devotees included.';
commit;
