-- Moderasyon ve delil: raporlanan mesaj sohbet yeniden açılınca da kalır, dosyası bekletilir; moderatör işlemleri
-- (kaldırma, ban, geri alma), strike sayımı, itiraz; mesaj saklama süresi; elle il seçimi ayarı.
begin;
create extension if not exists pgtap with schema extensions;
select plan(22);
-- Yerel veritabanındaki başka verilerden bağımsız (işlem sonunda geri alınır).
delete from private.report_evidence; delete from public.reports; delete from private.web_requests;
delete from private.moderation_actions; delete from private.moderation_identities; delete from private.appeals;
delete from private.store_refunds; delete from private.banned_identities; delete from private.moderation_archive;

insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local');
insert into auth.identities (provider_id, user_id, identity_data, provider) values
  ('google-sub-2', '22222222-2222-4222-8222-222222222222', '{}', 'google');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
update public.app_config set value = 'false' where key = 'paid_requires_photo';
insert into storage.objects (bucket_id, name) values
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001_t.jpg');

set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '2000-01-01', 'k');
select public.set_location(41.01, 28.98, null);
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1999-01-01', 'e');
select public.set_location(41.01, 28.98, null);
select public.create_photo('bbbbbbbb-0000-4000-8000-000000000001');
reset role;

select is((select c.name from public.profiles p join public.cities c on c.id = p.home_city_id
           where p.id = '11111111-1111-4111-8111-111111111111'), 'İstanbul', 'İl adı gönderilmeden en yakın il bulunur');

-- B ile A arasında sohbet; B'nin fotoğraflı mesajı
insert into public.conversations (id, user_a, user_b, origin, expires_at)
values ('cccccccc-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111',
        '22222222-2222-4222-8222-222222222222', 'match', now() + interval '1 hour');
insert into storage.objects (bucket_id, name) values
  ('photos', '22222222-2222-4222-8222-222222222222/m_dddddddd-0000-4000-8000-000000000001.jpg');
insert into public.messages (id, conversation_id, sender_id, body, media_path) values
  ('dddddddd-0000-4000-8000-000000000001', 'cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222',
   'kaba mesaj', '22222222-2222-4222-8222-222222222222/m_dddddddd-0000-4000-8000-000000000001.jpg'),
  ('dddddddd-0000-4000-8000-000000000002', 'cccccccc-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111',
   'merhaba', null);

-- A, B'yi mesajla raporlar
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.report_user('22222222-2222-4222-8222-222222222222', 'harassment', 'dddddddd-0000-4000-8000-000000000001');
select public.report_photo('bbbbbbbb-0000-4000-8000-000000000001', 'nsfw');
reset role;
select is((select data->>'body' from private.report_evidence where kind = 'message'), 'kaba mesaj', 'Raporlanan mesaj delile kopyalanır');
select is((select count(*)::int from private.report_evidence where kind = 'photo'), 1, 'Raporlanan kare delile kopyalanır');
select ok((select target_ref is not null from public.reports limit 1), 'Rapor hedefin özetini taşır');

-- Sohbet kapanır, sonra B eşleşmeden mesajla yeniden açar: eski mesajlar silinir, delil kalır
update public.conversations set expires_at = now() - interval '1 minute' where id = 'cccccccc-0000-4000-8000-000000000001';
select private.post_message('22222222-2222-4222-8222-222222222222', 'dddddddd-0000-4000-8000-000000000009',
                            '11111111-1111-4111-8111-111111111111', 'yeniden', false, false);
select is((select count(*)::int from public.messages where conversation_id = 'cccccccc-0000-4000-8000-000000000001'), 1,
          'Yeniden açılan sohbette eski mesajlar yok');
select is((select count(*)::int from private.report_evidence where kind = 'message'), 1, 'Delil sohbet yeniden açılınca da kalır');
select ok((select held and purge_after is null from private.media_purge_queue
           where path like '%m_dddddddd-0000-4000-8000-000000000001.jpg'), 'Raporlanan mesajın fotoğrafı bekletilir');
select is((select count(*)::int from public.media_purge_batch(1000) where path like '22222222%'), 0,
          'Bekletilen dosya süre ayarı yokken silinmez');

-- Moderatör: kare kaldırma (strike), sonra ban
select is((select (public.mod_act('remove_content', (select id from public.reports where photo_id is not null),
                                  null, 'not', '99999999-9999-4999-8999-999999999999', 'Moderatör'))->>'strikes'), '1',
          'İçerik kaldırma strike sayılır');
select is((select status::text from public.photos where id = 'bbbbbbbb-0000-4000-8000-000000000001'), 'removed', 'Kare yayından kalkar');
select is((select status::text from public.reports where photo_id is not null), 'actioned', 'Rapor kapanır');
select is(jsonb_array_length(public.mod_reports('open')), 1, 'Açık kuyrukta kalan rapor');
select is((select jsonb_array_length(x->'evidence') from jsonb_array_elements(public.mod_reports('open')) x), 1,
          'Kuyrukta delil görünür');
select public.mod_act('ban', (select id from public.reports where photo_id is null), null, null, null, 'Moderatör');
select is((select status::text from public.profiles where id = '22222222-2222-4222-8222-222222222222'), 'banned', 'Hesap banlanır');
select is((select count(*)::int from private.banned_identities), 1, 'Ban anında giriş kimliğinin özeti saklanır');

-- Banlı B itiraz bırakabilir
set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.submit_appeal('Yanlış anlaşıldı.');
select throws_ok($$ select public.mod_reports() $$, '42501', NULL, 'Moderasyon kuyruğu istemciye kapalı');
reset role;
select is(jsonb_array_length(public.mod_appeals()), 1, 'İtiraz moderatöre görünür');
select public.mod_act('reinstate', null, '22222222-2222-4222-8222-222222222222', 'itiraz kabul', null, 'Moderatör');
select is((select count(*)::int from private.banned_identities), 0, 'Geri alınınca ban özeti kalkar');

-- Saklama süresi: kapanan sohbetin mesajları
update public.app_config set value = '7' where key = 'message_retention_days';
update public.conversations set expires_at = now() - interval '8 days' where id = 'cccccccc-0000-4000-8000-000000000001';
select private.expire_photos();
select is((select count(*)::int from public.messages where conversation_id = 'cccccccc-0000-4000-8000-000000000001'), 0,
          'Saklama süresi dolan mesajlar silinir');

-- Elle il seçimi ayar kapalıyken çalışmaz
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select throws_ok($$ select public.set_home_city(6) $$, 'home_city_locked', 'Kayıtlı il elle değiştirilemez');
reset role;
insert into auth.users (id, aud, role, email) values ('55555555-5555-4555-8555-555555555555', 'authenticated', 'authenticated', 'e@test.local');
set local role authenticated;
select pg_temp.login('55555555-5555-4555-8555-555555555555');
select public.complete_onboarding('E', '2000-01-01', 'k');
select throws_ok($$ select public.set_home_city(9999) $$, 'invalid_city', 'Listede olmayan il reddedilir');
select is((public.set_home_city(6))->'profile'->'home_city'->>'id', '6', 'Konumsuz kullanıcı ilini kayıtta seçer');

select * from finish();
rollback;
