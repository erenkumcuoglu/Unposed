-- Bildirimler (Eren onayı k18, 2026-12-02; tasarım: ortak not bildirim-tasarim.md).
-- iOS: doğrudan APNs; Android: FCM. Gönderen push-send edge function'ı (pg_cron her dakika).
-- Olaylar: yeni mesaj (aynı sohbetten 5 dakikada en fazla 1), beğeni (toplanır, saatte en fazla 1), eşleşme (iki taraf).
-- Metinde isim, mesaj içeriği ve fotoğraf yok. Askıdaki, banlı ve engellenen kişiye/kişiden bildirim yok.

create table public.push_devices (
  token      text primary key check (char_length(token) between 16 and 4096),
  user_id    uuid not null references public.profiles (id) on delete cascade,
  platform   text not null check (platform in ('ios', 'android')),
  env        text not null default 'production' check (env in ('sandbox', 'production')),
  updated_at timestamptz not null default now()
);
create index push_devices_user on public.push_devices (user_id);
alter table public.push_devices enable row level security;  -- politika yok: istemci yalnız RPC ile yazar
revoke all on public.push_devices from anon, authenticated;

create table public.push_prefs (
  user_id  uuid primary key references public.profiles (id) on delete cascade,
  messages boolean not null default true,
  likes    boolean not null default true,
  matches  boolean not null default true
);
alter table public.push_prefs enable row level security;
revoke all on public.push_prefs from anon, authenticated;

create table private.push_outbox (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  kind       text not null check (kind in ('message', 'like', 'match')),
  ref        uuid,                         -- karşı tarafın kimliği (sohbeti açmak için); beğenide null
  count      integer not null default 1,
  created_at timestamptz not null default now(),
  send_after timestamptz not null default now(),
  sent_at    timestamptz,
  error      text
);
create index push_outbox_due on private.push_outbox (send_after) where sent_at is null;
create index push_outbox_user on private.push_outbox (user_id, kind, created_at);

-- ── İstemci ──────────────────────────────────────────────────────────────
create or replace function public.register_push(p_token text, p_platform text, p_env text default 'production')
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  if p_platform not in ('ios', 'android') or char_length(coalesce(p_token, '')) not between 16 and 4096 then
    raise exception 'invalid_token';
  end if;
  insert into public.push_devices (token, user_id, platform, env, updated_at)
  values (p_token, me.id, p_platform, case when p_env = 'sandbox' then 'sandbox' else 'production' end, now())
  on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, env = excluded.env,
    updated_at = now();
end
$$;

-- Çıkışta: bu cihaza artık bildirim gitmez.
create or replace function public.unregister_push(p_token text)
returns void language sql volatile security definer set search_path = '' as $$
  delete from public.push_devices where token = p_token and user_id = auth.uid()
$$;

create or replace function public.my_push_prefs()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('messages', coalesce(p.messages, true), 'likes', coalesce(p.likes, true),
                            'matches', coalesce(p.matches, true))
  from (select auth.uid() as uid) u left join public.push_prefs p on p.user_id = u.uid
$$;

create or replace function public.set_push_prefs(p_messages boolean, p_likes boolean, p_matches boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  insert into public.push_prefs (user_id, messages, likes, matches)
  values (me.id, coalesce(p_messages, true), coalesce(p_likes, true), coalesce(p_matches, true))
  on conflict (user_id) do update set messages = excluded.messages, likes = excluded.likes, matches = excluded.matches;
  return public.my_push_prefs();
end
$$;

-- ── Kuyruğa yazma ────────────────────────────────────────────────────────
-- Alıcı etkin olmalı, tercihi açık olmalı, kayıtlı cihazı olmalı; iki taraf arasında engel olmamalı.
create or replace function private.push_allowed(p_to uuid, p_from uuid, p_kind text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = p_to and status = 'active')
     and exists (select 1 from public.push_devices where user_id = p_to)
     and coalesce((select case p_kind when 'message' then messages when 'like' then likes else matches end
                   from public.push_prefs where user_id = p_to), true)
     and (p_from is null or not exists (select 1 from public.blocks b
          where (b.blocker = p_to and b.blocked = p_from) or (b.blocker = p_from and b.blocked = p_to)))
$$;

create or replace function private.push_on_message() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_to uuid;
begin
  select case when c.user_a = new.sender_id then c.user_b else c.user_a end into v_to
  from public.conversations c where c.id = new.conversation_id;
  if v_to is null or not private.push_allowed(v_to, new.sender_id, 'message') then
    return new;
  end if;
  -- Aynı sohbetten 5 dakikada en fazla bir bildirim.
  if exists (select 1 from private.push_outbox where user_id = v_to and kind = 'message' and ref = new.sender_id
             and created_at > now() - interval '5 minutes') then
    return new;
  end if;
  insert into private.push_outbox (user_id, kind, ref) values (v_to, 'message', new.sender_id);
  return new;
end
$$;
create trigger messages_push after insert on public.messages for each row execute function private.push_on_message();

-- Beğeniler toplanır: bekleyen bildirim varsa sayısı artar; son bir saatte gönderildiyse bir saati doldurunca gider.
create or replace function private.push_on_like() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_last timestamptz;
begin
  if not private.push_allowed(new.to_user, new.from_user, 'like') then
    return new;
  end if;
  update private.push_outbox set count = count + 1
  where id = (select id from private.push_outbox where user_id = new.to_user and kind = 'like' and sent_at is null
              order by id desc limit 1);
  if found then
    return new;
  end if;
  select max(sent_at) into v_last from private.push_outbox where user_id = new.to_user and kind = 'like';
  insert into private.push_outbox (user_id, kind, send_after)
  values (new.to_user, 'like', greatest(now(), coalesce(v_last + interval '1 hour', now())));
  return new;
end
$$;
create trigger likes_push after insert on public.likes for each row execute function private.push_on_like();

create or replace function private.push_on_match() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.origin <> 'match' or (tg_op = 'UPDATE' and old.origin = 'match' and old.expires_at > now()) then
    return new;
  end if;
  if private.push_allowed(new.user_a, new.user_b, 'match') then
    insert into private.push_outbox (user_id, kind, ref) values (new.user_a, 'match', new.user_b);
  end if;
  if private.push_allowed(new.user_b, new.user_a, 'match') then
    insert into private.push_outbox (user_id, kind, ref) values (new.user_b, 'match', new.user_a);
  end if;
  return new;
end
$$;
create trigger conversations_push_insert after insert on public.conversations
  for each row execute function private.push_on_match();
create trigger conversations_push_update after update of origin, expires_at on public.conversations
  for each row when (new.origin = 'match') execute function private.push_on_match();

-- ── Gönderim (push-send, yalnız servis anahtarı) ─────────────────────────
-- Sırası gelenler, alıcının cihazlarıyla. Gönderim anında da alıcı etkin olmalı.
create or replace function public.push_batch(p_limit integer default 200)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'kind', o.kind, 'ref', o.ref, 'count', o.count,
    'devices', (select coalesce(jsonb_agg(jsonb_build_object('token', d.token, 'platform', d.platform, 'env', d.env)), '[]'::jsonb)
                from public.push_devices d where d.user_id = o.user_id))), '[]'::jsonb)
  from (select * from private.push_outbox o
        where o.sent_at is null and o.send_after <= now()
          and exists (select 1 from public.profiles p where p.id = o.user_id and p.status = 'active')
        order by o.id limit least(greatest(p_limit, 1), 1000)) o
$$;

create or replace function public.push_done(p_ids bigint[], p_dead_tokens text[] default '{}', p_error text default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  update private.push_outbox set sent_at = now(), error = p_error where id = any (p_ids);
  delete from public.push_devices where token = any (coalesce(p_dead_tokens, '{}'));
  -- Gönderilenler ve gönderilemeyecek kadar eskiyenler 7 gün sonra silinir.
  delete from private.push_outbox where (sent_at is not null and sent_at < now() - interval '7 days')
                                     or (sent_at is null and created_at < now() - interval '7 days');
end
$$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('unposed-push-send', '* * * * *', 'select private.invoke_function(''push-send'')');
  end if;
end
$$;

-- ── Yetkiler ─────────────────────────────────────────────────────────────
revoke execute on function
  private.push_allowed(uuid, uuid, text), private.push_on_message(), private.push_on_like(), private.push_on_match()
from public, anon, authenticated;
revoke execute on function public.push_batch(integer), public.push_done(bigint[], text[], text) from public, anon, authenticated;
grant execute on function public.push_batch(integer), public.push_done(bigint[], text[], text) to service_role;
revoke execute on function
  public.register_push(text, text, text), public.unregister_push(text), public.my_push_prefs(),
  public.set_push_prefs(boolean, boolean, boolean)
from public, anon;
grant execute on function
  public.register_push(text, text, text), public.unregister_push(text), public.my_push_prefs(),
  public.set_push_prefs(boolean, boolean, boolean)
to authenticated;
