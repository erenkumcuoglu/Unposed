-- Eren'in yayın kararları: tam doğum tarihi ve yaş (d28), kalıcı moderasyon geçmişi ve dönen hesap, strike işareti,
-- iade, kredi sıfırlama, web formları.
begin;
create extension if not exists pgtap with schema extensions;
select plan(24);
-- Yerel veritabanındaki başka verilerden bağımsız (işlem sonunda geri alınır).
delete from private.report_evidence; delete from public.reports; delete from private.web_requests;
delete from private.moderation_actions; delete from private.moderation_identities; delete from private.appeals;
delete from private.store_refunds; delete from private.banned_identities; delete from private.moderation_archive;

insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local'),
  ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', 'c@test.local');
insert into auth.identities (provider_id, user_id, identity_data, provider) values
  ('google-sub-2', '22222222-2222-4222-8222-222222222222', '{}', 'google');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
create or replace function pg_temp.today() returns date language sql as $$ select (now() at time zone 'Europe/Istanbul')::date $$;

-- d28: tam yaş
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select throws_ok(format('select public.complete_onboarding(%L, %L::date, %L)', 'A', (pg_temp.today() - interval '18 years' + interval '1 day')::date, 'k'),
                 'underage', '18. doğum gününden bir gün önce kayıt olamaz');
select throws_ok($$ select public.complete_onboarding('A', '1900-05-05', 'k') $$, 'invalid_birth_date', 'Geçersiz doğum tarihi');
select is((public.complete_onboarding('A', (pg_temp.today() - interval '18 years')::date, 'k'))->'profile'->>'age', '18',
          '18. doğum gününde kayıt olur, yaş 18');
reset role;
select is((select birth_year from public.profiles where id = '11111111-1111-4111-8111-111111111111'),
          extract(year from pg_temp.today() - interval '18 years')::smallint, 'Doğum yılı tarihten türetilir');
select is(private.age_of((pg_temp.today() - interval '30 years' + interval '1 day')::date, null), 29, 'Doğum günü gelmemişse yaş bir eksik');

set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1995-03-10', 'e');
select public.set_location(41.01, 28.98, null);
reset role;

-- Strike ve kalıcı geçmiş
update public.app_config set value = '2' where key = 'strike_limit';
select public.mod_act('warn', null, '22222222-2222-4222-8222-222222222222', 'uyarı 1', null, 'Moderatör');
select is((public.mod_act('warn', null, '22222222-2222-4222-8222-222222222222', 'uyarı 2', null, 'Moderatör'))->>'strike_limit_reached',
          'true', 'Sınıra ulaşan hesap işaretlenir');
select is((select status::text from public.profiles where id = '22222222-2222-4222-8222-222222222222'), 'active', 'Kapatma otomatik değil');
select is((select x->>'reason' from jsonb_array_elements(public.mod_flagged()) x), 'strike_limit', 'Moderatör kuyruğunda görünür');
select is((select count(*)::int from private.moderation_identities), 1, 'İşlem yapılan hesabın kimlik özeti saklanır');

-- Kredi sıfırlama
select private.grant_credits('22222222-2222-4222-8222-222222222222', 7, 'purchase', 'tx-b1');
select is((public.mod_act('warn', null, '22222222-2222-4222-8222-222222222222', null, null, 'Moderatör', true))->>'credits_reset',
          '7', 'İsteğe bağlı kredi sıfırlama');
select is((select balance from public.wallets where user_id = '22222222-2222-4222-8222-222222222222'), 0, 'Bakiye sıfır');
select is((select reason from public.credit_ledger where delta = -7), 'moderation', 'Deftere moderasyon nedeniyle yazılır');

-- B hesabını siler; aynı Google hesabıyla C olarak döner
set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.delete_account();
reset role;
insert into auth.identities (provider_id, user_id, identity_data, provider) values
  ('google-sub-2', '33333333-3333-4333-8333-333333333333', '{}', 'google');
set local role authenticated;
select pg_temp.login('33333333-3333-4333-8333-333333333333');
select public.complete_onboarding('C', '1995-03-10', 'e');
reset role;
select is((public.mod_user_history('33333333-3333-4333-8333-333333333333'))->>'returning', 'true', 'Dönen hesap tanınır');
select is((public.mod_user_history('33333333-3333-4333-8333-333333333333'))->>'strikes', '3', 'Önceki hesabın strike''ları sayılır');
select is(jsonb_array_length((public.mod_user_history('33333333-3333-4333-8333-333333333333'))->'history'), 3, 'Geçmiş moderatöre görünür');

-- İade
select private.grant_credits('33333333-3333-4333-8333-333333333333', 10, 'purchase', 'tx-c1');
select private.grant_credits('33333333-3333-4333-8333-333333333333', 10, 'purchase', 'tx-c2');
select private.spend('33333333-3333-4333-8333-333333333333', 15, 'message', 'm1');
select is((public.revoke_purchase_from_store('33333333-3333-4333-8333-333333333333', 'tx-c1'))->>'credits_taken', '5',
          'İadede bakiye eksiye inmez');
select is((public.revoke_purchase_from_store('33333333-3333-4333-8333-333333333333', 'tx-c1'))->>'status', 'duplicate',
          'Aynı iade iki kez işlenmez');
select private.grant_credits('33333333-3333-4333-8333-333333333333', 4, 'referral', 'r1');
select is((public.revoke_purchase_from_store('33333333-3333-4333-8333-333333333333', 'tx-c2'))->>'suspended', 'true',
          'İkinci iadede hesap askıya alınır');
select is((select status::text from public.profiles where id = '33333333-3333-4333-8333-333333333333'), 'suspended', 'Hesap askıda');
select ok(exists (select 1 from jsonb_array_elements(public.mod_flagged()) x where x->>'reason' = 'system_suspended'),
          'Sistem askısı moderatör kuyruğunda');

-- Web formları
select ok((public.submit_web_form('kvkk', 'Ayşe', 'ayse@example.com', 'Verilerimi görmek istiyorum.'))->>'ref' like 'UNP-%', 'KVKK başvurusu alınır');
select throws_ok($$ select public.submit_web_form('delete_account', 'Ayşe', 'ayse@example.com', '') $$, 'invalid_provider',
                 'Silme talebinde giriş sağlayıcısı gerekir');
select public.submit_web_form('appeal', 'Ayşe', 'ayse@example.com', 'itiraz');
select public.submit_web_form('delete_account', 'Ayşe', 'AYSE@example.com', '', 'apple');
select throws_ok($$ select public.submit_web_form('appeal', 'Ayşe', 'ayse@example.com', 'tekrar') $$, 'rate_limited',
                 'Aynı e-postadan günde üçten fazla olmaz');
set local role authenticated;
select throws_ok($$ select public.mod_web_requests() $$, '42501', NULL, 'Talepler istemciye kapalı');

select * from finish();
rollback;
