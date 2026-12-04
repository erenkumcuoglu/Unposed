-- Görünen adda telefon numarası: art arda iki rakam ya da ikiden fazla rakam reddedilir (Unicode rakamlar dahil).
begin;
create extension if not exists pgtap with schema extensions;
select plan(6);
insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select throws_ok($$ select public.complete_onboarding('Ali 0 5', '1990-01-01', 'k') $$, 'invalid_name_digits', 'Aradaki boşluk atlanır');
select throws_ok($$ select public.complete_onboarding('Ayşe ０５', '1990-01-01', 'k') $$, 'invalid_name_digits', 'Tam genişlik rakam');
select throws_ok($$ select public.complete_onboarding('A1b2c3', '1990-01-01', 'k') $$, 'invalid_name_digits', 'İkiden fazla rakam');
select lives_ok($$ select public.complete_onboarding('R2D2', '1990-01-01', 'k') $$, 'Ayrık iki rakam serbest');
reset role;
select throws_ok($$ update public.profiles set display_name = 'Mert ٠٥٣٢' where id = '11111111-1111-4111-8111-111111111111' $$,
                 'invalid_name_digits', 'Ad değişikliğinde de geçerli (Arapça-Hint rakam)');
select lives_ok($$ update public.profiles set birth_year = 1991 where id = '11111111-1111-4111-8111-111111111111' $$,
                'Ad değişmeyen güncelleme etkilenmez');
select * from finish();
rollback;
