-- Persona masası: Omega AppStudio CMS'ten yönetilen personalar (stüdyonun açtığı kullanıcılar).
--
-- Personalar uygulamada normal kullanıcıdan hiçbir farkla görünmez (Eren, 2026-11-28): her persona
-- bir auth.users + profiles + wallets satırıdır; akış, beğeni ve sohbet kodu onlara dokunmaz.
-- Persona olduklarını gösteren her şey istemcinin hiç okuyamadığı `persona` şemasında durur.
--
-- Kim çağırır: yalnızca `persona-desk` edge function'ı, servis anahtarıyla (service_role).
-- Edge function her istekte moderatörü CMS'e doğrulatır (CMS: public.panel_persona_access →
-- analytics.require_moderator('unposed')) ve moderatörün CMS hesap kimliğini p_mod olarak geçirir.
-- Moderatör kimliği CMS'teki auth.users.id'dir; bu veritabanında yabancı anahtarı yoktur.
--
-- Uygulamadaki kurallarla aynılık: mesaj private.post_message (kota ve kredi düşmeden), beğeni ve
-- engelleme public.like_photo / public.block_user ile, persona kimliğine bürünülerek çağrılır.
-- Persona istisnaları: kare bilgisayardan yüklenir (kamera kuralı yok), şehir değişikliği sınırsız ve
-- bedelsiz. Kare ölçüsü uygulamanın kamerasıyla aynıdır (1080×1440 ve 360×480 JPEG); edge function denetler.

create schema if not exists persona;
revoke all on schema persona from public, anon, authenticated;
grant usage on schema persona to service_role;

-- ── Tablolar ──────────────────────────────────────────────────────────────
-- CMS'te persona işlemi yapan moderatörler (etiket için). id = CMS auth.users.id.
create table persona.moderators (
  id           uuid primary key,
  label        text not null check (char_length(label) between 1 and 60),
  role         text,
  first_seen   timestamptz not null default now(),
  last_seen    timestamptz not null default now()
);

-- Persona kaydı ve kimlik kartı. Kapatılan persona silinmez (active = false).
create table persona.accounts (
  user_id     uuid primary key references public.profiles (id) on delete cascade,
  area        text check (char_length(area) <= 60),            -- semt notu; uygulamada görünmez
  blueprint   jsonb not null default '{}'::jsonb check (jsonb_typeof(blueprint) = 'object' and octet_length(blueprint::text) <= 32768),
  active      boolean not null default true,
  created_by  uuid not null references persona.moderators (id),
  created_at  timestamptz not null default now(),
  updated_by  uuid references persona.moderators (id),
  updated_at  timestamptz not null default now(),
  closed_by   uuid references persona.moderators (id),
  closed_at   timestamptz
);

-- Sohbeti üstlenen moderatör: personanın ilk yanıtını yazan. Sohbet yeniden başlarsa
-- (conversations.created_at > claimed_at) üstlenme düşer.
create table persona.conversation_owners (
  conversation_id uuid primary key references public.conversations (id) on delete cascade,
  persona_id      uuid not null references persona.accounts (user_id) on delete cascade,
  moderator_id    uuid not null references persona.moderators (id),
  claimed_at      timestamptz not null default now(),
  note            text check (char_length(note) <= 1000),        -- moderatörler arası ortak sohbet notu
  note_by         uuid references persona.moderators (id),
  note_at         timestamptz
);

-- Her persona mesajını kim yazdı. Mesaj silinirse kayıt da gider; rapor için ayrıca reply_log var.
create table persona.message_authors (
  message_id   uuid primary key references public.messages (id) on delete cascade,
  moderator_id uuid not null references persona.moderators (id),
  created_at   timestamptz not null default now()
);

-- Moderatör raporu için kalıcı kayıt (mesajlar silinse de kalır; içerik tutulmaz).
-- wait_seconds: karşı tarafın yanıtlanmamış ilk mesajından bu mesaja kadar geçen süre (yoksa null).
create table persona.reply_log (
  message_id      uuid primary key,
  persona_id      uuid not null references persona.accounts (user_id) on delete cascade,
  conversation_id uuid not null,
  moderator_id    uuid not null references persona.moderators (id),
  sent_at         timestamptz not null default now(),
  wait_seconds    integer,
  claimed         boolean not null default false   -- bu mesajla sohbeti üstlendi
);
create index reply_log_mod on persona.reply_log (moderator_id, sent_at);
create index reply_log_sent on persona.reply_log (sent_at);

alter table persona.moderators          enable row level security;
alter table persona.accounts            enable row level security;
alter table persona.conversation_owners enable row level security;
alter table persona.message_authors     enable row level security;
alter table persona.reply_log           enable row level security;
revoke all on all tables in schema persona from public, anon, authenticated;
grant select, insert, update, delete on all tables in schema persona to service_role;

-- Kimlik kartı görselleri (referans kareler) ve persona kare geçmişi: ayrı, gizli kova.
-- Hiçbir istemci politikası yok: yalnızca servis anahtarı okur ve yazar.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('persona-desk', 'persona-desk', false, 4194304, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

-- ── Yardımcılar ───────────────────────────────────────────────────────────
-- Persona var ve (istenirse) etkin mi?
create or replace function persona.require(p_persona uuid, p_need_active boolean default true)
returns persona.accounts language plpgsql stable security definer set search_path = '' as $$
declare
  v persona.accounts;
begin
  select * into v from persona.accounts where user_id = p_persona;
  if v.user_id is null then
    raise exception 'not_persona';
  end if;
  if p_need_active and not v.active then
    raise exception 'persona_closed';
  end if;
  return v;
end
$$;

create or replace function persona.require_mod(p_mod uuid)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_mod is null or not exists (select 1 from persona.moderators where id = p_mod) then
    raise exception 'unknown_moderator';
  end if;
end
$$;

-- Uygulamanın RPC'lerini persona kimliğiyle çağırmak için: auth.uid() bu işlem içinde personayı döner.
-- Yalnızca bu dosyadaki fonksiyonlar kullanır; service_role dışında kimse çağıramaz.
create or replace function persona.act_as(p_persona uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_prev jsonb := jsonb_build_object(
    'sub', current_setting('request.jwt.claim.sub', true),
    'claims', current_setting('request.jwt.claims', true));
begin
  perform set_config('request.jwt.claim.sub', p_persona::text, true);
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_persona, 'role', 'authenticated')::text, true);
  return v_prev;
end
$$;

create or replace function persona.act_end(p_prev jsonb)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_prev ->> 'sub', ''), true);
  perform set_config('request.jwt.claims', coalesce(p_prev ->> 'claims', ''), true);
end
$$;

-- Personanın o sohbetteki okuma anı.
create or replace function persona.read_at(c public.conversations, p_persona uuid)
returns timestamptz language sql immutable set search_path = '' as $$
  select case when c.user_a = p_persona then c.read_a else c.read_b end
$$;

-- ── Moderatör kaydı ───────────────────────────────────────────────────────
-- Edge function her istekte çağırır: etiket ve rol güncel kalır.
create or replace function public.persona_touch(p_mod uuid, p_label text, p_role text)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  insert into persona.moderators (id, label, role) values (p_mod, left(coalesce(nullif(btrim(p_label), ''), 'moderatör'), 60), p_role)
  on conflict (id) do update set label = excluded.label, role = excluded.role, last_seen = now();
end
$$;

-- ── Liste ─────────────────────────────────────────────────────────────────
create or replace function public.persona_list()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_year int := extract(year from private.istanbul_today())::int;
begin
  return coalesce((
    select jsonb_agg(x order by (x ->> 'active')::boolean desc, x ->> 'name') from (
      select jsonb_build_object(
        'id', a.user_id,
        'name', p.display_name,
        'birth_year', p.birth_year,
        'age', v_year - p.birth_year,
        'gender', p.gender,
        'city_id', p.home_city_id,
        'city', (select c.name from public.cities c where c.id = p.home_city_id),
        'area', a.area,
        'active', a.active,
        'created_at', a.created_at,
        'created_by', (select m.label from persona.moderators m where m.id = a.created_by),
        'updated_at', a.updated_at,
        'updated_by', (select m.label from persona.moderators m where m.id = a.updated_by),
        'closed_at', a.closed_at,
        'closed_by', (select m.label from persona.moderators m where m.id = a.closed_by),
        'blueprint', a.blueprint,
        'photo', (select jsonb_build_object(
                    'id', ph.id, 'path', ph.path, 'thumb_path', ph.thumb_path,
                    'created_at', ph.created_at, 'expires_at', ph.expires_at,
                    'likes', ph.like_count, 'boosted', coalesce(ph.boosted_until > now(), false),
                    'seen', (select count(*) from public.photo_views v where v.photo_id = ph.id),
                    'opened', (select count(*) from public.photo_views v where v.photo_id = ph.id and v.opened))
                  from private.active_photo_of(a.user_id) ph),
        'unread', (select count(*) from public.conversations c
                   join public.messages m on m.conversation_id = c.id
                   where a.user_id in (c.user_a, c.user_b) and c.expires_at > now()
                     and m.sender_id <> a.user_id
                     and m.created_at > coalesce(persona.read_at(c, a.user_id), '-infinity')),
        'matches', (select count(*) from public.conversations c
                    where a.user_id in (c.user_a, c.user_b) and c.origin = 'match' and c.expires_at > now()),
        'likers', (select count(distinct l.from_user) from public.likes l
                   where l.to_user = a.user_id
                     and not exists (select 1 from public.conversations c
                                     where c.user_a = least(a.user_id, l.from_user) and c.user_b = greatest(a.user_id, l.from_user)
                                       and c.origin = 'match'))
      ) as x
      from persona.accounts a
      join public.profiles p on p.id = a.user_id
    ) s), '[]'::jsonb);
end
$$;

-- ── Oluşturma ve düzenleme ────────────────────────────────────────────────
-- auth.users satırını edge function açar (Admin API, şifresiz: kimse bu hesapla giriş yapamaz).
create or replace function public.persona_create(
  p_user uuid, p_mod uuid, p_name text, p_birth_year integer, p_gender public.gender,
  p_city smallint, p_area text default null, p_blueprint jsonb default '{}'::jsonb)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_year int := extract(year from private.istanbul_today())::int;
begin
  perform persona.require_mod(p_mod);
  if not exists (select 1 from auth.users where id = p_user) then
    raise exception 'no_auth_user';
  end if;
  if exists (select 1 from public.profiles where id = p_user) then
    raise exception 'already_exists';
  end if;
  if char_length(v_name) not between 1 and 34 then
    raise exception 'invalid_name';
  end if;
  if p_birth_year is null or p_birth_year <= 1920 or v_year - p_birth_year < 18 then
    raise exception 'underage';
  end if;
  if p_gender is null then
    raise exception 'invalid_gender';
  end if;
  if not exists (select 1 from public.cities where id = p_city) then
    raise exception 'invalid_city';
  end if;

  insert into public.profiles (id, display_name, birth_year, gender, home_city_id, feed_city_id, invite_code)
  values (p_user, v_name, p_birth_year, p_gender, p_city, p_city, private.new_invite_code());
  insert into public.wallets (user_id) values (p_user);
  insert into persona.accounts (user_id, area, blueprint, created_by, updated_by)
  values (p_user, nullif(btrim(coalesce(p_area, '')), ''), coalesce(p_blueprint, '{}'::jsonb), p_mod, p_mod);
  return jsonb_build_object('id', p_user);
end
$$;

create or replace function public.persona_update_profile(
  p_persona uuid, p_mod uuid, p_name text, p_birth_year integer, p_gender public.gender)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_year int := extract(year from private.istanbul_today())::int;
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  if char_length(v_name) not between 1 and 34 then
    raise exception 'invalid_name';
  end if;
  if p_birth_year is null or p_birth_year <= 1920 or v_year - p_birth_year < 18 then
    raise exception 'underage';
  end if;
  update public.profiles set display_name = v_name, birth_year = p_birth_year, gender = p_gender where id = p_persona;
  update persona.accounts set updated_by = p_mod, updated_at = now() where user_id = p_persona;
end
$$;

-- Şehir: uygulamadaki set_location ile aynı etki (akış şehri izler, etkin kare yeni şehre taşınır).
create or replace function public.persona_set_city(p_persona uuid, p_mod uuid, p_city smallint, p_area text default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles;
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  if not exists (select 1 from public.cities where id = p_city) then
    raise exception 'invalid_city';
  end if;
  select * into me from public.profiles where id = p_persona;
  update public.profiles set
    home_city_id = p_city,
    feed_city_id = case when feed_city_id is null or feed_city_id = me.home_city_id then p_city else feed_city_id end
  where id = p_persona;
  update public.photos set city_id = p_city where user_id = p_persona and status = 'active' and city_id <> p_city;
  update persona.accounts set area = nullif(btrim(coalesce(p_area, '')), ''), updated_by = p_mod, updated_at = now()
  where user_id = p_persona;
end
$$;

create or replace function public.persona_set_blueprint(p_persona uuid, p_mod uuid, p_blueprint jsonb)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  if p_blueprint is null or jsonb_typeof(p_blueprint) <> 'object' then
    raise exception 'invalid_blueprint';
  end if;
  update persona.accounts set blueprint = p_blueprint, updated_by = p_mod, updated_at = now() where user_id = p_persona;
end
$$;

-- Kapatma: persona akıştan ve sohbet listelerinden çekilir (profil askıya alınır, etkin kare gizlenir).
-- Geçmiş silinmez. Yeniden açınca profil etkinleşir; gizlenen kare geri gelmez, yeni kare yüklenir.
create or replace function public.persona_set_active(p_persona uuid, p_mod uuid, p_active boolean)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  if p_active then
    update public.profiles set status = 'active' where id = p_persona;
    update persona.accounts set active = true, closed_at = null, closed_by = null, updated_by = p_mod, updated_at = now()
    where user_id = p_persona;
  else
    update public.profiles set status = 'suspended' where id = p_persona;
    update public.photos set status = 'hidden' where user_id = p_persona and status = 'active';
    update persona.accounts set active = false, closed_at = now(), closed_by = p_mod, updated_by = p_mod, updated_at = now()
    where user_id = p_persona;
  end if;
end
$$;

-- ── Kare ──────────────────────────────────────────────────────────────────
-- Edge function iki dosyayı ölçüsünü denetleyip `photos` kovasına yükler ({persona}/{photo}.jpg, _t.jpg).
-- Kamera kuralı personalarda yok; geri kalan her şey create_photo ile aynı.
create or replace function public.persona_create_photo(p_persona uuid, p_mod uuid, p_photo_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles;
  v_path text := p_persona::text || '/' || p_photo_id::text || '.jpg';
  v_thumb text := p_persona::text || '/' || p_photo_id::text || '_t.jpg';
  v_hours int := coalesce(private.config_int('photo_lifetime_hours'), 24);
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, true);
  select * into me from public.profiles where id = p_persona;
  if me.home_city_id is null then
    raise exception 'no_city';
  end if;
  if not exists (select 1 from storage.objects where bucket_id = 'photos' and name = v_path)
     or not exists (select 1 from storage.objects where bucket_id = 'photos' and name = v_thumb) then
    raise exception 'upload_missing';
  end if;
  if exists (select 1 from public.photos where id = p_photo_id) then
    raise exception 'duplicate_photo';
  end if;
  update public.photos set status = 'expired', expires_at = least(expires_at, now())
  where user_id = p_persona and status = 'active';
  insert into public.photos (id, user_id, city_id, path, thumb_path, expires_at)
  values (p_photo_id, p_persona, me.home_city_id, v_path, v_thumb, now() + make_interval(hours => v_hours));
  update persona.accounts set updated_by = p_mod, updated_at = now() where user_id = p_persona;
  return jsonb_build_object('id', p_photo_id, 'path', v_path, 'thumb_path', v_thumb);
end
$$;

-- ── Gelen kutusu ──────────────────────────────────────────────────────────
-- Etkin personaların açık sohbetleri. p_persona verilirse yalnızca onunkiler.
create or replace function public.persona_inbox(p_persona uuid default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_year int := extract(year from private.istanbul_today())::int;
begin
  return coalesce((
    select jsonb_agg(x order by (x ->> 'unread')::int > 0 desc, x ->> 'last_at' desc nulls last) from (
      select jsonb_build_object(
        'id', c.id,
        'persona_id', a.user_id,
        'persona_name', pp.display_name,
        'other_id', o.id,
        'other_name', o.display_name,
        'other_age', v_year - o.birth_year,
        'other_city', (select ci.name from public.cities ci where ci.id = o.home_city_id),
        'other_thumb', (select ph.thumb_path from private.active_photo_of(o.id) ph),
        'origin', c.origin,
        'expires_at', c.expires_at,
        'last_at', coalesce(c.last_message_at, c.created_at),
        'last', (select jsonb_build_object('body', m.body, 'media', m.media_path is not null, 'mine', m.sender_id = a.user_id)
                 from public.messages m where m.conversation_id = c.id order by m.created_at desc limit 1),
        'unread', (select count(*) from public.messages m
                   where m.conversation_id = c.id and m.sender_id <> a.user_id
                     and m.created_at > coalesce(persona.read_at(c, a.user_id), '-infinity')),
        'awaiting_reply', c.paid_pending_reply and c.paid_by = a.user_id,
        'incoming_request', c.paid_pending_reply and c.paid_by = o.id,
        'owner_id', case when ow.claimed_at >= c.created_at then ow.moderator_id end,
        'owner', case when ow.claimed_at >= c.created_at then (select md.label from persona.moderators md where md.id = ow.moderator_id) end,
        'note', case when ow.note_at >= c.created_at then ow.note end
      ) as x
      from persona.accounts a
      join public.profiles pp on pp.id = a.user_id
      join public.conversations c on a.user_id in (c.user_a, c.user_b)
      join public.profiles o on o.id = case when c.user_a = a.user_id then c.user_b else c.user_a end
      left join persona.conversation_owners ow on ow.conversation_id = c.id
      where a.active
        and (p_persona is null or a.user_id = p_persona)
        and c.expires_at > now()
        and o.status = 'active'
        and not private.is_blocked(a.user_id, o.id)
        -- Persona'nın kendi persona'larıyla sohbeti olmaz ama olursa gösterme.
        and not exists (select 1 from persona.accounts a2 where a2.user_id = o.id)
    ) s), '[]'::jsonb);
end
$$;

-- Sohbetin mesajları. p_mark_read: personanın okuma anı şimdi olur (gelen kutusunda okundu düşer).
create or replace function public.persona_thread(p_conversation uuid, p_mark_read boolean default true)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  c public.conversations;
  v_persona uuid;
  v_other uuid;
  v_year int := extract(year from private.istanbul_today())::int;
begin
  select * into c from public.conversations where id = p_conversation;
  if c.id is null then
    raise exception 'conversation_unavailable';
  end if;
  select a.user_id into v_persona from persona.accounts a where a.user_id in (c.user_a, c.user_b) limit 1;
  if v_persona is null then
    raise exception 'not_persona';
  end if;
  v_other := case when c.user_a = v_persona then c.user_b else c.user_a end;
  if p_mark_read then
    update public.conversations set
      read_a = case when user_a = v_persona then now() else read_a end,
      read_b = case when user_b = v_persona then now() else read_b end
    where id = c.id;
  end if;
  return jsonb_build_object(
    'id', c.id, 'persona_id', v_persona, 'other_id', v_other,
    'origin', c.origin, 'expires_at', c.expires_at, 'live', c.expires_at > now(),
    'awaiting_reply', c.paid_pending_reply and c.paid_by = v_persona,
    'incoming_request', c.paid_pending_reply and c.paid_by = v_other,
    'other', (select jsonb_build_object('name', o.display_name, 'age', v_year - o.birth_year,
                     'city', (select ci.name from public.cities ci where ci.id = o.home_city_id),
                     'photo', (select jsonb_build_object('path', ph.path, 'thumb_path', ph.thumb_path, 'expires_at', ph.expires_at, 'likes', ph.like_count)
                               from private.active_photo_of(o.id) ph))
              from public.profiles o where o.id = v_other),
    'owner_id', (select ow.moderator_id from persona.conversation_owners ow where ow.conversation_id = c.id and ow.claimed_at >= c.created_at),
    'owner', (select md.label from persona.conversation_owners ow join persona.moderators md on md.id = ow.moderator_id
              where ow.conversation_id = c.id and ow.claimed_at >= c.created_at),
    'note', (select ow.note from persona.conversation_owners ow where ow.conversation_id = c.id and ow.note_at >= c.created_at),
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'mine', m.sender_id = v_persona, 'body', m.body, 'media_path', m.media_path,
               'created_at', m.created_at,
               'by', (select md.label from persona.message_authors ma join persona.moderators md on md.id = ma.moderator_id
                      where ma.message_id = m.id))
             order by m.created_at)
      from public.messages m where m.conversation_id = c.id), '[]'::jsonb));
end
$$;

-- ── Mesaj gönderme ────────────────────────────────────────────────────────
-- Kurallar uygulamayla aynı (private.post_message), kota ve kredi düşmez.
-- Gönderen moderatör kaydedilir; sohbetin sahibi yoksa ilk yanıtla bu moderatöre atanır.
create or replace function public.persona_send(
  p_persona uuid, p_mod uuid, p_other uuid, p_message_id uuid, p_body text default null, p_with_media boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_res jsonb;
  v_conv uuid;
  v_wait int;
  v_claimed boolean := false;
  c public.conversations;
  ow persona.conversation_owners;
  v_last_mine timestamptz;
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, true);
  if exists (select 1 from persona.accounts where user_id = p_other) then
    raise exception 'user_unavailable';
  end if;
  -- Aynı istek ikinci kez geldiyse yeniden kaydetme.
  if exists (select 1 from persona.message_authors where message_id = p_message_id) then
    return private.post_message(p_persona, p_message_id, p_other, p_body, p_with_media, false);
  end if;

  -- Yanıt süresi: personanın son mesajından sonra karşı taraftan gelen ilk mesajdan bu ana.
  select * into c from public.conversations
  where user_a = least(p_persona, p_other) and user_b = greatest(p_persona, p_other) and expires_at > now();
  if c.id is not null then
    select max(m.created_at) into v_last_mine from public.messages m where m.conversation_id = c.id and m.sender_id = p_persona;
    select extract(epoch from now() - min(m.created_at))::int into v_wait
    from public.messages m
    where m.conversation_id = c.id and m.sender_id = p_other and m.created_at > coalesce(v_last_mine, '-infinity');
  end if;

  v_res := private.post_message(p_persona, p_message_id, p_other, p_body, p_with_media, false);
  v_conv := (v_res ->> 'conversation_id')::uuid;
  select * into c from public.conversations where id = v_conv;

  select * into ow from persona.conversation_owners where conversation_id = v_conv;
  if ow.conversation_id is null then
    insert into persona.conversation_owners (conversation_id, persona_id, moderator_id) values (v_conv, p_persona, p_mod);
    v_claimed := true;
  elsif ow.claimed_at < c.created_at then
    -- Sahibi yok (yalnızca not yazılmış) ya da sohbet yeniden başlamış: bu moderatöre atanır; eski sohbetin notu düşer.
    update persona.conversation_owners set moderator_id = p_mod, claimed_at = now(),
      note = case when note_at >= c.created_at then note end
    where conversation_id = v_conv;
    v_claimed := true;
  end if;

  insert into persona.message_authors (message_id, moderator_id) values (p_message_id, p_mod);
  insert into persona.reply_log (message_id, persona_id, conversation_id, moderator_id, wait_seconds, claimed)
  values (p_message_id, p_persona, v_conv, p_mod, v_wait, v_claimed);
  return v_res || jsonb_build_object('claimed', v_claimed);
end
$$;

create or replace function public.persona_set_note(p_conversation uuid, p_mod uuid, p_note text)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_persona uuid;
begin
  perform persona.require_mod(p_mod);
  select a.user_id into v_persona from public.conversations c
  join persona.accounts a on a.user_id in (c.user_a, c.user_b)
  where c.id = p_conversation limit 1;
  if v_persona is null then
    raise exception 'not_persona';
  end if;
  -- Not, sohbet sahibi olmadan da yazılabilir; sahiplik ilk yanıtla gelir (claimed_at eski tutulur).
  insert into persona.conversation_owners (conversation_id, persona_id, moderator_id, claimed_at, note, note_by, note_at)
  values (p_conversation, v_persona, p_mod, '-infinity', left(nullif(btrim(coalesce(p_note, '')), ''), 1000), p_mod, now())
  on conflict (conversation_id) do update set note = excluded.note, note_by = p_mod, note_at = now();
end
$$;

-- ── Beğenenler ve geri beğeni ─────────────────────────────────────────────
-- Personayı beğenip henüz eşleşmediği kişiler (uygulamadaki my_reach ile aynı süzgeç).
create or replace function public.persona_likers(p_persona uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_year int := extract(year from private.istanbul_today())::int;
begin
  perform persona.require(p_persona, false);
  return coalesce((
    select jsonb_agg(x order by x ->> 'liked_at' desc) from (
      select jsonb_build_object(
        'user_id', pr.id, 'name', pr.display_name, 'age', v_year - pr.birth_year,
        'city', (select ci.name from public.cities ci where ci.id = pr.home_city_id),
        'liked_at', max(l.created_at),
        'photo', (select jsonb_build_object('id', ph.id, 'path', ph.path, 'thumb_path', ph.thumb_path,
                                            'expires_at', ph.expires_at, 'likes', ph.like_count,
                                            'liked_by_persona', exists (select 1 from public.likes l2
                                                                        where l2.from_user = p_persona and l2.photo_id = ph.id))
                  from private.active_photo_of(pr.id) ph)) as x
      from public.likes l
      join public.profiles pr on pr.id = l.from_user
      where l.to_user = p_persona and pr.status = 'active'
        and not private.is_blocked(p_persona, pr.id)
        and not exists (select 1 from persona.accounts a where a.user_id = pr.id)
        and not exists (select 1 from public.conversations c
                        where c.user_a = least(p_persona, pr.id) and c.user_b = greatest(p_persona, pr.id)
                          and c.origin = 'match')
      group by pr.id
    ) s), '[]'::jsonb);
end
$$;

-- Geri beğeni: uygulamadaki like_photo persona kimliğiyle çağrılır (karşılıklıysa eşleşme açılır).
create or replace function public.persona_like(p_persona uuid, p_mod uuid, p_photo_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_prev jsonb;
  v_res jsonb;
  v_owner uuid;
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, true);
  select user_id into v_owner from public.photos where id = p_photo_id;
  if v_owner is null or exists (select 1 from persona.accounts where user_id = v_owner) then
    raise exception 'photo_unavailable';
  end if;
  v_prev := persona.act_as(p_persona);
  v_res := public.like_photo(p_photo_id);
  perform persona.act_end(v_prev);
  return v_res;
end
$$;

create or replace function public.persona_block(p_persona uuid, p_mod uuid, p_user uuid)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_prev jsonb;
begin
  perform persona.require_mod(p_mod);
  perform persona.require(p_persona, false);
  v_prev := persona.act_as(p_persona);
  perform public.block_user(p_user);
  perform persona.act_end(v_prev);
end
$$;

-- ── Moderatör raporu (sabit rapor; yalnızca admin ve super admin, edge function denetler) ──
-- Dönemde (son p_days gün): üstlendiği sohbet, gönderdiği mesaj, ortalama ilk yanıt, ortalama yanıt.
-- Süresi dolan yanıtsız: dönemde süresi dolmuş, son mesajı karşı tarafın olan persona sohbetleri; sahibine
-- (yoksa "atanmamış" satırına) yazılır.
create or replace function public.persona_report(p_days integer default 7)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_days int := case when p_days in (7, 30) then p_days else 7 end;
  v_from timestamptz := now() - make_interval(days => v_days);
begin
  return jsonb_build_object(
    'days', v_days,
    'rows', coalesce((
      select jsonb_agg(r order by (r ->> 'messages')::int desc) from (
        select jsonb_build_object(
          'moderator_id', md.id, 'label', md.label,
          'claimed', count(*) filter (where rl.claimed),
          'messages', count(rl.message_id),
          'avg_first_reply_s', round(avg(rl.wait_seconds) filter (where rl.claimed and rl.wait_seconds is not null)),
          'avg_reply_s', round(avg(rl.wait_seconds) filter (where rl.wait_seconds is not null)),
          'expired_unanswered', (select count(*) from public.conversations c
                                 join persona.conversation_owners ow on ow.conversation_id = c.id and ow.claimed_at >= c.created_at
                                 where ow.moderator_id = md.id and c.expires_at between v_from and now()
                                   and (select m.sender_id from public.messages m where m.conversation_id = c.id
                                        order by m.created_at desc limit 1) <> ow.persona_id)
        ) as r
        from persona.moderators md
        left join persona.reply_log rl on rl.moderator_id = md.id and rl.sent_at >= v_from
        group by md.id, md.label
        having count(rl.message_id) > 0 or exists (
          select 1 from persona.conversation_owners ow2 join public.conversations c2 on c2.id = ow2.conversation_id
          where ow2.moderator_id = md.id and c2.expires_at between v_from and now())
      ) s), '[]'::jsonb),
    'unassigned', jsonb_build_object(
      'open', (select count(*) from public.conversations c
               join persona.accounts a on a.user_id in (c.user_a, c.user_b) and a.active
               left join persona.conversation_owners ow on ow.conversation_id = c.id and ow.claimed_at >= c.created_at
               where c.expires_at > now() and ow.moderator_id is null),
      'expired_unanswered', (select count(*) from public.conversations c
                             join persona.accounts a on a.user_id in (c.user_a, c.user_b)
                             left join persona.conversation_owners ow on ow.conversation_id = c.id and ow.claimed_at >= c.created_at
                             where c.expires_at between v_from and now() and ow.moderator_id is null
                               and exists (select 1 from public.messages m where m.conversation_id = c.id)))
  );
end
$$;

-- ── Yetkiler ──────────────────────────────────────────────────────────────
-- Yalnızca servis anahtarı (persona-desk edge function). İstemciler hiçbirini çağıramaz.
revoke execute on all functions in schema persona from public, anon, authenticated;
grant execute on all functions in schema persona to service_role;
revoke execute on function
  public.persona_touch(uuid, text, text), public.persona_list(),
  public.persona_create(uuid, uuid, text, integer, public.gender, smallint, text, jsonb),
  public.persona_update_profile(uuid, uuid, text, integer, public.gender),
  public.persona_set_city(uuid, uuid, smallint, text), public.persona_set_blueprint(uuid, uuid, jsonb),
  public.persona_set_active(uuid, uuid, boolean), public.persona_create_photo(uuid, uuid, uuid),
  public.persona_inbox(uuid), public.persona_thread(uuid, boolean),
  public.persona_send(uuid, uuid, uuid, uuid, text, boolean), public.persona_set_note(uuid, uuid, text),
  public.persona_likers(uuid), public.persona_like(uuid, uuid, uuid), public.persona_block(uuid, uuid, uuid),
  public.persona_report(integer)
from public, anon, authenticated;
grant execute on function
  public.persona_touch(uuid, text, text), public.persona_list(),
  public.persona_create(uuid, uuid, text, integer, public.gender, smallint, text, jsonb),
  public.persona_update_profile(uuid, uuid, text, integer, public.gender),
  public.persona_set_city(uuid, uuid, smallint, text), public.persona_set_blueprint(uuid, uuid, jsonb),
  public.persona_set_active(uuid, uuid, boolean), public.persona_create_photo(uuid, uuid, uuid),
  public.persona_inbox(uuid), public.persona_thread(uuid, boolean),
  public.persona_send(uuid, uuid, uuid, uuid, text, boolean), public.persona_set_note(uuid, uuid, text),
  public.persona_likers(uuid), public.persona_like(uuid, uuid, uuid), public.persona_block(uuid, uuid, uuid),
  public.persona_report(integer)
to service_role;
