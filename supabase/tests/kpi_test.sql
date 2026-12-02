-- Gece özeti: günün toplamları, persona eylemleri hariç; istemciye kapalı.
begin;
create extension if not exists pgtap with schema extensions;
select plan(4);
insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '1990-01-01', 'k');
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1990-01-01', 'e');
reset role;
create temp table base as select public.daily_kpis((now() at time zone 'Europe/Istanbul')::date) as k;
insert into persona.moderators (id, label, role) values ('99999999-9999-4999-8999-999999999999', 'm', 'admin');
insert into persona.accounts (user_id, created_by) values ('22222222-2222-4222-8222-222222222222', '99999999-9999-4999-8999-999999999999');
insert into public.photos (user_id, city_id, path, thumb_path, expires_at)
select u, 34, u::text || '/x.jpg', u::text || '/x_t.jpg', now() + interval '1 day'
from unnest(array['11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222']::uuid[]) u;
select private.grant_credits('11111111-1111-4111-8111-111111111111', 10, 'purchase', 'k1');
select private.spend('11111111-1111-4111-8111-111111111111', 3, 'boost', 'k2');
select is(((public.daily_kpis((now() at time zone 'Europe/Istanbul')::date))->>'posts')::int - (select (k->>'posts')::int from base), 1, 'Persona karesi sayılmaz');
select is(((public.daily_kpis((now() at time zone 'Europe/Istanbul')::date))->>'credits_purchased')::int - (select (k->>'credits_purchased')::int from base), 10, 'Satın alınan kredi');
select is(((public.daily_kpis((now() at time zone 'Europe/Istanbul')::date))->>'credits_spent_boost')::int - (select (k->>'credits_spent_boost')::int from base), 3, 'Öne çıkarmaya harcanan');
set local role authenticated;
select throws_ok($$ select public.daily_kpis(current_date) $$, '42501', NULL, 'İstemciye kapalı');
select * from finish();
rollback;
