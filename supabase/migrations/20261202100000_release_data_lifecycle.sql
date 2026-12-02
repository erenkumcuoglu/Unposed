-- Yayın hazırlığı: verinin ömrü (yayın oturumunun listesi, 2026-12-02).
--  1) Süresi dolan kare ve sohbet fotoğrafının DOSYASI da silinir; raporlanan içerik bekletilir.
--  2) Hesap silmede kişinin tüm dosyaları silinir; moderasyon için gereken asgari kayıt kişiden ayrıştırılıp saklanır.
--  3) Mağaza (RevenueCat) olayları kaydedilir; iade/geri alma şimdilik yalnızca kayıt (karar Eren'de).
-- Depodaki dosya SQL'den silinemez (storage.protect_objects_delete): dosyalar bir kuyruğa yazılır,
-- purge-media edge function'ı Storage API ile siler. Süreler app_config'te; null = süresiz (avukattan gelecek).

insert into public.app_config (key, value, note) values
  ('legal_hold_days', 'null', 'Raporlanan içeriğin dosyası en fazla kaç gün bekletilir. null: moderasyon kararına kadar. Değer avukattan gelecek'),
  ('moderation_retention_days', 'null', 'Silinen hesabın kişiden ayrıştırılmış moderasyon kaydı ve ban özeti kaç gün saklanır. null: süresiz. Değer avukattan gelecek')
on conflict (key) do nothing;

-- ── Dosya silme kuyruğu ──────────────────────────────────────────────────
alter table public.photos add column media_queued_at timestamptz;
alter table public.messages add column media_queued_at timestamptz;

create table private.media_purge_queue (
  id          bigint generated always as identity primary key,
  path        text not null unique,          -- photos kovasındaki yol
  reason      text not null,                 -- photo_expired | chat_expired | account_deleted
  held        boolean not null default false, -- raporlanmış içerik
  purge_after timestamptz,                   -- null: moderasyon kararı bekleniyor
  created_at  timestamptz not null default now()
);
create index media_purge_queue_due on private.media_purge_queue (purge_after) where purge_after is not null;

create or replace function private.enqueue_media(p_path text, p_reason text, p_held boolean)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_days int := private.config_int('legal_hold_days');
begin
  if p_path is null then
    return;
  end if;
  insert into private.media_purge_queue (path, reason, held, purge_after)
  values (p_path, p_reason, p_held,
          case when not p_held then now()
               when v_days is null then null
               else now() + make_interval(days => v_days) end)
  on conflict (path) do nothing;
end
$$;

-- Zamanlanmış iş (pg_cron, 5 dakikada bir): kareyi süresi dolunca kapatır ve dosyaları kuyruğa yazar.
create or replace function private.expire_photos()
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v int;
  r record;
begin
  update public.photos set status = 'expired' where status = 'active' and expires_at <= now();
  get diagnostics v = row_count;

  -- Yayından kalkmış kareler (süresi dolan ya da kullanıcının sildiği); raporlanan kare bekletilir.
  for r in select id, path, thumb_path, legal_hold from public.photos
           where status <> 'active' and expires_at <= now() and media_queued_at is null loop
    perform private.enqueue_media(r.path, 'photo_expired', r.legal_hold);
    perform private.enqueue_media(r.thumb_path, 'photo_expired', r.legal_hold);
    update public.photos set media_queued_at = now() where id = r.id;
  end loop;

  -- Kapanan sohbetlerin fotoğrafları; raporlanan mesajın fotoğrafı bekletilir.
  for r in select m.id, m.media_path,
                  exists (select 1 from public.reports rp where rp.message_id = m.id) as held
           from public.messages m join public.conversations c on c.id = m.conversation_id
           where m.media_path is not null and m.media_queued_at is null and c.expires_at <= now() loop
    perform private.enqueue_media(r.media_path, 'chat_expired', r.held);
    update public.messages set media_queued_at = now() where id = r.id;
  end loop;

  -- Saklama süresi dolan moderasyon kayıtları
  delete from private.moderation_archive where purge_after is not null and purge_after <= now();
  delete from private.banned_identities where purge_after is not null and purge_after <= now();
  return v;
end
$$;

-- purge-media için (yalnızca servis anahtarı): sırası gelen dosyalar ve silinenlerin kuyruktan düşmesi.
create or replace function public.media_purge_batch(p_limit integer default 500)
returns table (id bigint, path text) language sql stable security definer set search_path = '' as $$
  select q.id, q.path from private.media_purge_queue q
  where q.purge_after is not null and q.purge_after <= now()
  order by q.id limit least(greatest(p_limit, 1), 1000)
$$;

create or replace function public.media_purge_done(p_ids bigint[])
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare v int;
begin
  delete from private.media_purge_queue where id = any (p_ids);
  get diagnostics v = row_count;
  return v;
end
$$;

-- pg_cron → purge-media. Adres ve servis anahtarı Vault'ta durur (Eren kurar; docs/release ve ios/README):
--   unposed_functions_url = https://<proje>.supabase.co/functions/v1 , unposed_service_role_key = <service_role>
-- İkisi yoksa iş sessizce hiçbir şey yapmaz (yerel geliştirme).
create or replace function private.invoke_media_purge()
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_url text;
  v_key text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'unposed_functions_url';
  select decrypted_secret into v_key from vault.decrypted_secrets where name = 'unposed_service_role_key';
  if v_url is null or v_key is null then
    return;
  end if;
  perform net.http_post(
    url := rtrim(v_url, '/') || '/purge-media',
    headers := jsonb_build_object('Authorization', 'Bearer ' || v_key, 'Content-Type', 'application/json'),
    body := '{}'::jsonb);
end
$$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('unposed-purge-media', '*/10 * * * *', 'select private.invoke_media_purge()');
  end if;
end
$$;

-- ── Moderasyon kaydı (kişiden ayrıştırılmış) ve ban özeti ───────────────
create table private.moderation_archive (
  id           bigint generated always as identity primary key,
  role         text not null,             -- 'target' (silinen hesap raporlanmıştı) | 'reporter'
  reason       public.report_reason not null,
  reported_at  timestamptz not null,
  subject_ref  text not null,             -- silinen hesabın sha256 özeti (geri çevrilemez)
  other_ref    text,                      -- karşı tarafın özeti
  had_photo    boolean not null,
  had_message  boolean not null,
  archived_at  timestamptz not null default now(),
  purge_after  timestamptz
);

-- Banlanan hesabın giriş kimliklerinin özeti: aynı Apple/Google hesabıyla yeniden kayıt engellenir.
create table private.banned_identities (
  identity_hash text primary key,         -- sha256(provider || ':' || provider_id)
  banned_at     timestamptz not null default now(),
  purge_after   timestamptz
);

create or replace function private.ref(p uuid)
returns text language sql immutable set search_path = '' as $$
  select encode(extensions.digest(p::text, 'sha256'), 'hex')
$$;

-- Raporlayan hesabını silince rapor (karşı taraf için) kalır; raporlayan boşalır.
alter table public.reports alter column reporter drop not null;
alter table public.reports drop constraint reports_reporter_fkey;
alter table public.reports add constraint reports_reporter_fkey
  foreign key (reporter) references public.profiles (id) on delete set null;

-- Banlı kimlikle yeniden profil açılamaz.
create or replace function private.block_banned_identity() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from auth.identities i
             join private.banned_identities b
               on b.identity_hash = encode(extensions.digest(i.provider || ':' || i.provider_id, 'sha256'), 'hex')
             where i.user_id = new.id) then
    raise exception 'account_banned';
  end if;
  return new;
end
$$;
create trigger profiles_block_banned before insert on public.profiles
  for each row execute function private.block_banned_identity();

-- ── Hesap silme ──────────────────────────────────────────────────────────
-- Hesap, profil, kareler, beğeniler, sohbetler, mesajlar, cüzdan ve defter zincirleme silinir.
-- Kişinin depodaki tüm dosyaları kuyruğa yazılır (raporlananlar bekletilir). Moderasyon için asgari kayıt
-- (rapor özeti, ban özeti) kişiden ayrıştırılıp moderation_retention_days boyunca saklanır.
-- Apple ile giriş belirtecinin iptali istemcide başlar (apple-revoke edge function).
create or replace function public.delete_account()
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  p public.profiles;
  v_ret int := private.config_int('moderation_retention_days');
  v_until timestamptz;
  o record;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;
  v_until := case when v_ret is null then null else now() + make_interval(days => v_ret) end;
  select * into p from public.profiles where id = uid;

  insert into private.moderation_archive (role, reason, reported_at, subject_ref, other_ref, had_photo, had_message, purge_after)
  select case when r.target_user = uid then 'target' else 'reporter' end, r.reason, r.created_at, private.ref(uid),
         case when r.target_user = uid then (case when r.reporter is null then null else private.ref(r.reporter) end)
              else private.ref(r.target_user) end,
         r.photo_id is not null, r.message_id is not null, v_until
  from public.reports r where uid in (r.target_user, r.reporter);

  if p.status = 'banned' then
    insert into private.banned_identities (identity_hash, purge_after)
    select encode(extensions.digest(i.provider || ':' || i.provider_id, 'sha256'), 'hex'), v_until
    from auth.identities i where i.user_id = uid
    on conflict (identity_hash) do nothing;
  end if;

  for o in select so.name,
                  exists (select 1 from public.photos ph where (ph.path = so.name or ph.thumb_path = so.name) and ph.legal_hold)
                  or exists (select 1 from public.messages m join public.reports rp on rp.message_id = m.id
                             where m.media_path = so.name) as held
           from storage.objects so
           where so.bucket_id = 'photos' and so.name like uid::text || '/%' loop
    perform private.enqueue_media(o.name, 'account_deleted', o.held);
  end loop;

  delete from auth.users where id = uid;
end
$$;

-- ── Mağaza olayları (RevenueCat web kancası) ─────────────────────────────
create table public.store_events (
  id             text primary key,          -- RevenueCat event.id: aynı olay iki kez işlenmez
  type           text not null,
  app_user_id    text,
  product_id     text,
  transaction_id text,
  environment    text,                      -- SANDBOX | PRODUCTION
  payload        jsonb not null,
  processed_at   timestamptz,
  error          text,
  received_at    timestamptz not null default now()
);
alter table public.store_events enable row level security;  -- politika yok: istemciye kapalı
revoke all on public.store_events from anon, authenticated;

-- ── Yetkiler ─────────────────────────────────────────────────────────────
revoke execute on function
  private.enqueue_media(text, text, boolean), private.invoke_media_purge(), private.ref(uuid),
  private.block_banned_identity()
from public, anon, authenticated;
revoke execute on function public.media_purge_batch(integer), public.media_purge_done(bigint[]) from public, anon, authenticated;
grant execute on function public.media_purge_batch(integer), public.media_purge_done(bigint[]) to service_role;
grant select, insert, update on public.store_events to service_role;
