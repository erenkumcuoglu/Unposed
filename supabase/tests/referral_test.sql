-- Davet programı: ilk karede 15/10, ilk 90 günde her satın almada davet edene 5 (48 saat sonra), iadede iptal.
begin;
create extension if not exists pgtap with schema extensions;
select plan(16);
insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '1990-01-01', 'k');
reset role;
update public.profiles set invite_code = 'DAVET1' where id = '11111111-1111-4111-8111-111111111111';
set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1990-01-01', 'e', 'DAVET1');
select public.set_location(41.01, 28.98, null);
reset role;
insert into storage.objects (bucket_id, name) values
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001.jpg'),
  ('photos', '22222222-2222-4222-8222-222222222222/bbbbbbbb-0000-4000-8000-000000000001_t.jpg');
select is((select balance from public.wallets where user_id = '11111111-1111-4111-8111-111111111111'), 0, 'Kayıtta ödül yok');
set local role authenticated;
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.create_photo('bbbbbbbb-0000-4000-8000-000000000001');
reset role;
select is((select balance from public.wallets where user_id = '11111111-1111-4111-8111-111111111111'), 15, 'İlk karede davet eden 15');
select is((select balance from public.wallets where user_id = '22222222-2222-4222-8222-222222222222'), 10, 'İlk karede davet edilen 10');

-- Satın almalar: 48 saat bekler
select private.grant_credits('22222222-2222-4222-8222-222222222222', 30, 'purchase', 'tx-1');
select private.grant_credits('22222222-2222-4222-8222-222222222222', 10, 'purchase', 'tx-2');
select is((select count(*)::int from private.referral_bonuses where status = 'pending'), 2, 'Her satın almaya bekleyen bonus');
select is(private.grant_due_referral_bonuses(), 0, '48 saat dolmadan yazılmaz');
-- tx-2 iade edilir
select public.revoke_purchase_from_store('22222222-2222-4222-8222-222222222222', 'tx-2');
select is((select status from private.referral_bonuses where transaction_id = 'tx-2'), 'cancelled', 'İadede bonus iptal');
update private.referral_bonuses set due_at = now() - interval '1 minute';
select is(private.grant_due_referral_bonuses(), 1, 'Süresi gelen bonus yazılır');
select is((select balance from public.wallets where user_id = '11111111-1111-4111-8111-111111111111'), 20, 'Davet eden 15 + 5');

-- 90 gün sonrası bonus yok
update public.referrals set created_at = now() - interval '91 days';
select private.grant_credits('22222222-2222-4222-8222-222222222222', 10, 'purchase', 'tx-3');
select is((select count(*)::int from private.referral_bonuses where transaction_id = 'tx-3'), 0, '90 gün sonra bonus yok');

-- Özet
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select is((public.my_referrals())->>'earned', '20', 'Kazanılan kredi özeti');
select is((public.my_referrals())->'people'->0->>'name', 'B', 'Davet ettiğin kişi görünür');

-- Engel: ad ve kişi başı kazanç gizlenir
reset role;
insert into public.blocks (blocker, blocked) values ('22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111');
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select is((public.my_referrals())->'people'->0->>'name', null, 'Engel varsa ad görünmez');
select ok(not ((public.my_referrals())->'people'->0 ? 'earned'), 'Kişi başı kazanç hiç gönderilmez');
select is((public.my_referrals())->>'earned', '20', 'Toplam kazanç kalır');
reset role;
delete from public.blocks;

-- Kötüye kullanım: davet iptali, bekleyen bonus iptal, kazanılan düşülür
update public.referrals set created_at = now();
select private.grant_credits('22222222-2222-4222-8222-222222222222', 10, 'purchase', 'tx-4');
select is((public.mod_void_referral('11111111-1111-4111-8111-111111111111', null, true, 'sahte hesap', null, 'Moderatör'))->>'credits_deducted',
          '20', 'Kazanılan davet kredisi düşülür');
select is((select status from private.referral_bonuses where transaction_id = 'tx-4'), 'cancelled', 'Bekleyen bonus iptal');
select * from finish();
rollback;
