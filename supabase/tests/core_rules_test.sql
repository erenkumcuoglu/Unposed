-- Çekirdek kurallar: kayıt (18+, davet kodu), satır düzeyi güvenlik, beğeni için kare şartı, karşılıklı beğeni → eşleşme.
-- Çalıştırma: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

-- İki test kullanıcısı
insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local');

create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');

select throws_ok($$ select public.complete_onboarding('A', ((now() at time zone 'Europe/Istanbul')::date - interval '18 years' + interval '1 day')::date, 'k') $$,
                 'underage', '18 yaşından küçük kayıt olamaz');
select throws_ok($$ select public.complete_onboarding('A', '2000-01-01', 'k', 'YOKKOD') $$,
                 'invalid_invite', 'Olmayan davet kodu reddedilir');
select lives_ok($$ select public.complete_onboarding('A', '2000-01-01', 'k') $$, 'Geçerli kayıt');
select is((public.set_location(41.01, 28.98, 'İstanbul') -> 'profile' -> 'home_city' ->> 'name'), 'İstanbul', 'Konumdan il');
select throws_ok($$ select public.set_location(37.33, -122.03, 'California') $$, 'outside_service_area', 'Türkiye dışı reddedilir');
select throws_ok($$ insert into public.likes values ('11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222', gen_random_uuid()) $$,
                 '42501', NULL, 'Tablolara doğrudan yazılamaz');

select pg_temp.login('22222222-2222-4222-8222-222222222222');
select lives_ok($$ select public.complete_onboarding('B', '1999-01-01', 'e') $$, 'İkinci kayıt');
select lives_ok($$ select public.set_location(41.01, 28.98, 'Istanbul') $$, 'İkinci konum (aksansız ad)');
select is((select count(*)::int from public.profiles), 1, 'Kullanıcı yalnızca kendi profilini görür');

-- Kareler: yükleme yerine depo kaydını doğrudan ekle (test için)
reset role;
insert into storage.objects (bucket_id, name) values
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001.jpg'),
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001_t.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001_t.jpg');
set local role authenticated;

select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.create_photo('bbbbbbbb-0000-4000-8000-000000000001');
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select throws_ok($$ select public.like_photo('bbbbbbbb-0000-4000-8000-000000000001') $$, 'need_photo', 'Karesi olmayan beğenemez');
select public.create_photo('aaaaaaaa-0000-4000-8000-000000000001');
select public.like_photo('bbbbbbbb-0000-4000-8000-000000000001');

select pg_temp.login('22222222-2222-4222-8222-222222222222');
select is((public.like_photo('aaaaaaaa-0000-4000-8000-000000000001') ->> 'matched')::boolean, true, 'Karşılıklı beğeni eşleşme açar');
select is((select count(*)::int from public.my_conversations()), 1, 'Eşleşme sohbet listesinde');

select * from finish();
rollback;
