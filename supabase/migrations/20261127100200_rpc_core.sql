-- İlk dikey dilimin sunucu mantığı: kayıt, konumdan şehir, kare oluşturma, akış, beğeni ve eşleşme,
-- engelleme ve raporlama. Hepsi security definer, search_path boş, tam nitelikli adlar.
-- Hatalar istemciye kısa İngilizce kodlarla döner (ör. 'underage'); Türkçe metin istemcide.

-- ── Yardımcılar (private) ────────────────────────────────────────────────
create or replace function private.config_int(p_key text)
returns integer language sql stable security definer set search_path = '' as $$
  select (value #>> '{}')::integer from public.app_config where key = p_key
$$;

create or replace function private.istanbul_today()
returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'Europe/Istanbul')::date
$$;

-- Çağıranın etkin profili; yoksa ya da askıdaysa hata.
create or replace function private.require_profile()
returns public.profiles language plpgsql stable security definer set search_path = '' as $$
declare
  v public.profiles;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  select * into v from public.profiles where id = auth.uid();
  if not found then
    raise exception 'no_profile';
  end if;
  if v.status <> 'active' then
    raise exception 'account_inactive';
  end if;
  return v;
end
$$;

-- İki kullanıcı arasında herhangi bir yönde engel var mı?
create or replace function private.is_blocked(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.blocks
                 where (blocker = a and blocked = b) or (blocker = b and blocked = a))
$$;

-- Türkçe harfleri sadeleştirip küçük harfe çevirir: 'İstanbul' → 'istanbul', 'Şanlıurfa' → 'sanliurfa'.
create or replace function private.norm_city(p text)
returns text language sql immutable set search_path = '' as $$
  select lower(translate(trim(coalesce(p, '')), 'İIıŞşĞğÜüÖöÇçÂâÎîÛû', 'iiissgguuoocciaiiuu'))
$$;

create or replace function private.km_between(lat1 double precision, lon1 double precision,
                                              lat2 double precision, lon2 double precision)
returns double precision language sql immutable set search_path = '' as $$
  select 6371 * 2 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lon2 - lon1) / 2), 2)))
$$;

create or replace function private.new_invite_code()
returns text language plpgsql volatile security definer set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; -- karışan 0/O, 1/I yok
  code text;
begin
  loop
    code := '';
    for i in 1..6 loop
      code := code || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.profiles where invite_code = code);
  end loop;
  return code;
end
$$;

-- Etkin karesi var mı (beğenmek için şart: "Beğenmek için önce bir kare paylaş.")
create or replace function private.active_photo_of(p_user uuid)
returns public.photos language sql stable security definer set search_path = '' as $$
  select * from public.photos
  where user_id = p_user and status = 'active' and expires_at > now()
  limit 1
$$;

-- ── Uygulama durumu ──────────────────────────────────────────────────────
-- Açılışta tek çağrı: profil, etkin kare, bakiye, ayarlar. Profil yoksa profile = null (kayıt ekranı).
create or replace function public.my_state()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  p public.profiles;
  ph public.photos;
begin
  -- Oturum geçerli ama hesap silinmişse (ör. silme ya da yerel sıfırlama) istemci çıkış yapar.
  if uid is null or not exists (select 1 from auth.users where id = uid) then
    raise exception 'not_authenticated';
  end if;
  select * into p from public.profiles where id = uid;
  select * into ph from private.active_photo_of(uid);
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
      'like_count', ph.like_count, 'boosted', coalesce(ph.boosted_until > now(), false)) end,
    'balance', coalesce((select balance from public.wallets where user_id = uid), 0),
    'config', (select jsonb_object_agg(key, value) from public.app_config)
  );
end
$$;

-- ── Kayıt ────────────────────────────────────────────────────────────────
create or replace function public.complete_onboarding(
  p_name text, p_birth_year integer, p_gender public.gender, p_invite_code text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_code text := upper(btrim(coalesce(p_invite_code, '')));
  v_referrer uuid;
  v_year int := extract(year from private.istanbul_today())::int;
begin
  if uid is null then
    raise exception 'not_authenticated';
  end if;
  if exists (select 1 from public.profiles where id = uid) then
    raise exception 'already_onboarded';
  end if;
  if char_length(v_name) not between 1 and 34 then
    raise exception 'invalid_name';
  end if;
  if p_birth_year is null or p_birth_year <= 1920 or p_birth_year > v_year then
    raise exception 'invalid_birth_year';
  end if;
  -- 18+ beyanla; doğum yılı üzerinden (prototipteki kuralla aynı).
  if v_year - p_birth_year < 18 then
    raise exception 'underage';
  end if;
  if p_gender is null then
    raise exception 'invalid_gender';
  end if;
  if v_code <> '' then
    select id into v_referrer from public.profiles where invite_code = v_code;
    if v_referrer is null then
      raise exception 'invalid_invite';
    end if;
  end if;

  insert into public.profiles (id, display_name, birth_year, gender, invite_code)
  values (uid, v_name, p_birth_year, p_gender, private.new_invite_code());
  insert into public.wallets (user_id) values (uid);
  if v_referrer is not null then
    -- Ödül davetli ilk karesini paylaşınca yazılır (iş kaydı #22).
    insert into public.referrals (referee, referrer, code) values (uid, v_referrer, v_code);
  end if;
  return public.my_state();
end
$$;

-- ── Konumdan şehir ───────────────────────────────────────────────────────
-- İstemci yaklaşık konumu ve cihazın bulduğu il adını gönderir. Ham koordinat saklanmaz; yalnızca il kimliği.
-- Önce ad eşleşmesi (il merkezine makul uzaklıkta olmalı), yoksa en yakın il merkezi.
create or replace function public.set_location(p_lat double precision, p_lon double precision, p_area text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_lat double precision := round(p_lat::numeric, 2);
  v_lon double precision := round(p_lon::numeric, 2);
  v_max double precision := coalesce(private.config_int('city_max_distance_km'), 250);
  v_city public.cities;
begin
  if p_lat is null or p_lon is null or p_lat not between -90 and 90 or p_lon not between -180 and 180 then
    raise exception 'invalid_location';
  end if;
  select * into v_city from public.cities c
  where private.norm_city(c.name) = private.norm_city(p_area)
    and private.km_between(v_lat, v_lon, c.lat, c.lon) <= v_max;
  if v_city.id is null then
    select * into v_city from public.cities c
    order by private.km_between(v_lat, v_lon, c.lat, c.lon) limit 1;
    if private.km_between(v_lat, v_lon, v_city.lat, v_city.lon) > v_max then
      raise exception 'outside_service_area';
    end if;
  end if;

  update public.profiles set
    home_city_id = v_city.id,
    -- Akış kendi şehrine bakıyorduysa yeni şehri izler; başka şehre bakıyorsa dokunulmaz.
    feed_city_id = case when feed_city_id is null or feed_city_id = me.home_city_id then v_city.id else feed_city_id end
  where id = me.id;
  -- Şehir değişince etkin kare yeni şehrin akışına taşınır (Eren 2026-11-27).
  update public.photos set city_id = v_city.id
  where user_id = me.id and status = 'active' and city_id <> v_city.id;

  return public.my_state();
end
$$;

-- ── Kare ─────────────────────────────────────────────────────────────────
-- İstemci iki dosyayı kendi klasörüne yükler ({uid}/{photo_id}.jpg ve _t.jpg), sonra bunu çağırır.
-- Yollar sunucuda kurulur; istemci yol göndermez. Yeni kare eskisinin yerini alır.
create or replace function public.create_photo(p_photo_id uuid, p_client_check jsonb default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_path text := me.id::text || '/' || p_photo_id::text || '.jpg';
  v_thumb text := me.id::text || '/' || p_photo_id::text || '_t.jpg';
  v_hours int := coalesce(private.config_int('photo_lifetime_hours'), 24);
begin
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
  where user_id = me.id and status = 'active';

  insert into public.photos (id, user_id, city_id, path, thumb_path, expires_at, client_check)
  values (p_photo_id, me.id, me.home_city_id, v_path, v_thumb, now() + make_interval(hours => v_hours), p_client_check);

  return public.my_state();
end
$$;

-- ── Akış ─────────────────────────────────────────────────────────────────
-- Kullanıcının akış şehrindeki etkin kareler. Sıra: kendi karesi, öne çıkarılanlar, beğeni sayısı, yenilik.
-- Not: tahlildeki tazelik formülü ((beğeni+1)/(yaş+2)^1,5) ürün kararı bekliyor; şimdilik karar kaydındaki "beğeni sıralı".
create or replace function public.feed(p_limit integer default 90, p_offset integer default 0)
returns table (
  photo_id uuid, user_id uuid, display_name text, age integer, city_name text,
  like_count integer, liked_by_me boolean, is_mine boolean, is_match boolean, boosted boolean,
  created_at timestamptz, expires_at timestamptz, path text, thumb_path text)
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_year int := extract(year from private.istanbul_today())::int;
begin
  return query
  select ph.id, ph.user_id, pr.display_name, v_year - pr.birth_year, c.name,
         ph.like_count,
         exists (select 1 from public.likes l where l.from_user = me.id and l.photo_id = ph.id),
         ph.user_id = me.id,
         exists (select 1 from public.conversations cv
                 where cv.user_a = least(me.id, ph.user_id) and cv.user_b = greatest(me.id, ph.user_id)
                   and cv.origin = 'match'),
         coalesce(ph.boosted_until > now(), false),
         ph.created_at, ph.expires_at, ph.path, ph.thumb_path
  from public.photos ph
  join public.profiles pr on pr.id = ph.user_id
  join public.cities c on c.id = ph.city_id
  where ph.status = 'active'
    and ph.expires_at > now()
    and pr.status = 'active'
    and (ph.user_id = me.id or ph.city_id = me.feed_city_id)
    and not private.is_blocked(me.id, ph.user_id)
  order by (ph.user_id = me.id) desc,
           coalesce(ph.boosted_until > now(), false) desc,
           ph.like_count desc,
           ph.created_at desc
  limit least(greatest(p_limit, 1), 200) offset greatest(p_offset, 0);
end
$$;

-- Erişim sayıları için: akışta görülen ve tam ekranda açılan kareler.
create or replace function public.record_views(p_photo_ids uuid[], p_opened boolean default false)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  insert into public.photo_views (photo_id, viewer_id, opened)
  select ph.id, me.id, p_opened
  from public.photos ph
  where ph.id = any (p_photo_ids) and ph.user_id <> me.id and ph.status = 'active'
  on conflict (photo_id, viewer_id) do update set opened = public.photo_views.opened or excluded.opened;
end
$$;

-- ── Beğeni ve eşleşme ────────────────────────────────────────────────────
-- Karşılıklı beğeni: karşı taraf çağıranın herhangi bir karesini beğenmişse eşleşme (sohbet) açılır.
-- Açık ürün sorusu: karşılıklılık için zaman penceresi (tahlil §2.10). Şimdilik pencere yok.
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
      where public.conversations.origin <> 'match'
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

create or replace function public.unlike_photo(p_photo_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_deleted int;
  v_count int;
begin
  delete from public.likes where from_user = me.id and photo_id = p_photo_id;
  get diagnostics v_deleted = row_count;
  if v_deleted > 0 then
    update public.photos set like_count = greatest(like_count - 1, 0) where id = p_photo_id
    returning like_count into v_count;
  else
    select like_count into v_count from public.photos where id = p_photo_id;
  end if;
  -- Eşleşme açıldıysa kapanmaz.
  return jsonb_build_object('liked', false, 'like_count', coalesce(v_count, 0), 'matched', false);
end
$$;

-- Erişim ekranı: kendi etkin karemin sayıları ve beni beğenip henüz eşleşmediğim kişiler.
create or replace function public.my_reach()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  ph public.photos;
  v_year int := extract(year from private.istanbul_today())::int;
begin
  select * into ph from private.active_photo_of(me.id);
  return jsonb_build_object(
    'photo', case when ph.id is null then null else jsonb_build_object(
      'id', ph.id, 'thumb_path', ph.thumb_path, 'path', ph.path, 'expires_at', ph.expires_at,
      'seen', (select count(*) from public.photo_views v where v.photo_id = ph.id),
      'opened', (select count(*) from public.photo_views v where v.photo_id = ph.id and v.opened),
      'likes', ph.like_count) end,
    'likers', coalesce((
      select jsonb_agg(x order by x->>'liked_at' desc) from (
        select jsonb_build_object(
          'user_id', pr.id, 'display_name', pr.display_name, 'age', v_year - pr.birth_year,
          'liked_at', max(l.created_at),
          'photo', (select jsonb_build_object('id', a.id, 'path', a.path, 'thumb_path', a.thumb_path,
                                              'expires_at', a.expires_at, 'like_count', a.like_count,
                                              'city_name', (select name from public.cities where id = a.city_id))
                    from private.active_photo_of(pr.id) a)) as x
        from public.likes l
        join public.profiles pr on pr.id = l.from_user
        where l.to_user = me.id and pr.status = 'active'
          and not private.is_blocked(me.id, pr.id)
          and not exists (select 1 from public.conversations c
                          where c.user_a = least(me.id, pr.id) and c.user_b = greatest(me.id, pr.id)
                            and c.origin = 'match')
        group by pr.id
      ) s), '[]'::jsonb)
  );
end
$$;

-- ── Engelle ve raporla ───────────────────────────────────────────────────
create or replace function public.block_user(p_user uuid)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  if p_user = me.id then
    raise exception 'own_user';
  end if;
  insert into public.blocks (blocker, blocked) values (me.id, p_user) on conflict do nothing;
end
$$;

-- Eşik, kuyruk ve otomatik gizleme iş kaydı #23'te.
create or replace function public.report_photo(p_photo_id uuid, p_reason public.report_reason)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_owner uuid;
begin
  select user_id into v_owner from public.photos where id = p_photo_id;
  if v_owner is null or v_owner = me.id then
    raise exception 'photo_unavailable';
  end if;
  insert into public.reports (reporter, target_user, photo_id, reason) values (me.id, v_owner, p_photo_id, p_reason);
  -- Raporlanan kare zamanlanmış silmeden korunur.
  update public.photos set legal_hold = true where id = p_photo_id;
end
$$;

-- ── Yetkiler ─────────────────────────────────────────────────────────────
revoke execute on all functions in schema public from public, anon;
revoke execute on all functions in schema private from public, anon, authenticated;
grant usage on schema private to authenticated;  -- RLS ve depo politikaları private yardımcılarını çağırır
grant execute on function
  public.my_state(), public.complete_onboarding(text, integer, public.gender, text),
  public.set_location(double precision, double precision, text),
  public.create_photo(uuid, jsonb), public.feed(integer, integer), public.record_views(uuid[], boolean),
  public.like_photo(uuid), public.unlike_photo(uuid), public.my_reach(),
  public.block_user(uuid), public.report_photo(uuid, public.report_reason)
to authenticated;
alter default privileges in schema public revoke execute on functions from public, anon;
