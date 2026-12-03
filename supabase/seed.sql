-- YEREL TOHUM VERİSİ (yalnızca `supabase db reset` ile yerelde çalışır; buluta gitmez).
-- Kişiler prototipteki örnek kişilerdir; kareler supabase/scripts/seed-media.sh ile üretilip yüklenir.
-- Kareler sıfırlama anından itibaren 24 saat yaşar: süre dolunca `supabase db reset` ve seed-media.sh yeniden çalıştırılır.
-- Beğeni sayıları örnektir (gerçek beğeni satırı yok).

insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change)
values
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'tohum1@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'tohum2@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'tohum3@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'tohum4@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000005', 'authenticated', 'authenticated', 'tohum5@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000006', 'authenticated', 'authenticated', 'tohum6@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000007', 'authenticated', 'authenticated', 'tohum7@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000008', 'authenticated', 'authenticated', 'tohum8@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000009', 'authenticated', 'authenticated', 'tohum9@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000010', 'authenticated', 'authenticated', 'tohum10@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000011', 'authenticated', 'authenticated', 'tohum11@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000012', 'authenticated', 'authenticated', 'tohum12@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', ''),
  ('00000000-0000-0000-0000-000000000000', '00000000-0000-4000-8000-000000000013', 'authenticated', 'authenticated', 'tohum13@unposed.local', '', now(), '{"provider":"seed"}', '{}', now(), now(), '', '', '', '');

insert into public.profiles (id, display_name, birth_year, gender, home_city_id, feed_city_id, invite_code) values
  ('00000000-0000-4000-8000-000000000001', 'Zeynep', extract(year from now())::int - 24, 'k', 34, 34, 'TOHUM01'),
  ('00000000-0000-4000-8000-000000000002', 'Mert', extract(year from now())::int - 27, 'e', 34, 34, 'TOHUM02'),
  ('00000000-0000-4000-8000-000000000003', 'Elif Naz', extract(year from now())::int - 22, 'k', 35, 35, 'TOHUM03'),
  ('00000000-0000-4000-8000-000000000004', 'Abdurrahman Gazi Yıldırımoğlu', extract(year from now())::int - 31, 'e', 34, 34, 'TOHUM04'),
  ('00000000-0000-4000-8000-000000000005', 'Deniz', extract(year from now())::int - 26, 'k', 6, 6, 'TOHUM05'),
  ('00000000-0000-4000-8000-000000000006', 'Can', extract(year from now())::int - 29, 'e', 34, 34, 'TOHUM06'),
  ('00000000-0000-4000-8000-000000000007', 'Selin', extract(year from now())::int - 23, 'k', 26, 26, 'TOHUM07'),
  ('00000000-0000-4000-8000-000000000008', 'Baran', extract(year from now())::int - 25, 'e', 34, 34, 'TOHUM08'),
  ('00000000-0000-4000-8000-000000000009', 'İpek', extract(year from now())::int - 28, 'k', 34, 34, 'TOHUM09'),
  ('00000000-0000-4000-8000-000000000010', 'Onur', extract(year from now())::int - 33, 'e', 16, 16, 'TOHUM10'),
  ('00000000-0000-4000-8000-000000000011', 'Ada', extract(year from now())::int - 21, 'k', 34, 34, 'TOHUM11'),
  ('00000000-0000-4000-8000-000000000012', 'Kerem', extract(year from now())::int - 24, 'e', 35, 35, 'TOHUM12'),
  ('00000000-0000-4000-8000-000000000013', 'Nehir', extract(year from now())::int - 26, 'k', 34, 34, 'TOHUM13');

insert into public.wallets (user_id) select id from public.profiles;

insert into public.photos (id, user_id, city_id, path, thumb_path, created_at, expires_at, like_count, boosted_until) values
  ('00000000-0000-4000-9000-000000000001', '00000000-0000-4000-8000-000000000001', 34, '00000000-0000-4000-8000-000000000001/00000000-0000-4000-9000-000000000001.jpg', '00000000-0000-4000-8000-000000000001/00000000-0000-4000-9000-000000000001_t.jpg', now() - interval '2.5 hours', now() + interval '21.5 hours', 412, now() + interval '1 hour'),
  ('00000000-0000-4000-9000-000000000002', '00000000-0000-4000-8000-000000000002', 34, '00000000-0000-4000-8000-000000000002/00000000-0000-4000-9000-000000000002.jpg', '00000000-0000-4000-8000-000000000002/00000000-0000-4000-9000-000000000002_t.jpg', now() - interval '7 hours', now() + interval '17 hours', 188, null),
  ('00000000-0000-4000-9000-000000000003', '00000000-0000-4000-8000-000000000003', 35, '00000000-0000-4000-8000-000000000003/00000000-0000-4000-9000-000000000003.jpg', '00000000-0000-4000-8000-000000000003/00000000-0000-4000-9000-000000000003_t.jpg', now() - interval '0.8000000000000007 hours', now() + interval '23.2 hours', 164, null),
  ('00000000-0000-4000-9000-000000000004', '00000000-0000-4000-8000-000000000004', 34, '00000000-0000-4000-8000-000000000004/00000000-0000-4000-9000-000000000004.jpg', '00000000-0000-4000-8000-000000000004/00000000-0000-4000-9000-000000000004_t.jpg', now() - interval '14.5 hours', now() + interval '9.5 hours', 97, null),
  ('00000000-0000-4000-9000-000000000005', '00000000-0000-4000-8000-000000000005', 6, '00000000-0000-4000-8000-000000000005/00000000-0000-4000-9000-000000000005.jpg', '00000000-0000-4000-8000-000000000005/00000000-0000-4000-9000-000000000005_t.jpg', now() - interval '10 hours', now() + interval '14 hours', 93, null),
  ('00000000-0000-4000-9000-000000000006', '00000000-0000-4000-8000-000000000006', 34, '00000000-0000-4000-8000-000000000006/00000000-0000-4000-9000-000000000006.jpg', '00000000-0000-4000-8000-000000000006/00000000-0000-4000-9000-000000000006_t.jpg', now() - interval '17.8 hours', now() + interval '6.2 hours', 71, null),
  ('00000000-0000-4000-9000-000000000007', '00000000-0000-4000-8000-000000000007', 26, '00000000-0000-4000-8000-000000000007/00000000-0000-4000-9000-000000000007.jpg', '00000000-0000-4000-8000-000000000007/00000000-0000-4000-9000-000000000007_t.jpg', now() - interval '5 hours', now() + interval '19 hours', 66, null),
  ('00000000-0000-4000-9000-000000000008', '00000000-0000-4000-8000-000000000008', 34, '00000000-0000-4000-8000-000000000008/00000000-0000-4000-9000-000000000008.jpg', '00000000-0000-4000-8000-000000000008/00000000-0000-4000-9000-000000000008_t.jpg', now() - interval '20.9 hours', now() + interval '3.1 hours', 58, null),
  ('00000000-0000-4000-9000-000000000009', '00000000-0000-4000-8000-000000000009', 34, '00000000-0000-4000-8000-000000000009/00000000-0000-4000-9000-000000000009.jpg', '00000000-0000-4000-8000-000000000009/00000000-0000-4000-9000-000000000009_t.jpg', now() - interval '12.3 hours', now() + interval '11.7 hours', 41, null),
  ('00000000-0000-4000-9000-000000000010', '00000000-0000-4000-8000-000000000010', 16, '00000000-0000-4000-8000-000000000010/00000000-0000-4000-9000-000000000010.jpg', '00000000-0000-4000-8000-000000000010/00000000-0000-4000-9000-000000000010_t.jpg', now() - interval '22.8 hours', now() + interval '1.2 hours', 36, null),
  ('00000000-0000-4000-9000-000000000011', '00000000-0000-4000-8000-000000000011', 34, '00000000-0000-4000-8000-000000000011/00000000-0000-4000-9000-000000000011.jpg', '00000000-0000-4000-8000-000000000011/00000000-0000-4000-9000-000000000011_t.jpg', now() - interval '1.1999999999999993 hours', now() + interval '22.8 hours', 22, null),
  ('00000000-0000-4000-9000-000000000012', '00000000-0000-4000-8000-000000000012', 35, '00000000-0000-4000-8000-000000000012/00000000-0000-4000-9000-000000000012.jpg', '00000000-0000-4000-8000-000000000012/00000000-0000-4000-9000-000000000012_t.jpg', now() - interval '8.6 hours', now() + interval '15.4 hours', 9, null),
  ('00000000-0000-4000-9000-000000000013', '00000000-0000-4000-8000-000000000013', 34, '00000000-0000-4000-8000-000000000013/00000000-0000-4000-9000-000000000013.jpg', '00000000-0000-4000-8000-000000000013/00000000-0000-4000-9000-000000000013_t.jpg', now() - interval '0.10000000000000142 hours', now() + interval '23.9 hours', 4, null);


-- Yalnızca yerel: prototipteki gibi bazı tohum kişiler (Zeynep, Elif Naz, Deniz) yeni paylaşılan her kareyi beğenir.
-- Böylece karşılıklı beğeni ve eşleşme simülatörde denenebilir. Bu tetikleyici göçlerde yoktur.
create schema if not exists dev;
create or replace function dev.seed_likers_like_new_photo()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.user_id::text like '00000000-0000-4000-8000-%' then
    return new;
  end if;
  insert into public.likes (from_user, to_user, photo_id)
  select l, new.user_id, new.id from unnest(array['00000000-0000-4000-8000-000000000001','00000000-0000-4000-8000-000000000003','00000000-0000-4000-8000-000000000005']::uuid[]) l
  on conflict do nothing;
  update public.photos set like_count = like_count + 3 where id = new.id;
  return new;
end
$$;
create trigger dev_seed_likers after insert on public.photos
  for each row execute function dev.seed_likers_like_new_photo();

-- Yerel: mağaza bağlanmadan önce simülatörde kredi paketi denemek için (canlıda kapalı kalır).
update public.app_config set value = 'true' where key = 'dev_purchases';

-- Zamanlanmış işler yerelde yerel ağ geçidini çağırsın (göç bulut adresini yazar).
select vault.update_secret(id, 'http://supabase_kong_unposed:8000/functions/v1')
from vault.secrets where name = 'unposed_functions_url';
