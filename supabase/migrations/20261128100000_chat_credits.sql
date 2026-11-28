-- Sohbet, kredi defteri ve kredi kullanım alanları (iş kayıtları #14, #17, #18, #20, #22, #16, #23, #15).
-- Kural yine aynı: istemci tablolara yazmaz, her işlem burada denetlenir. Bedeller app_config'ten okunur (ÖRNEK).

-- ── Şema eklemeleri ──────────────────────────────────────────────────────
alter table public.conversations
  add column paid_by uuid references public.profiles (id) on delete set null,  -- eşleşmeden ilk mesajı atan
  add column read_a  timestamptz,                                              -- user_a'nın son okuduğu an
  add column read_b  timestamptz;

insert into public.app_config (key, value, note) values
  ('paid_requires_photo', 'false', 'Eşleşmeden mesaj için aktif kare şart mı? Karar açık (#27); Eren: fotoğrafsız yalnızca ücretli etkileşir'),
  ('credit_packs', '[{"product_id":"unposed.credits.10","credits":10,"example_price":"₺49,99"},{"product_id":"unposed.credits.30","credits":30,"example_price":"₺119,99","featured":true},{"product_id":"unposed.credits.80","credits":80,"example_price":"₺249,99"}]',
   'Kredi paketleri. Gerçek fiyat mağazadan gelir; example_price yalnızca mağaza bağlanmadan önceki geliştirme içindir (ÖRNEK)'),
  ('dev_purchases', 'false', 'true ise mağazasız deneme satın alması çalışır. Yalnızca yerelde (seed) açılır')
on conflict (key) do nothing;

-- Sohbet ekranının canlı güncellenmesi (Realtime). Satırları RLS süzer.
alter publication supabase_realtime add table public.messages, public.conversations;

-- ── Kredi yardımcıları ───────────────────────────────────────────────────
-- Harcama: bakiye yetmezse 'insufficient_credits'. Defter satırı ve bakiye aynı işlemde.
create or replace function private.spend(p_user uuid, p_amount int, p_reason text, p_ref text)
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v_balance int;
begin
  if p_amount is null or p_amount <= 0 then
    return (select balance from public.wallets where user_id = p_user);
  end if;
  update public.wallets set balance = balance - p_amount, updated_at = now()
  where user_id = p_user and balance >= p_amount
  returning balance into v_balance;
  if v_balance is null then
    raise exception 'insufficient_credits';
  end if;
  insert into public.credit_ledger (user_id, delta, reason, ref_id) values (p_user, -p_amount, p_reason, p_ref);
  return v_balance;
end
$$;

-- Kazanım: (reason, ref) tekil; aynı satın alma ya da ödül iki kez yazılmaz. Yazıldıysa true.
create or replace function private.grant_credits(p_user uuid, p_amount int, p_reason text, p_ref text)
returns boolean language plpgsql volatile security definer set search_path = '' as $$
declare
  v_rows int;
begin
  insert into public.credit_ledger (user_id, delta, reason, ref_id) values (p_user, p_amount, p_reason, p_ref)
  on conflict (reason, ref_id) do nothing;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    return false;
  end if;
  insert into public.wallets (user_id, balance) values (p_user, p_amount)
  on conflict (user_id) do update set balance = public.wallets.balance + p_amount, updated_at = now();
  return true;
end
$$;

create or replace function private.config_bool(p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select (value #>> '{}')::boolean from public.app_config where key = p_key), false)
$$;

-- Bugünün (İstanbul) kota satırı.
create or replace function private.usage_today(p_user uuid)
returns public.daily_usage language plpgsql volatile security definer set search_path = '' as $$
declare
  v public.daily_usage;
begin
  insert into public.daily_usage (user_id, day) values (p_user, private.istanbul_today())
  on conflict (user_id, day) do nothing;
  select * into v from public.daily_usage where user_id = p_user and day = private.istanbul_today() for update;
  return v;
end
$$;

-- Akış filtresi (24 saatlik hak): açıksa cinsiyet kodu, değilse null.
create or replace function private.active_filter(p_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select nullif(e.value ->> 'gender', 'all') from public.entitlements e
  where e.user_id = p_user and e.kind = 'feed_filter' and e.until > now()
$$;

-- ── Uygulama durumu (genişletildi) ───────────────────────────────────────
create or replace function public.my_state()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  p public.profiles;
  ph public.photos;
  u public.daily_usage;
  f public.entitlements;
begin
  if uid is null or not exists (select 1 from auth.users where id = uid) then
    raise exception 'not_authenticated';
  end if;
  select * into p from public.profiles where id = uid;
  select * into ph from private.active_photo_of(uid);
  select * into u from public.daily_usage where user_id = uid and day = private.istanbul_today();
  select * into f from public.entitlements where user_id = uid and kind = 'feed_filter' and until > now();
  return jsonb_build_object(
    'profile', case when p.id is null then null else jsonb_build_object(
      'id', p.id,
      'display_name', p.display_name,
      'age', extract(year from private.istanbul_today())::int - p.birth_year,
      'gender', p.gender,
      'home_city', (select jsonb_build_object('id', c.id, 'name', c.name) from public.cities c where c.id = p.home_city_id),
      'feed_city', (select jsonb_build_object('id', c.id, 'name', c.name) from public.cities c where c.id = p.feed_city_id),
      'invite_code', p.invite_code,
      'status', p.status) end,
    'active_photo', case when ph.id is null then null else jsonb_build_object(
      'id', ph.id, 'path', ph.path, 'thumb_path', ph.thumb_path,
      'created_at', ph.created_at, 'expires_at', ph.expires_at,
      'like_count', ph.like_count, 'boosted', coalesce(ph.boosted_until > now(), false),
      'boosted_until', ph.boosted_until) end,
    'balance', coalesce((select balance from public.wallets where user_id = uid), 0),
    'free_messages_left', greatest(coalesce(private.config_int('free_messages_per_day'), 5) - coalesce(u.free_messages_used, 0), 0),
    'free_city_change_left', not coalesce(u.free_city_change_used, false),
    'filter', case when f.user_id is null then null else jsonb_build_object('gender', f.value ->> 'gender', 'until', f.until) end,
    'unread', (select count(*) from public.conversations c
               where uid in (c.user_a, c.user_b) and c.expires_at > now()
                 and c.last_message_at is not null
                 and not private.is_blocked(c.user_a, c.user_b)
                 and c.last_message_at > coalesce(case when c.user_a = uid then c.read_a else c.read_b end, '-infinity')
                 and exists (select 1 from public.messages m where m.conversation_id = c.id and m.sender_id <> uid
                             and m.created_at > coalesce(case when c.user_a = uid then c.read_a else c.read_b end, '-infinity'))),
    'config', (select jsonb_object_agg(key, value) from public.app_config where key <> 'dev_purchases')
              || jsonb_build_object('dev_purchases', private.config_bool('dev_purchases'))
  );
end
$$;

-- ── Akış (filtre ve canlı sohbet bilgisi eklendi) ────────────────────────
create or replace function public.feed(p_limit integer default 90, p_offset integer default 0)
returns table (
  photo_id uuid, user_id uuid, display_name text, age integer, city_name text,
  like_count integer, liked_by_me boolean, is_mine boolean, is_match boolean, boosted boolean,
  created_at timestamptz, expires_at timestamptz, path text, thumb_path text)
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_year int := extract(year from private.istanbul_today())::int;
  v_gender text := private.active_filter(me.id);
begin
  return query
  select ph.id, ph.user_id, pr.display_name, v_year - pr.birth_year, c.name,
         ph.like_count,
         exists (select 1 from public.likes l where l.from_user = me.id and l.photo_id = ph.id),
         ph.user_id = me.id,
         -- Açık bir sohbet var mı (eşleşme ya da eşleşmeden mesaj): "Sohbete git"
         exists (select 1 from public.conversations cv
                 where cv.user_a = least(me.id, ph.user_id) and cv.user_b = greatest(me.id, ph.user_id)
                   and cv.expires_at > now()),
         coalesce(ph.boosted_until > now(), false),
         ph.created_at, ph.expires_at, ph.path, ph.thumb_path
  from public.photos ph
  join public.profiles pr on pr.id = ph.user_id
  join public.cities c on c.id = ph.city_id
  where ph.status = 'active'
    and ph.expires_at > now()
    and pr.status = 'active'
    and (ph.user_id = me.id or (ph.city_id = me.feed_city_id and (v_gender is null or pr.gender::text = v_gender)))
    and not private.is_blocked(me.id, ph.user_id)
  order by (ph.user_id = me.id) desc,
           coalesce(ph.boosted_until > now(), false) desc,
           ph.like_count desc,
           ph.created_at desc
  limit least(greatest(p_limit, 1), 200) offset greatest(p_offset, 0);
end
$$;

-- Eşleşme: süresi dolmuş eski sohbet de yeniden eşleşmeyle açılır.
create or replace function public.like_photo(p_photo_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  ph public.photos;
  v_inserted int;
  v_conv uuid;
  v_matched boolean := false;
  v_hours int := coalesce(private.config_int('conversation_hours'), 24);
begin
  if (select id from private.active_photo_of(me.id)) is null then
    raise exception 'need_photo';
  end if;
  select * into ph from public.photos where id = p_photo_id;
  if ph.id is null or ph.status <> 'active' or ph.expires_at <= now() then
    raise exception 'photo_unavailable';
  end if;
  if ph.user_id = me.id then
    raise exception 'own_photo';
  end if;
  if private.is_blocked(me.id, ph.user_id) then
    raise exception 'photo_unavailable';
  end if;

  insert into public.likes (from_user, to_user, photo_id) values (me.id, ph.user_id, ph.id)
  on conflict do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted > 0 then
    update public.photos set like_count = like_count + 1 where id = ph.id returning * into ph;
  end if;

  if exists (select 1 from public.likes where from_user = ph.user_id and to_user = me.id) then
    insert into public.conversations (user_a, user_b, origin, expires_at)
    values (least(me.id, ph.user_id), greatest(me.id, ph.user_id), 'match', now() + make_interval(hours => v_hours))
    on conflict (user_a, user_b) do update
      set origin = 'match', paid_pending_reply = false,
          expires_at = greatest(public.conversations.expires_at, excluded.expires_at)
      where public.conversations.origin <> 'match' or public.conversations.expires_at <= now()
    returning id into v_conv;
    if v_conv is null then
      select id into v_conv from public.conversations
      where user_a = least(me.id, ph.user_id) and user_b = greatest(me.id, ph.user_id);
    end if;
    v_matched := true;
  end if;

  return jsonb_build_object('liked', true, 'like_count', ph.like_count,
                            'matched', v_matched, 'conversation_id', v_conv);
end
$$;

-- ── Sohbet ───────────────────────────────────────────────────────────────
-- Sohbeti karşı kişiyle açar: başlık bilgisi, durum ve yazabilir mi.
create or replace function public.open_chat(p_other uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  o public.profiles;
  cv public.conversations;
  v_year int := extract(year from private.istanbul_today())::int;
  v_live boolean;
begin
  select * into o from public.profiles where id = p_other;
  if o.id is null or o.id = me.id or o.status <> 'active' or private.is_blocked(me.id, o.id) then
    raise exception 'user_unavailable';
  end if;
  select * into cv from public.conversations where user_a = least(me.id, o.id) and user_b = greatest(me.id, o.id);
  v_live := cv.id is not null and cv.expires_at > now();
  if v_live then
    update public.conversations set
      read_a = case when user_a = me.id then now() else read_a end,
      read_b = case when user_b = me.id then now() else read_b end
    where id = cv.id;
  end if;
  return jsonb_build_object(
    'conversation_id', case when v_live then cv.id end,
    'other_id', o.id, 'display_name', o.display_name, 'age', v_year - o.birth_year,
    'thumb_path', (select a.thumb_path from private.active_photo_of(o.id) a),
    'origin', case when v_live then cv.origin end,
    'expires_at', case when v_live then cv.expires_at end,
    -- Eşleşmeden mesaj attım, yanıt bekliyorum
    'awaiting_reply', v_live and cv.paid_pending_reply and cv.paid_by = me.id,
    -- Bana eşleşmeden mesaj geldi
    'incoming_request', v_live and cv.paid_pending_reply and cv.paid_by = o.id,
    'has_photo', (select id from private.active_photo_of(me.id)) is not null
  );
end
$$;

create or replace function public.chat_messages(p_conversation uuid, p_limit integer default 200)
returns table (id uuid, mine boolean, body text, media_path text, created_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  cv public.conversations;
begin
  select * into cv from public.conversations c where c.id = p_conversation and me.id in (c.user_a, c.user_b);
  if cv.id is null or cv.expires_at <= now() or private.is_blocked(cv.user_a, cv.user_b) then
    raise exception 'conversation_unavailable';
  end if;
  update public.conversations set
    read_a = case when user_a = me.id then now() else read_a end,
    read_b = case when user_b = me.id then now() else read_b end
  where public.conversations.id = cv.id;
  return query
  select * from (
    select m.id, m.sender_id = me.id, m.body, m.media_path, m.created_at
    from public.messages m where m.conversation_id = cv.id
    order by m.created_at desc limit least(greatest(p_limit, 1), 500)) s
  order by s.created_at;
end
$$;

-- Mesaj gönder. p_message_id istemcide üretilir: aynı istek iki kez gelirse tek mesaj yazılır.
-- Fotoğraflı mesajda dosya önce {uid}/m_{id}.jpg yoluna yüklenir.
create or replace function public.send_message(p_message_id uuid, p_other uuid, p_body text default null, p_with_media boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  o public.profiles;
  cv public.conversations;
  u public.daily_usage;
  v_body text := nullif(btrim(coalesce(p_body, '')), '');
  v_media text;
  v_hours int := coalesce(private.config_int('conversation_hours'), 24);
  v_free int := coalesce(private.config_int('free_messages_per_day'), 5);
  v_charge text := 'none';  -- none | free | message | first_message
  v_existing public.messages;
begin
  select * into v_existing from public.messages where id = p_message_id;
  if v_existing.id is not null then
    if v_existing.sender_id <> me.id then
      raise exception 'duplicate_message';
    end if;
    return jsonb_build_object('message_id', v_existing.id, 'conversation_id', v_existing.conversation_id,
                              'charged', 'none', 'state', public.my_state());
  end if;

  select * into o from public.profiles where id = p_other;
  if o.id is null or o.id = me.id or o.status <> 'active' or private.is_blocked(me.id, o.id) then
    raise exception 'user_unavailable';
  end if;
  if v_body is not null and char_length(v_body) > 400 then
    raise exception 'message_too_long';
  end if;
  if p_with_media then
    v_media := me.id::text || '/m_' || p_message_id::text || '.jpg';
    if not exists (select 1 from storage.objects where bucket_id = 'photos' and name = v_media) then
      raise exception 'upload_missing';
    end if;
  end if;
  if v_body is null and v_media is null then
    raise exception 'empty_message';
  end if;

  select * into cv from public.conversations
  where user_a = least(me.id, o.id) and user_b = greatest(me.id, o.id) for update;

  if cv.id is null or cv.expires_at <= now() then
    -- Eşleşmeden mesaj: yanıt gelene kadar tek mesaj, fotoğraf yok, bedeli kredi.
    if v_media is not null then
      raise exception 'no_media_first';
    end if;
    if private.config_bool('paid_requires_photo') and (select id from private.active_photo_of(me.id)) is null then
      raise exception 'need_photo';
    end if;
    perform private.spend(me.id, coalesce(private.config_int('cost_first_message'), 2), 'first_message', p_message_id::text);
    v_charge := 'first_message';
    insert into public.conversations (user_a, user_b, origin, expires_at, paid_pending_reply, paid_by)
    values (least(me.id, o.id), greatest(me.id, o.id), 'paid', now() + make_interval(hours => v_hours), true, me.id)
    on conflict (user_a, user_b) do update
      set origin = 'paid', paid_pending_reply = true, paid_by = me.id, created_at = now(),
          expires_at = excluded.expires_at, last_message_at = null, read_a = null, read_b = null
    returning * into cv;
    -- Önceki, süresi dolmuş sohbetin mesajları yeni sohbete taşınmaz.
    delete from public.messages where conversation_id = cv.id;
  else
    if cv.paid_pending_reply then
      if cv.paid_by = me.id then
        raise exception 'awaiting_reply';
      end if;
      -- Karşı taraf yanıtladı: sohbet açılır.
      update public.conversations set paid_pending_reply = false where id = cv.id;
    end if;
    -- Günlük ücretsiz kota, sonrası mesaj başı kredi.
    u := private.usage_today(me.id);
    if u.free_messages_used < v_free then
      update public.daily_usage set free_messages_used = free_messages_used + 1
      where user_id = me.id and day = u.day;
      v_charge := 'free';
    else
      perform private.spend(me.id, coalesce(private.config_int('cost_message'), 1), 'message', p_message_id::text);
      v_charge := 'message';
    end if;
  end if;

  insert into public.messages (id, conversation_id, sender_id, body, media_path)
  values (p_message_id, cv.id, me.id, v_body, v_media);
  -- Her mesaj sohbet sayacını yeniden 24 saate kurar.
  update public.conversations set last_message_at = now(), expires_at = now() + make_interval(hours => v_hours),
    read_a = case when user_a = me.id then now() else read_a end,
    read_b = case when user_b = me.id then now() else read_b end
  where id = cv.id;

  return jsonb_build_object('message_id', p_message_id, 'conversation_id', cv.id,
                            'charged', v_charge, 'state', public.my_state());
end
$$;

-- Sohbet listesi: okunmamış sayısı, köken ve bekleme durumu eklendi.
drop function public.my_conversations();
create function public.my_conversations()
returns table (id uuid, other_id uuid, display_name text, age integer, thumb_path text,
               expires_at timestamptz, last_message text, last_mine boolean, unread integer,
               origin public.conversation_origin, awaiting_reply boolean, incoming_request boolean)
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_year int := extract(year from private.istanbul_today())::int;
begin
  return query
  select c.id, o.id, o.display_name, v_year - o.birth_year,
         (select a.thumb_path from private.active_photo_of(o.id) a),
         c.expires_at,
         lm.txt, lm.mine,
         (select count(*)::int from public.messages m
          where m.conversation_id = c.id and m.sender_id <> me.id
            and m.created_at > coalesce(case when c.user_a = me.id then c.read_a else c.read_b end, '-infinity')),
         c.origin,
         c.paid_pending_reply and c.paid_by = me.id,
         c.paid_pending_reply and c.paid_by = o.id
  from public.conversations c
  join public.profiles o on o.id = case when c.user_a = me.id then c.user_b else c.user_a end
  left join lateral (
    select case when m.body is not null then m.body else 'Anlık fotoğraf' end as txt, m.sender_id = me.id as mine
    from public.messages m where m.conversation_id = c.id order by m.created_at desc limit 1) lm on true
  where me.id in (c.user_a, c.user_b)
    and c.expires_at > now()
    and o.status = 'active'
    and not private.is_blocked(me.id, o.id)
  order by coalesce(c.last_message_at, c.created_at) desc;
end
$$;

-- Sohbet fotoğrafları: yalnızca o sohbetin üyeleri, sohbet açıkken okur.
create or replace function private.can_view_media(p_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select
    split_part(p_name, '/', 1) = auth.uid()::text
    or exists (
      select 1 from public.photos ph
      join public.profiles pr on pr.id = ph.user_id
      where (ph.path = p_name or ph.thumb_path = p_name)
        and ph.status = 'active' and ph.expires_at > now()
        and pr.status = 'active'
        and not private.is_blocked(auth.uid(), ph.user_id))
    or exists (
      select 1 from public.messages m
      join public.conversations c on c.id = m.conversation_id
      where m.media_path = p_name
        and auth.uid() in (c.user_a, c.user_b)
        and c.expires_at > now()
        and not private.is_blocked(c.user_a, c.user_b))
$$;

-- ── Kredi kullanım alanları ──────────────────────────────────────────────
-- Öne çıkarma: karen akışın tepesine çıkar (boost_minutes).
create or replace function public.boost_photo()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  ph public.photos;
  v_ref text := gen_random_uuid()::text;
begin
  select * into ph from private.active_photo_of(me.id);
  if ph.id is null then
    raise exception 'need_photo';
  end if;
  perform private.spend(me.id, coalesce(private.config_int('cost_boost'), 3), 'boost', v_ref);
  update public.photos set boosted_until =
    greatest(coalesce(boosted_until, now()), now()) + make_interval(mins => coalesce(private.config_int('boost_minutes'), 60))
  where id = ph.id;
  return public.my_state();
end
$$;

-- Süre uzatma: karenin ömrüne life_extend_hours ekler.
create or replace function public.extend_photo()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  ph public.photos;
begin
  select * into ph from private.active_photo_of(me.id);
  if ph.id is null then
    raise exception 'need_photo';
  end if;
  perform private.spend(me.id, coalesce(private.config_int('cost_life'), 2), 'life', gen_random_uuid()::text);
  update public.photos set expires_at = expires_at + make_interval(hours => coalesce(private.config_int('life_extend_hours'), 12))
  where id = ph.id;
  return public.my_state();
end
$$;

-- Akış filtresi: 'all' her zaman ücretsiz. Cinsiyet filtresi filter_hours boyunca açık kalır; açıkken değiştirmek ücretsiz.
create or replace function public.set_feed_filter(p_gender text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_active boolean;
begin
  if p_gender not in ('all', 'k', 'e') then
    raise exception 'invalid_filter';
  end if;
  v_active := exists (select 1 from public.entitlements where user_id = me.id and kind = 'feed_filter' and until > now());
  if v_active then
    update public.entitlements set value = jsonb_build_object('gender', p_gender)
    where user_id = me.id and kind = 'feed_filter';
  elsif p_gender <> 'all' then
    perform private.spend(me.id, coalesce(private.config_int('cost_filter'), 3), 'filter', gen_random_uuid()::text);
    insert into public.entitlements (user_id, kind, until, value)
    values (me.id, 'feed_filter', now() + make_interval(hours => coalesce(private.config_int('filter_hours'), 24)),
            jsonb_build_object('gender', p_gender))
    on conflict (user_id, kind) do update set until = excluded.until, value = excluded.value;
  end if;
  return public.my_state();
end
$$;

-- Akış şehri: kendi şehrine dönmek ücretsiz; başka şehre günde bir değişiklik ücretsiz, sonrası kredi.
create or replace function public.set_feed_city(p_city_id smallint)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  u public.daily_usage;
begin
  if not exists (select 1 from public.cities where id = p_city_id) then
    raise exception 'invalid_city';
  end if;
  if p_city_id is not distinct from me.feed_city_id then
    return public.my_state();
  end if;
  if p_city_id is distinct from me.home_city_id then
    u := private.usage_today(me.id);
    if not u.free_city_change_used then
      update public.daily_usage set free_city_change_used = true where user_id = me.id and day = u.day;
    else
      perform private.spend(me.id, coalesce(private.config_int('cost_city_change'), 2), 'city', gen_random_uuid()::text);
    end if;
  end if;
  update public.profiles set feed_city_id = p_city_id, feed_city_changed_at = now() where id = me.id;
  return public.my_state();
end
$$;

-- ── Satın alma ───────────────────────────────────────────────────────────
-- Mağaza işlemini krediye çevirir. İşlem kimliği tekil: aynı satın alma iki kez yazılmaz.
create or replace function private.grant_purchase(p_user uuid, p_product text, p_transaction text)
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v_credits int;
begin
  select (x ->> 'credits')::int into v_credits
  from jsonb_array_elements((select value from public.app_config where key = 'credit_packs')) x
  where x ->> 'product_id' = p_product;
  if v_credits is null then
    raise exception 'unknown_product';
  end if;
  if coalesce(btrim(p_transaction), '') = '' then
    raise exception 'invalid_transaction';
  end if;
  perform private.grant_credits(p_user, v_credits, 'purchase', p_transaction);
  return v_credits;
end
$$;

-- Canlı yol: RevenueCat web kancası (sunucu anahtarıyla) bunu çağırır. İstemciye kapalı (#18).
create or replace function public.grant_purchase_from_store(p_user uuid, p_product text, p_transaction text)
returns integer language sql volatile security definer set search_path = '' as $$
  select private.grant_purchase(p_user, p_product, p_transaction)
$$;

-- Geliştirme yolu: mağaza bağlanmadan önce simülatörde denemek için. Yalnızca dev_purchases açıksa (yerel).
create or replace function public.dev_purchase(p_product text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_credits int;
begin
  if not private.config_bool('dev_purchases') then
    raise exception 'not_available';
  end if;
  v_credits := private.grant_purchase(me.id, p_product, 'dev-' || gen_random_uuid()::text);
  return jsonb_build_object('credits', v_credits, 'state', public.my_state());
end
$$;

-- ── Davet ödülü ──────────────────────────────────────────────────────────
-- Davetli ilk karesini paylaşınca iki tarafa da referral_reward kredi. Cihaz başına tek ödül: DeviceCheck ile (#22, açık).
create or replace function private.reward_referral() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r public.referrals;
  v_amount int := coalesce(private.config_int('referral_reward'), 5);
begin
  select * into r from public.referrals where referee = new.user_id and status = 'pending' for update;
  if r.referee is null then
    return new;
  end if;
  update public.referrals set status = 'rewarded', rewarded_at = now() where referee = r.referee;
  perform private.grant_credits(r.referee, v_amount, 'referral', r.referee::text || ':referee');
  perform private.grant_credits(r.referrer, v_amount, 'referral', r.referee::text || ':referrer');
  return new;
end
$$;
create trigger photos_reward_referral after insert on public.photos
  for each row execute function private.reward_referral();

-- ── Güvenlik ve hesap ────────────────────────────────────────────────────
create or replace function public.my_blocks()
returns table (user_id uuid, display_name text, blocked_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  return query
  select b.blocked, p.display_name, b.created_at
  from public.blocks b join public.profiles p on p.id = b.blocked
  where b.blocker = me.id order by b.created_at desc;
end
$$;

create or replace function public.unblock_user(p_user uuid)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  delete from public.blocks where blocker = me.id and blocked = p_user;
end
$$;

-- Sohbetten raporlama: kişi ve (varsa) mesaj. Sohbetin medyası bekletilir.
create or replace function public.report_user(p_user uuid, p_reason public.report_reason, p_message uuid default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  if p_user is null or p_user = me.id or not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'user_unavailable';
  end if;
  insert into public.reports (reporter, target_user, message_id, reason)
  values (me.id, p_user,
          (select m.id from public.messages m where m.id = p_message and m.sender_id = p_user),
          p_reason);
end
$$;

-- Hesabı sil: tüm veriler zincirleme silinir. Raporlanmış içerik ayrıca bekletilir (moderasyon, #23).
-- Depodaki dosyalar zamanlanmış silmede temizlenir (#15). Apple ile giriş iptali istemcide (#6).
create or replace function public.delete_account()
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;
  delete from auth.users where id = uid;
end
$$;

-- ── Kare ömrü ────────────────────────────────────────────────────────────
-- Süresi dolan kareleri "expired" yapar. Dosyaların silinmesi Storage API ister (sunucu işi, #15).
create or replace function private.expire_photos()
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v int;
begin
  update public.photos set status = 'expired' where status = 'active' and expires_at <= now();
  get diagnostics v = row_count;
  return v;
end
$$;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('unposed-expire-photos', '*/5 * * * *', 'select private.expire_photos()');
  end if;
end
$$;

-- ── Yetkiler ─────────────────────────────────────────────────────────────
-- Yeni private fonksiyonlar varsayılan olarak herkese açık doğar: hepsini açıkça kapat.
revoke execute on function
  private.spend(uuid, integer, text, text), private.grant_credits(uuid, integer, text, text),
  private.config_bool(text), private.usage_today(uuid), private.active_filter(uuid),
  private.grant_purchase(uuid, text, text), private.reward_referral(), private.expire_photos()
from public, anon, authenticated;
revoke execute on function public.grant_purchase_from_store(uuid, text, text) from public, anon, authenticated;
grant execute on function
  public.my_state(), public.feed(integer, integer), public.like_photo(uuid),
  public.open_chat(uuid), public.chat_messages(uuid, integer),
  public.send_message(uuid, uuid, text, boolean), public.my_conversations(),
  public.boost_photo(), public.extend_photo(), public.set_feed_filter(text), public.set_feed_city(smallint),
  public.dev_purchase(text), public.my_blocks(), public.unblock_user(uuid),
  public.report_user(uuid, public.report_reason, uuid), public.delete_account()
to authenticated;
grant execute on function public.grant_purchase_from_store(uuid, text, text) to service_role;
