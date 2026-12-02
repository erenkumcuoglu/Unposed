-- Bildirimler: cihaz kaydı, mesajda 5 dakika sınırı, beğenilerin toplanması, eşleşmede iki taraf, tercih, engel, askı.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);
delete from private.push_outbox;
insert into auth.users (id, aud, role, email) values
  ('11111111-1111-4111-8111-111111111111', 'authenticated', 'authenticated', 'a@test.local'),
  ('22222222-2222-4222-8222-222222222222', 'authenticated', 'authenticated', 'b@test.local'),
  ('33333333-3333-4333-8333-333333333333', 'authenticated', 'authenticated', 'c@test.local');
create or replace function pg_temp.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, true);
$$;
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select public.complete_onboarding('A', '1990-01-01', 'k');
select public.register_push('aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'ios', 'sandbox');
select pg_temp.login('22222222-2222-4222-8222-222222222222');
select public.complete_onboarding('B', '1990-01-01', 'e');
select public.register_push('bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', 'android');
select pg_temp.login('33333333-3333-4333-8333-333333333333');
select public.complete_onboarding('C', '1990-01-01', 'e');
select throws_ok($$ select public.push_batch() $$, '42501', NULL, 'Gönderim listesi istemciye kapalı');
reset role;
select is((select count(*)::int from public.push_devices), 2, 'Cihazlar kaydedilir');

-- Eşleşme: iki tarafa
insert into public.conversations (id, user_a, user_b, origin, expires_at)
values ('cccccccc-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222',
        'match', now() + interval '1 day');
select is((select count(*)::int from private.push_outbox where kind = 'match'), 2, 'Eşleşme iki tarafa gider');

-- Mesaj: 5 dakikada bir
insert into public.messages (conversation_id, sender_id, body) values
  ('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'selam'),
  ('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'nasılsın');
select is((select count(*)::int from private.push_outbox where kind = 'message'), 1, 'Aynı sohbetten 5 dakikada bir bildirim');
select is((select ref from private.push_outbox where kind = 'message'), '22222222-2222-4222-8222-222222222222'::uuid,
          'Bildirim sohbeti açacak kimliği taşır');

-- Beğeni: toplanır
insert into public.photos (id, user_id, city_id, path, thumb_path, expires_at) values
  ('dddddddd-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 34, 'x/1.jpg', 'x/1_t.jpg', now() + interval '1 day');
insert into public.likes (from_user, to_user, photo_id) values
  ('33333333-3333-4333-8333-333333333333', '11111111-1111-4111-8111-111111111111', 'dddddddd-0000-4000-8000-000000000001');
select public.push_done(array(select id from private.push_outbox where kind = 'like'));
insert into public.likes (from_user, to_user, photo_id) values
  ('22222222-2222-4222-8222-222222222222', '11111111-1111-4111-8111-111111111111', 'dddddddd-0000-4000-8000-000000000001');
select ok((select send_after > now() + interval '50 minutes' from private.push_outbox where kind = 'like' and sent_at is null),
          'Saatte en fazla bir beğeni bildirimi');
select is(jsonb_array_length((select jsonb_agg(x) from jsonb_array_elements(public.push_batch()) x where x->>'kind' = 'like')), null,
          'Beklemedeki beğeni henüz gönderim listesinde değil');

-- Tercih ve engel
set local role authenticated;
select pg_temp.login('11111111-1111-4111-8111-111111111111');
select is((public.set_push_prefs(true, true, false))->>'matches', 'false', 'Tercih kaydedilir');
reset role;
insert into public.blocks (blocker, blocked) values ('11111111-1111-4111-8111-111111111111', '22222222-2222-4222-8222-222222222222');
delete from private.push_outbox;
insert into public.messages (conversation_id, sender_id, body) values
  ('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'engelli');
select is((select count(*)::int from private.push_outbox), 0, 'Engellenen kişiden bildirim gitmez');

-- Gönderim listesi ve ölü belirteç
delete from public.blocks;
insert into public.messages (conversation_id, sender_id, body) values
  ('cccccccc-0000-4000-8000-000000000001', '22222222-2222-4222-8222-222222222222', 'tekrar');
select is((select x->'devices'->0->>'platform' from jsonb_array_elements(public.push_batch()) x limit 1), 'ios', 'Cihazla birlikte listelenir');
select public.push_done(array(select id from private.push_outbox), array['aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa']);
select is((select count(*)::int from public.push_devices where user_id = '11111111-1111-4111-8111-111111111111'), 0, 'Geçersiz belirteç silinir');

-- Askıdaki hesaba gitmez
update public.profiles set status = 'suspended' where id = '22222222-2222-4222-8222-222222222222';
insert into public.messages (conversation_id, sender_id, body) values
  ('cccccccc-0000-4000-8000-000000000001', '11111111-1111-4111-8111-111111111111', 'merhaba');
select is((select count(*)::int from private.push_outbox where user_id = '22222222-2222-4222-8222-222222222222'), 0,
          'Askıdaki hesaba bildirim gitmez');

select * from finish();
rollback;
