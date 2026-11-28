-- Kare silme, karede duygu ve kısa not (Eren, 2026-11-28).
-- Silinen ya da süresi dolan karesi olan kullanıcı yeni kişilerle etkileşemez (beğeni, eşleşmeden mesaj);
-- açık sohbetleri sürer.

-- ── Duygu ve not ─────────────────────────────────────────────────────────
-- Duygu sabit bir listeden (uygulama ile aynı); not en fazla 140 karakter, kare başına bir kez yazılır.
alter table public.photos
  add column mood text check (mood in ('iyi', 'sakin', 'uykulu', 'heyecanli', 'dusunceli', 'huzunlu', 'flortoz', 'eriyor')),
  add column note text check (char_length(note) between 1 and 140),
  add column caption_set_at timestamptz;

create or replace function public.set_photo_caption(p_mood text default null, p_note text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  ph public.photos;
  v_note text := nullif(btrim(regexp_replace(coalesce(p_note, ''), '\s+', ' ', 'g')), '');
begin
  select * into ph from private.active_photo_of(me.id);
  if ph.id is null then
    raise exception 'need_photo';
  end if;
  if ph.caption_set_at is not null then
    raise exception 'caption_locked';
  end if;
  if v_note is not null and char_length(v_note) > 140 then
    raise exception 'note_too_long';
  end if;
  if p_mood is null and v_note is null then
    return public.my_state();
  end if;
  update public.photos set mood = p_mood, note = v_note, caption_set_at = now() where id = ph.id;
  return public.my_state();
end
$$;

-- ── Kare silme ───────────────────────────────────────────────────────────
-- Kare akıştan hemen kalkar. Raporlanan kare (legal_hold) moderasyon için saklanır; dosyalar #15'teki işle silinir.
create or replace function public.delete_photo()
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  update public.photos set status = 'expired', expires_at = least(expires_at, now()), boosted_until = null
  where user_id = me.id and status = 'active';
  return public.my_state();
end
$$;

-- Karesi olmayan yeni kişiyle eşleşmeden mesaj başlatamaz (Eren: silen kullanıcı yeni kişilerle etkileşemez).
-- Bu, #27'deki "aktif kare şart" önerisiyle aynı yöndedir.
update public.app_config set value = 'true',
  note = 'Eşleşmeden mesaj için aktif kare şart (Eren 2026-11-28: karesi olmayan yeni kişilerle etkileşemez)'
where key = 'paid_requires_photo';

-- ── Durum ve akış: duygu ve not ──────────────────────────────────────────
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
      'boosted_until', ph.boosted_until,
      'mood', ph.mood, 'note', ph.note, 'caption_locked', ph.caption_set_at is not null) end,
    'balance', coalesce((select balance from public.wallets where user_id = uid), 0),
    'free_messages_left', greatest(coalesce(private.config_int('free_messages_per_day'), 5) - coalesce(u.free_messages_used, 0), 0),
    'free_city_change_left', not coalesce(u.free_city_change_used, false),
    'filter', case when f.user_id is null then null else jsonb_build_object('gender', f.value ->> 'gender', 'until', f.until) end,
    'unread', (select count(*) from public.conversations c
               where uid in (c.user_a, c.user_b) and c.expires_at > now()
                 and c.last_message_at is not null
                 and not private.is_blocked(c.user_a, c.user_b)
                 and exists (select 1 from public.messages m where m.conversation_id = c.id and m.sender_id <> uid
                             and m.created_at > coalesce(case when c.user_a = uid then c.read_a else c.read_b end, '-infinity'))),
    'config', (select jsonb_object_agg(key, value) from public.app_config where key <> 'dev_purchases')
              || jsonb_build_object('dev_purchases', private.config_bool('dev_purchases'))
  );
end
$$;

drop function public.feed(integer, integer);
create function public.feed(p_limit integer default 90, p_offset integer default 0)
returns table (
  photo_id uuid, user_id uuid, display_name text, age integer, city_name text,
  like_count integer, liked_by_me boolean, is_mine boolean, is_match boolean, boosted boolean,
  created_at timestamptz, expires_at timestamptz, path text, thumb_path text, mood text, note text)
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
         exists (select 1 from public.conversations cv
                 where cv.user_a = least(me.id, ph.user_id) and cv.user_b = greatest(me.id, ph.user_id)
                   and cv.expires_at > now()),
         coalesce(ph.boosted_until > now(), false),
         ph.created_at, ph.expires_at, ph.path, ph.thumb_path, ph.mood, ph.note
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

grant execute on function public.feed(integer, integer), public.set_photo_caption(text, text), public.delete_photo()
  to authenticated;
