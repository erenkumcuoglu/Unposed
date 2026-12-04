-- Reklam ölçümü rıza kaydı: kullanıcı yalnız kendi adına ekler, okuyamaz, değiştiremez.
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

insert into auth.users (id, aud, role, email) values
  ('a1111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'ac1@test.local'),
  ('a2222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'ac2@test.local');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
set local role authenticated;
select pg_temp.login('a1111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '2000-01-01', 'k', null);
select pg_temp.login('a2222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '2000-01-01', 'e', null);

select pg_temp.login('a1111111-1111-4111-8111-111111111111');
select lives_ok($$ select public.record_ad_consent('ios', true, '2026-12-04') $$, 'Rıza verilir');
select lives_ok($$ select public.record_ad_consent('ios', false, '2026-12-04') $$, 'Rıza geri alınır');
select throws_ok($$ insert into public.ad_consent (user_id, platform, granted, text_version)
                    values ('a2222222-2222-4222-8222-222222222222', 'ios', true, 'x') $$,
                 '42501', NULL, 'Başkası adına satır eklenemez');
select throws_ok($$ select count(*) from public.ad_consent $$, '42501', NULL, 'Kayıtlar istemciden okunamaz');
select throws_ok($$ select public.record_ad_consent('web', true, '2026-12-04') $$, 'bad_request', 'Bilinmeyen platform reddedilir');
reset role;

select is((select array_agg(granted order by id) from public.ad_consent where user_id = 'a1111111-1111-4111-8111-111111111111'),
          array[true, false], 'Verme ve geri alma ayrı satırlar, sürümle');

select * from finish();
rollback;
