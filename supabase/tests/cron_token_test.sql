-- Zamanlanmış işlerin iç belirteci: Vault'ta üretilir, yalnız servis tarafı doğrular.
begin;
create extension if not exists pgtap with schema extensions;
select plan(4);
select ok((select char_length(decrypted_secret) = 64 from vault.decrypted_secrets where name = 'unposed_cron_token'), 'Belirteç üretildi');
select ok(public.verify_cron_token((select decrypted_secret from vault.decrypted_secrets where name = 'unposed_cron_token')), 'Doğru belirteç geçer');
select ok(not public.verify_cron_token('yanlis'), 'Yanlış belirteç geçmez');
set local role anon;
select throws_ok($$ select public.verify_cron_token('x') $$, '42501', NULL, 'Doğrulama istemciye kapalı');
select * from finish();
rollback;
