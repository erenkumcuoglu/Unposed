-- Kare silme, duygu ve not; karesi olmayanın yeni kişiyle etkileşimi.
begin;
create extension if not exists pgtap with schema extensions;
select plan(8);

insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
insert into storage.objects (bucket_id, name) values
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001.jpg'),
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001_t.jpg');

set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1999-01-01', 'e');
select public.set_location(41.01, 28.98, 'İstanbul');
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '2000-01-01', 'k');
select public.set_location(41.01, 28.98, 'İstanbul');
select public.create_photo('aaaaaaaa-0000-4000-8000-000000000001');

select throws_ok($$ select public.set_photo_caption('kizgin', null) $$, '23514', NULL, 'Listede olmayan duygu reddedilir');
select is(public.set_photo_caption('sakin', '  Moda sahilde   kahve ') -> 'active_photo' ->> 'note', 'Moda sahilde kahve', 'Not kırpılıp kaydedilir');
select throws_ok($$ select public.set_photo_caption('iyi', 'ikinci') $$, 'caption_locked', 'Not kare başına bir kez');
select is((select mood from public.feed() where is_mine), 'sakin', 'Duygu akışta görünür');

select is(public.delete_photo() -> 'active_photo', 'null'::jsonb, 'Kare silinir');
select is((select count(*)::int from public.feed() where is_mine), 0, 'Silinen kare akışta yok');
select throws_ok($$ select public.send_message(gen_random_uuid(), '22222222-2222-4222-8222-222222222222', 'Selam') $$,
                 'need_photo', 'Karesi olmayan yeni kişiye yazamaz');
select throws_ok($$ select public.set_photo_caption('iyi', null) $$, 'need_photo', 'Karesizken not yazılamaz');

select * from finish();
rollback;
