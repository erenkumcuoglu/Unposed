-- Sohbet ve kredi kuralları: günlük ücretsiz kota, mesaj başı kredi, eşleşmeden tek mesaj, filtre ve şehir bedeli,
-- davet ödülü, istemcinin krediyi kendine yazamaması.
-- Çalıştırma: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select plan(19);

insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local'),
  ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', 'c@test.local');

create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;

-- Bedeller sabit olsun (testler örnek değerlerden bağımsız)
update public.app_config set value = '2' where key = 'free_messages_per_day';
update public.app_config set value = '1' where key = 'cost_message';
update public.app_config set value = '2' where key = 'cost_first_message';
update public.app_config set value = '3' where key = 'cost_filter';
update public.app_config set value = '2' where key = 'cost_city_change';
update public.app_config set value = '5' where key in ('referral_reward', 'referral_reward_referrer', 'referral_reward_referee');
update public.app_config set value = 'true' where key = 'dev_purchases';

set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '2000-01-01', 'k');
select public.set_location(41.01, 28.98, 'İstanbul');
reset role;
update public.profiles set invite_code = 'TESTA1' where id = '11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1999-01-01', 'e', 'TESTA1');
select public.set_location(41.01, 28.98, 'İstanbul');

reset role;
select is((select count(*)::int from public.referrals where referee = '22222222-2222-4222-8222-222222222222'), 1, 'Davet kaydı açıldı');
insert into storage.objects (bucket_id, name) values
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001.jpg'),
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001_t.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001_t.jpg'),
  ('photos', '11111111-1111-4111-8111-111111111111/m_cccccccc-0000-4000-8000-000000000009.jpg');
set local role authenticated;

select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.create_photo('aaaaaaaa-0000-4000-8000-000000000001');
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select is((public.create_photo('bbbbbbbb-0000-4000-8000-000000000001') ->> 'balance')::int, 5, 'Davetli ilk karesinde 5 kredi alır');
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select is((public.my_state() ->> 'balance')::int, 5, 'Davet eden de 5 kredi alır');

-- Krediyi istemci kendine yazamaz
select throws_ok($$ select private.grant_credits('11111111-1111-4111-8111-111111111111', 100, 'x', 'y') $$,
                 '42501', NULL, 'İstemci kredi yazamaz');
select throws_ok($$ select public.grant_purchase_from_store('11111111-1111-4111-8111-111111111111', 'unposed.credits.80', 't1') $$,
                 '42501', NULL, 'Mağaza onayı yalnızca sunucudan');

-- Eşleşmeden mesaj: A → B, 2 kredi; yanıt gelene kadar ikinci mesaj yok; fotoğraf yok
select throws_ok($$ select public.send_message('cccccccc-0000-4000-8000-000000000009', '22222222-2222-4222-8222-222222222222', null, true) $$,
                 'no_media_first', 'İlk mesajda fotoğraf yok');
select is(public.send_message('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Selam') ->> 'charged',
          'first_message', 'Eşleşmeden ilk mesaj kredili');
select is((public.my_state() ->> 'balance')::int, 3, 'İlk mesaj 2 kredi düştü');
select throws_ok($$ select public.send_message('cccccccc-0000-4000-8000-000000000002', '22222222-2222-4222-8222-222222222222', 'Orada mısın') $$,
                 'awaiting_reply', 'Yanıt gelene kadar tek mesaj');
select is(public.send_message('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'Selam') ->> 'charged',
          'none', 'Aynı mesaj tekrar gelirse iki kez yazılmaz');

-- B yanıtlar: sohbet açılır, B'nin ücretsiz kotasından düşer
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select is((select unread from public.my_conversations()), 1, 'B için bir okunmamış');
select is(public.send_message('cccccccc-0000-4000-8000-000000000003', '11111111-1111-4111-8111-111111111111', 'Selam!') ->> 'charged',
          'free', 'Yanıt ücretsiz kotadan');

-- A: 2 ücretsiz, sonra mesaj başı 1 kredi
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.send_message('cccccccc-0000-4000-8000-000000000004', '22222222-2222-4222-8222-222222222222', 'bir');
select public.send_message('cccccccc-0000-4000-8000-000000000005', '22222222-2222-4222-8222-222222222222', 'iki');
select is(public.send_message('cccccccc-0000-4000-8000-000000000006', '22222222-2222-4222-8222-222222222222', 'üç') ->> 'charged',
          'message', 'Kota bitince mesaj başı kredi');

-- Deneme satın alması (yalnızca yerelde açık): 2 + 10 = 12
select is((public.dev_purchase('unposed.credits.10') -> 'state' ->> 'balance')::int, 12, 'Paket bakiyeye yazılır');
-- Filtre: 3 kredi, açıkken değiştirmek ücretsiz
select is((public.set_feed_filter('e') ->> 'balance')::int, 9, 'Filtre 3 kredi');
select is((public.set_feed_filter('k') ->> 'balance')::int, 9, 'Açık filtreyi değiştirmek ücretsiz');

-- Şehir: ilk değişiklik ücretsiz, ikincisi kredi ister (bakiye 0)
select is((public.set_feed_city(35::smallint) ->> 'balance')::int, 9, 'İlk şehir değişikliği ücretsiz');
select is((public.set_feed_city(6::smallint) ->> 'balance')::int, 7, 'İkinci şehir değişikliği 2 kredi');
select is((public.set_feed_city(34::smallint) -> 'profile' -> 'feed_city' ->> 'name'), 'İstanbul', 'Kendi şehrine dönmek ücretsiz');

select * from finish();
rollback;
