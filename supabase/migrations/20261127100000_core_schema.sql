-- Unposed çekirdek şema (M0, iş kaydı #3)
-- Kaynak: docs/decisions.md (2026-11-27), stüdyo tahlili INT-20261127-01 §2.10.
-- Kural: istemci tablolara doğrudan yazmaz. Her yazma, sunucuda kuralları denetleyen bir RPC'den geçer.
-- Okuma: istemci yalnızca kendi satırlarını görür; başkalarının verisi (akış, beğenenler) RPC ile gelir.

create extension if not exists pgcrypto with schema extensions;
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

-- ── Türler ────────────────────────────────────────────────────────────────
create type public.gender as enum ('k', 'e', 'x');                 -- Kadın, Erkek, Belirtmiyorum
create type public.account_status as enum ('active', 'suspended', 'banned');
create type public.photo_status as enum ('active', 'hidden', 'expired', 'removed');
create type public.server_check as enum ('none', 'pending', 'pass', 'fail');
create type public.conversation_origin as enum ('match', 'paid');  -- karşılıklı beğeni | eşleşmeden mesaj
create type public.report_reason as enum ('nsfw', 'minor', 'irrelevant', 'harassment', 'fake');
create type public.referral_status as enum ('pending', 'rewarded', 'void');

-- ── Başvuru verisi ────────────────────────────────────────────────────────
create table public.cities (
  id   smallint primary key,            -- plaka kodu
  name text not null unique,
  lat  double precision not null,       -- il merkezi (yaklaşık)
  lon  double precision not null
);

-- Uzaktan ayarlanabilir sayılar: kredi bedelleri, kotalar, süreler. Hepsi ÖRNEK; Eren onaylayana kadar değişebilir.
create table public.app_config (
  key        text primary key,
  value      jsonb not null,
  note       text,
  updated_at timestamptz not null default now()
);

-- ── Kullanıcı ─────────────────────────────────────────────────────────────
create table public.profiles (
  id                   uuid primary key references auth.users (id) on delete cascade,
  display_name         text not null check (char_length(display_name) between 1 and 34),
  birth_year           smallint not null check (birth_year between 1900 and 2100),
  gender               public.gender not null,
  home_city_id         smallint references public.cities (id),   -- konumdan; profilde her zaman bu yazar
  feed_city_id         smallint references public.cities (id),   -- akışta bakılan şehir
  feed_city_changed_at timestamptz,
  invite_code          text not null unique check (invite_code ~ '^[A-Z0-9]{4,8}$'),
  status               public.account_status not null default 'active',
  created_at           timestamptz not null default now()
);

-- ── Kare ──────────────────────────────────────────────────────────────────
create table public.photos (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null references public.profiles (id) on delete cascade,
  city_id       smallint not null references public.cities (id),
  path          text not null,          -- depo içi yol; herkese açık adres yok, süreli imzalı adresle okunur
  thumb_path    text not null,
  created_at    timestamptz not null default now(),
  expires_at    timestamptz not null,
  status        public.photo_status not null default 'active',
  like_count    integer not null default 0 check (like_count >= 0),
  boosted_until timestamptz,
  client_check  jsonb,                  -- cihaz üstü kontrol sonucu; yalnızca ipucu (istemci yalan söyleyebilir)
  server_check  public.server_check not null default 'none',
  legal_hold    boolean not null default false  -- raporlanan içerik silinmez, bekletilir
);
-- Aynı anda tek aktif kare.
create unique index photos_one_active_per_user on public.photos (user_id) where status = 'active';
create index photos_feed on public.photos (city_id, expires_at) where status = 'active';

-- Erişim ekranı sayıları: gören (akışta gördü) ve açan (tam ekranda açtı).
create table public.photo_views (
  photo_id   uuid not null references public.photos (id) on delete cascade,
  viewer_id  uuid not null references public.profiles (id) on delete cascade,
  opened     boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (photo_id, viewer_id)
);

-- ── Beğeni ve eşleşme / sohbet ───────────────────────────────────────────
create table public.likes (
  from_user  uuid not null references public.profiles (id) on delete cascade,
  to_user    uuid not null references public.profiles (id) on delete cascade,
  photo_id   uuid not null references public.photos (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (from_user, photo_id),
  check (from_user <> to_user)
);
create index likes_to_user on public.likes (to_user, from_user);

-- Eşleşme = origin 'match' olan sohbet. Eşleşmeden mesaj = origin 'paid'.
create table public.conversations (
  id                 uuid primary key default gen_random_uuid(),
  user_a             uuid not null references public.profiles (id) on delete cascade,
  user_b             uuid not null references public.profiles (id) on delete cascade,
  origin             public.conversation_origin not null,
  created_at         timestamptz not null default now(),
  expires_at         timestamptz not null,   -- her mesajda now() + 24 saat
  last_message_at    timestamptz,
  paid_pending_reply boolean not null default false,
  check (user_a < user_b),
  unique (user_a, user_b)
);

create table public.messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id       uuid not null references public.profiles (id) on delete cascade,
  body            text check (char_length(body) <= 400),
  media_path      text,                  -- yalnızca uygulama içi kamerayla anlık fotoğraf
  created_at      timestamptz not null default now(),
  check (body is not null or media_path is not null)
);
create index messages_conversation on public.messages (conversation_id, created_at);

-- ── Güvenlik ──────────────────────────────────────────────────────────────
create table public.blocks (
  blocker    uuid not null references public.profiles (id) on delete cascade,
  blocked    uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked),
  check (blocker <> blocked)
);
create index blocks_blocked on public.blocks (blocked, blocker);

create table public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter    uuid not null references public.profiles (id) on delete cascade,
  target_user uuid not null references public.profiles (id) on delete cascade,
  photo_id    uuid references public.photos (id) on delete set null,
  message_id  uuid references public.messages (id) on delete set null,
  reason      public.report_reason not null,
  created_at  timestamptz not null default now()
);
create index reports_target on public.reports (target_user, created_at);

-- ── Kredi ─────────────────────────────────────────────────────────────────
create table public.wallets (
  user_id    uuid primary key references public.profiles (id) on delete cascade,
  balance    integer not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);

-- Defter: her kredi hareketi bir satır. (reason, ref_id) tekil: aynı satın alma iki kez yazılmaz.
create table public.credit_ledger (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  delta      integer not null check (delta <> 0),
  reason     text not null,   -- purchase, refund, referral, message, first_message, boost, life, filter, city
  ref_id     text not null,
  created_at timestamptz not null default now(),
  unique (reason, ref_id)
);
create index credit_ledger_user on public.credit_ledger (user_id, created_at);

-- Günlük kotalar; gün sınırı Europe/Istanbul.
create table public.daily_usage (
  user_id               uuid not null references public.profiles (id) on delete cascade,
  day                   date not null,
  free_messages_used    integer not null default 0,
  free_city_change_used boolean not null default false,
  primary key (user_id, day)
);

-- Süreli haklar: akış filtresi (24 saat) vb.
create table public.entitlements (
  user_id uuid not null references public.profiles (id) on delete cascade,
  kind    text not null,
  until   timestamptz not null,
  value   jsonb,
  primary key (user_id, kind)
);

-- ── Davet ─────────────────────────────────────────────────────────────────
create table public.referrals (
  referee     uuid primary key references public.profiles (id) on delete cascade,
  referrer    uuid not null references public.profiles (id) on delete cascade,
  code        text not null,
  status      public.referral_status not null default 'pending',
  created_at  timestamptz not null default now(),
  rewarded_at timestamptz,
  check (referee <> referrer)
);
create index referrals_referrer on public.referrals (referrer);

-- ── Satır düzeyi güvenlik ────────────────────────────────────────────────
-- Hiçbir tabloda insert/update/delete politikası yok: yazmalar yalnızca security definer RPC'lerle.
alter table public.cities        enable row level security;
alter table public.app_config    enable row level security;
alter table public.profiles      enable row level security;
alter table public.photos        enable row level security;
alter table public.photo_views   enable row level security;
alter table public.likes         enable row level security;
alter table public.conversations enable row level security;
alter table public.messages      enable row level security;
alter table public.blocks        enable row level security;
alter table public.reports       enable row level security;
alter table public.wallets       enable row level security;
alter table public.credit_ledger enable row level security;
alter table public.daily_usage   enable row level security;
alter table public.entitlements  enable row level security;
alter table public.referrals     enable row level security;

create policy "cities: herkes okur" on public.cities for select to anon, authenticated using (true);
create policy "app_config: herkes okur" on public.app_config for select to anon, authenticated using (true);
create policy "profiles: kendi satırı" on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy "photos: kendi kareleri" on public.photos for select to authenticated using (user_id = (select auth.uid()));
create policy "likes: verdiği beğeniler" on public.likes for select to authenticated using (from_user = (select auth.uid()));
create policy "conversations: üyeler" on public.conversations for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));
create policy "messages: sohbet üyeleri" on public.messages for select to authenticated
  using (exists (select 1 from public.conversations c
                 where c.id = conversation_id and (select auth.uid()) in (c.user_a, c.user_b)));
create policy "blocks: kendi engelleri" on public.blocks for select to authenticated using (blocker = (select auth.uid()));
create policy "wallets: kendi bakiyesi" on public.wallets for select to authenticated using (user_id = (select auth.uid()));
create policy "credit_ledger: kendi hareketleri" on public.credit_ledger for select to authenticated using (user_id = (select auth.uid()));
create policy "daily_usage: kendi kotası" on public.daily_usage for select to authenticated using (user_id = (select auth.uid()));
create policy "entitlements: kendi hakları" on public.entitlements for select to authenticated using (user_id = (select auth.uid()));
create policy "referrals: taraflar" on public.referrals for select to authenticated
  using ((select auth.uid()) in (referrer, referee));
-- photo_views ve reports: istemciye okuma yok.

-- Doğrudan yazmayı yetki düzeyinde de kapat (RLS'e ek savunma).
revoke insert, update, delete, truncate on all tables in schema public from anon, authenticated;
alter default privileges in schema public revoke insert, update, delete, truncate on tables from anon, authenticated;

-- Okuma yetkisi açıkça verilir (yeni Supabase projelerinde public tablolar otomatik açılmıyor); satırları RLS süzer.
grant usage on schema public to anon, authenticated;
grant select on all tables in schema public to authenticated;
grant select on public.cities, public.app_config to anon;
