-- CMS yaş grubu (persona_users p_age_group) ve kırılım (segment_breakdown): küçük grup gizleme, personalar sayılmaz,
-- profilsiz hesap "bilinmiyor", yetki yalnız servis anahtarında.
begin;
create extension if not exists pgtap with schema extensions;
select plan(10);

select is(private.age_group(null), null, 'Yaşı bilinmeyen gruba girmez');
select is(private.age_group(18), '18-24', '18 → 18-24');
select is(private.age_group(34), '25-34', '34 → 25-34');
select is(private.age_group(60), '45+', '60 → 45+');

-- 6 kadın (25-34), 2 erkek: erkekler küçük grup
insert into auth.users (id, aud, role, email)
select ('a0000000-0000-4000-8000-00000000000' || i)::uuid, 'authenticated', 'authenticated', 's' || i || '@test.local'
from generate_series(1, 8) i;
create or replace function pg_temp.onboard(uid uuid, g text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
  select public.complete_onboarding('S', (current_date - interval '30 years')::date, g::public.gender, null);
$$;
set local role authenticated;
select pg_temp.onboard(('a0000000-0000-4000-8000-00000000000' || i)::uuid, case when i <= 6 then 'k' else 'e' end)
from generate_series(1, 8) i;
reset role;

create temp table seg_members as
select jsonb_agg(jsonb_build_object('user_id', 'a0000000-0000-4000-8000-00000000000' || i, 'step', case when i <= 3 then 2 else 1 end))
       || '[{"user_id":"b0000000-0000-4000-8000-000000000001","step":1}]'::jsonb as m
from generate_series(1, 8) i;

select is((select public.segment_breakdown(m, 'gender', 'funnel', 2) -> 'groups' -> 0 ->> 'key' from seg_members), 'k',
          '5 ve üstü grup görünür');
select is((select public.segment_breakdown(m, 'gender', 'funnel', 2) -> 'groups' -> 0 -> 'counts' from seg_members),
          '[6, null]'::jsonb, 'Grup içindeki 1-4 arası sayı açık yazılmaz');
select is((select (public.segment_breakdown(m, 'gender', 'funnel', 2) ->> 'hidden_accounts')::int from seg_members), 2,
          '5 altındaki küçük gruplar gizlenir');
select is((select (public.segment_breakdown(m, 'gender', 'funnel', 2) ->> 'unknown_accounts')::int from seg_members), 1,
          'Profilsiz hesap bilinmiyor sayılır');
select throws_ok($$ select public.segment_breakdown('[]', 'religion', 'funnel', 1) $$, 'bad_request', 'Bilinmeyen kırılım reddedilir');

set local role authenticated;
select throws_ok($$ select public.segment_breakdown('[]', 'gender', 'funnel', 1) $$, '42501', NULL, 'Kırılım istemciye kapalı');
reset role;

select * from finish();
rollback;
