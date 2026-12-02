-- Verinin ömrü: süresi dolan kare dosyası kuyruğa, raporlanan bekletilir; hesap silmede dosyalar kuyruğa,
-- moderasyon kaydı kişiden ayrıştırılır; banlı kimlikle yeniden kayıt olmaz.
begin;
create extension if not exists pgtap with schema extensions;
select plan(10);
-- Yerel veritabanındaki başka verilerden bağımsız (işlem sonunda geri alınır).
delete from private.report_evidence; delete from public.reports; delete from private.web_requests;
delete from private.moderation_actions; delete from private.moderation_identities; delete from private.appeals;
delete from private.store_refunds; delete from private.banned_identities; delete from private.moderation_archive;

insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local'),
  ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', 'c@test.local'),
  ('44444444-4444-4444-8444-444444444444', 'authenticated', 'authenticated', 'd@test.local');
insert into auth.identities (provider_id, user_id, identity_data, provider) values
  ('apple-sub-1', '33333333-3333-4333-8333-333333333333', '{}', 'apple');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
insert into storage.objects (bucket_id, name) values
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001.jpg'),
  ('photos', '11111111-1111-4111-8111-111111111111/aaaaaaaa-0000-4000-8000-000000000001_t.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001_t.jpg');

set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '2000-01-01', 'k');
select public.set_location(41.01, 28.98, 'İstanbul');
select public.create_photo('aaaaaaaa-0000-4000-8000-000000000001');
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1999-01-01', 'e');
select public.set_location(41.01, 28.98, 'İstanbul');
select public.create_photo('bbbbbbbb-0000-4000-8000-000000000001');
-- B, A'nın karesini raporlar (bekletme)
select public.report_photo('aaaaaaaa-0000-4000-8000-000000000001', 'harassment');

-- B'nin karesinin süresi dolar
reset role;
update public.photos set expires_at = now() - interval '1 minute' where id = 'bbbbbbbb-0000-4000-8000-000000000001';
select private.expire_photos();
select is((select count(*)::int from private.media_purge_queue where path like '22222222%' and purge_after <= now()),
          2, 'Süresi dolan karenin iki dosyası silinmek üzere kuyrukta');
select is((select count(*)::int from public.media_purge_batch(1000) where path like '22222222%'), 2, 'Sırası gelenler purge-media için listelenir');

-- A hesabını siler
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.delete_account();
reset role;
select is((select count(*)::int from auth.users where id = '11111111-1111-4111-8111-111111111111'), 0, 'Hesap silindi');
select is((select count(*)::int from private.media_purge_queue where path like '11111111%' and held and purge_after is null),
          2, 'Raporlanan karenin dosyaları moderasyon kararına kadar bekletilir');
select is((select count(*)::int from private.moderation_archive where role = 'target' and reason = 'harassment'),
          1, 'Rapor özeti kişiden ayrıştırılarak saklanır');
select ok((select subject_ref from private.moderation_archive limit 1) !~ '1111', 'Kayıtta kimlik yok, yalnızca özet');

-- B hesabını siler: raporlayan olarak kayıt
set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.delete_account();
reset role;
select is((select count(*)::int from private.media_purge_queue where path like '22222222%'), 2, 'B''nin dosyaları zaten kuyrukta, tekrar eklenmez');

-- C banlanır ve hesabını siler; aynı Apple kimliğiyle D kayıt olamaz
set local role authenticated;
select pg_temp.login('33333333-3333-4333-8333-333333333333');
select public.complete_onboarding('C', '1995-01-01', 'e');
reset role;
update public.profiles set status = 'banned' where id = '33333333-3333-4333-8333-333333333333';
set local role authenticated;
select public.delete_account();
reset role;
select is((select count(*)::int from private.banned_identities), 1, 'Ban özeti saklanır');
insert into auth.identities (provider_id, user_id, identity_data, provider) values
  ('apple-sub-1', '44444444-4444-4444-8444-444444444444', '{}', 'apple');
set local role authenticated;
select pg_temp.login('44444444-4444-4444-8444-444444444444');
select throws_ok($$ select public.complete_onboarding('D', '1995-01-01', 'e') $$, 'account_banned', 'Banlı Apple kimliğiyle yeniden kayıt olmaz');
select throws_ok($$ select public.media_purge_batch() $$, '42501', NULL, 'Silme listesi istemciye kapalı');

select * from finish();
rollback;
