-- CMS Moderasyon sekmesi: mod_history (önceki hesap dahil), mod_stats, web formları (mod_forms, mod_form_close).
begin;
create extension if not exists pgtap with schema extensions;
select plan(9);
-- Yerel veritabanındaki başka verilerden bağımsız (işlem sonunda geri alınır).
delete from private.report_evidence; delete from public.reports; delete from private.web_requests;
delete from private.moderation_actions; delete from private.moderation_identities; delete from private.appeals;
delete from private.store_refunds; delete from private.banned_identities; delete from private.moderation_archive;

insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local');
insert into auth.identities (provider_id, user_id, identity_data, provider) values
  ('apple-sub-1', '11111111-1111-4111-8111-111111111111', '{}', 'apple');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '1990-01-01', 'k');
reset role;

select public.mod_act('warn', null, '11111111-1111-4111-8111-111111111111', 'ilk', null, 'Moderatör');
select is(jsonb_array_length(public.mod_history(private.ref('11111111-1111-4111-8111-111111111111'))), 1, 'Geçmiş görünür');

-- İkinci iade: 'sistem' etiketiyle askı, istatistikte ayrı sayılır
select private.grant_credits('11111111-1111-4111-8111-111111111111', 10, 'purchase', 'tx1');
select private.grant_credits('11111111-1111-4111-8111-111111111111', 10, 'purchase', 'tx2');
select public.revoke_purchase_from_store('11111111-1111-4111-8111-111111111111', 'tx1');
select public.revoke_purchase_from_store('11111111-1111-4111-8111-111111111111', 'tx2');
select is((public.mod_stats(30))->>'refund_suspended', '1', 'İade nedeniyle askı sayılır');
select is((public.mod_stats(30))->>'suspended_now', '1', 'Askıdaki hesap sayısı');
select is((select x->>'reason' from jsonb_array_elements(public.mod_flagged()) x), 'system_suspended', 'İade askısı kuyrukta');

-- Web formu: sitenin alanları
select public.submit_web_form('delete_account', 'Ayşe', 'a@test.local', '', 'apple', 'en', 'gizli@privaterelay.appleid.com');
select is((select x->>'kind' from jsonb_array_elements(public.mod_forms()) x), 'deletion', 'Silme talebi panelde deletion');
select is((select x->'user'->>'name' from jsonb_array_elements(public.mod_forms()) x), 'A', 'E-posta hesapla eşleşirse hesap görünür');
select is((public.mod_stats(30))->>'forms_open', '1', 'Açık form sayısı');
select public.mod_form_close((select id from private.web_requests limit 1), 'silindi');
select is(jsonb_array_length(public.mod_forms('done')), 1, 'Kapatılan form yanıtlananlarda');
set local role authenticated;
select throws_ok($$ select public.mod_stats() $$, '42501', NULL, 'İstatistik istemciye kapalı');

select * from finish();
rollback;
