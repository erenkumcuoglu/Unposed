-- Yayın öncesi hukuk bulguları (yayın oturumu, legal/acik-celiskiler.md, 2026-12-02):
--  1) Raporlanan mesaj ve kare delil olarak korunur. Sohbet yeniden açılınca ya da hesap silinince kaybolmaz.
--  2) Kapanan sohbetlerin mesajları saklama süresi sonunda silinir (message_retention_days; değer avukattan).
--  3) Moderasyon: rapor durumu, işlem kaydı (strike), askıya alma, ban, itiraz. Fonksiyonlar yalnızca servis
--     anahtarıyla çağrılır; CMS (moderatör rolü) kendi edge function'ından çağırır ve moderatörün kimliğini geçer.
--  4) Elle il seçimi (d27, Eren 2026-12-02): yalnızca kayıtta, ev şehri boşken, bir kez. Sonradan elle değişmez.
-- Süreler app_config'te; null = süresiz bekletme (avukat değeri verene kadar hiçbir delil silinmez).

insert into public.app_config (key, value, note) values
  ('message_retention_days', 'null', 'Kapanan sohbetin mesajları kapanıştan kaç gün sonra silinir. null: silinmez. Değer avukattan gelecek'),
  ('manual_city_enabled', 'true', 'Elle il seçimi: konumdan il bulunamayan kullanıcı kayıtta bir kez seçer (d27, Eren 2026-12-02). false: kapalı'),
  ('purchase_notice', '"Krediler satın alındığı anda hesabına eklenen dijital içeriktir; cayma hakkı yoktur."',
   'Ödeme ekranındaki ön bilgilendirme satırı. Kesin metin avukattan gelecek')
on conflict (key) do nothing;

-- ── Delil ────────────────────────────────────────────────────────────────
-- Rapor anındaki içeriğin kopyası. Rapora ya da kişiye bağlı silinmez (yabancı anahtar yok); hukuki bekletme
-- süresi (legal_hold_days, raporun tarihinden) dolunca silinir.
create table private.report_evidence (
  id          bigint generated always as identity primary key,
  report_id   uuid not null,
  kind        text not null check (kind in ('photo', 'message')),
  target_user uuid not null,
  item_id     uuid not null,                 -- kare ya da mesaj kimliği
  data        jsonb not null,                -- içerik (not, duygu, mesaj metni, tarih)
  media_paths text[] not null default '{}',  -- bekletilen dosyalar
  created_at  timestamptz not null default now()
);
create index report_evidence_report on private.report_evidence (report_id);
create index report_evidence_paths on private.report_evidence using gin (media_paths);

-- Dosya bekletiliyor mu: raporlanan kare ya da delildeki dosya.
create or replace function private.media_held(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.photos ph where ph.legal_hold and p_path in (ph.path, ph.thumb_path))
      or exists (select 1 from private.report_evidence e where p_path = any (e.media_paths))
$$;

-- Bekletilen dosyanın süresi kuyruğa girdiği andan değil, bekletmenin başladığı andan sayılır.
alter table private.media_purge_queue add column held_since timestamptz;
update private.media_purge_queue set held_since = created_at where held;

-- Kuyruğa yazarken bekletmeyi kendisi denetler; çağıranın bilmesi gerekmez.
create or replace function private.enqueue_media(p_path text, p_reason text, p_held boolean)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_held boolean;
begin
  if p_path is null then
    return;
  end if;
  v_held := coalesce(p_held, false) or private.media_held(p_path);
  insert into private.media_purge_queue (path, reason, held, held_since, purge_after)
  values (p_path, p_reason, v_held, case when v_held then now() end, case when v_held then null else now() end)
  on conflict (path) do nothing;
end
$$;

-- Kuyruktaki ya da ileride kuyruğa girecek dosyayı beklet.
create or replace function private.hold_media(p_paths text[])
returns void language sql volatile security definer set search_path = '' as $$
  update private.media_purge_queue set held = true, held_since = now(), purge_after = null
  where path = any (p_paths) and not held
$$;

-- Sırası gelenler: bekletilmeyen dosya hemen; bekletilen dosya legal_hold_days dolunca (null: hiç).
create or replace function public.media_purge_batch(p_limit integer default 500)
returns table (id bigint, path text) language sql stable security definer set search_path = '' as $$
  select q.id, q.path from private.media_purge_queue q
  where (not q.held and q.purge_after <= now())
     or (q.held and private.config_int('legal_hold_days') is not null
         and q.held_since + make_interval(days => private.config_int('legal_hold_days')) <= now()
         -- Süresi dolmamış başka bir delil aynı dosyayı tutuyorsa beklemeye devam.
         and not exists (select 1 from private.report_evidence e where q.path = any (e.media_paths)))
  order by q.id limit least(greatest(p_limit, 1), 1000)
$$;

-- Delil kaydı (raporlarken çağrılır).
create or replace function private.capture_photo_evidence(p_report uuid, p_photo uuid)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  ph public.photos;
begin
  select * into ph from public.photos where id = p_photo;
  if ph.id is null then
    return;
  end if;
  insert into private.report_evidence (report_id, kind, target_user, item_id, data, media_paths)
  values (p_report, 'photo', ph.user_id, ph.id,
          to_jsonb(ph) - 'client_check' - 'like_count' - 'boosted_until', array[ph.path, ph.thumb_path]);
  perform private.hold_media(array[ph.path, ph.thumb_path]);
end
$$;

-- Sohbet raporu: raporlanan mesaj; mesaj seçilmediyse raporlanan kişinin bu sohbetteki son 20 mesajı.
create or replace function private.capture_chat_evidence(p_report uuid, p_reporter uuid, p_target uuid, p_message uuid)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  m record;
begin
  for m in
    select msg.* from public.messages msg
    join public.conversations c on c.id = msg.conversation_id
    where msg.sender_id = p_target
      and c.user_a = least(p_reporter, p_target) and c.user_b = greatest(p_reporter, p_target)
      and (p_message is null or msg.id = p_message)
    order by msg.created_at desc limit 20
  loop
    insert into private.report_evidence (report_id, kind, target_user, item_id, data, media_paths)
    values (p_report, 'message', p_target, m.id,
            jsonb_build_object('body', m.body, 'media_path', m.media_path, 'sent_at', m.created_at,
                               'conversation_id', m.conversation_id),
            case when m.media_path is null then '{}'::text[] else array[m.media_path] end);
    if m.media_path is not null then
      perform private.hold_media(array[m.media_path]);
    end if;
  end loop;
end
$$;

-- ── Raporlar: durum ──────────────────────────────────────────────────────
create type public.report_status as enum ('open', 'actioned', 'dismissed');
alter table public.reports
  add column status      public.report_status not null default 'open',
  add column resolved_at timestamptz,
  add column resolved_by uuid,               -- CMS moderatörü
  add column resolution  text;
create index reports_open on public.reports (created_at) where status = 'open';

-- Hedef hesabını silerse rapor kalır (moderasyon kuyruğunda "silinmiş hesap" olarak görünür).
alter table public.reports alter column target_user drop not null;
alter table public.reports drop constraint reports_target_user_fkey;
alter table public.reports add constraint reports_target_user_fkey
  foreign key (target_user) references public.profiles (id) on delete set null;
alter table public.reports add column target_ref text;  -- hesabın sha256 özeti; hesap silinse de raporlar eşleşir
update public.reports set target_ref = private.ref(target_user) where target_ref is null and target_user is not null;

create or replace function public.report_photo(p_photo_id uuid, p_reason public.report_reason)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_owner uuid;
  v_id uuid;
begin
  select user_id into v_owner from public.photos where id = p_photo_id;
  if v_owner is null or v_owner = me.id then
    raise exception 'photo_unavailable';
  end if;
  insert into public.reports (reporter, target_user, target_ref, photo_id, reason)
  values (me.id, v_owner, private.ref(v_owner), p_photo_id, p_reason) returning id into v_id;
  update public.photos set legal_hold = true where id = p_photo_id;
  perform private.capture_photo_evidence(v_id, p_photo_id);
end
$$;

create or replace function public.report_user(p_user uuid, p_reason public.report_reason, p_message uuid default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_msg uuid;
  v_id uuid;
begin
  if p_user is null or p_user = me.id or not exists (select 1 from public.profiles where id = p_user) then
    raise exception 'user_unavailable';
  end if;
  select m.id into v_msg from public.messages m where m.id = p_message and m.sender_id = p_user;
  insert into public.reports (reporter, target_user, target_ref, message_id, reason)
  values (me.id, p_user, private.ref(p_user), v_msg, p_reason) returning id into v_id;
  perform private.capture_chat_evidence(v_id, me.id, p_user, v_msg);
end
$$;

-- Hangi yoldan yazılırsa yazılsın rapor hedefin özetini taşır.
create or replace function private.reports_set_ref() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.target_ref := coalesce(new.target_ref, private.ref(new.target_user));
  return new;
end
$$;
create trigger reports_set_ref before insert on public.reports for each row execute function private.reports_set_ref();

-- Bu göçten önceki raporların delili (içerik hâlâ duruyorsa).
do $$
declare
  r record;
begin
  for r in select * from public.reports where target_user is not null order by created_at loop
    if r.photo_id is not null then
      perform private.capture_photo_evidence(r.id, r.photo_id);
    elsif r.reporter is not null then
      perform private.capture_chat_evidence(r.id, r.reporter, r.target_user, r.message_id);
    end if;
  end loop;
end
$$;

-- ── Sohbet yeniden açılınca eski mesajlar ────────────────────────────────
-- Eski mesajlar yeni sohbete taşınmaz; dosyaları kuyruğa girer (delildekiler bekletilir).
-- Raporlanan mesajın kopyası delilde durduğu için silme delili götürmez.
create or replace function private.clear_conversation(p_conversation uuid)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  m record;
begin
  for m in select id, media_path from public.messages
           where conversation_id = p_conversation and media_path is not null and media_queued_at is null loop
    perform private.enqueue_media(m.media_path, 'chat_expired', false);
  end loop;
  delete from public.messages where conversation_id = p_conversation;
end
$$;

do $$
declare
  v_src text;
begin
  select pg_get_functiondef(p.oid) into v_src
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'private' and p.proname = 'post_message';
  if v_src is null or position('delete from public.messages where conversation_id = cv.id;' in v_src) = 0 then
    raise exception 'post_message beklenen satırı içermiyor; göçü güncelle';
  end if;
  execute replace(v_src, 'delete from public.messages where conversation_id = cv.id;',
                         'perform private.clear_conversation(cv.id);');
end
$$;

-- ── Moderasyon işlemleri (strike kaydı) ──────────────────────────────────
create table private.moderation_actions (
  id          bigint generated always as identity primary key,
  target_user uuid references public.profiles (id) on delete set null,
  target_ref  text not null,
  report_id   uuid,
  action      text not null check (action in ('dismiss', 'remove_content', 'warn', 'suspend', 'ban', 'reinstate')),
  note        text,
  mod_id      uuid,
  mod_label   text,
  created_at  timestamptz not null default now()
);
create index moderation_actions_target on private.moderation_actions (target_ref, created_at);

-- Strike: içerik kaldırma ve uyarı. Eşik ve otomatik işlem Eren'in kararı (#23); burada yalnızca sayılır.
create or replace function private.strike_count(p_ref text)
returns integer language sql stable security definer set search_path = '' as $$
  select count(*)::int from private.moderation_actions where target_ref = p_ref and action in ('remove_content', 'warn')
$$;

create or replace function private.ban_identities(p_user uuid)
returns void language sql volatile security definer set search_path = '' as $$
  insert into private.banned_identities (identity_hash, purge_after)
  select encode(extensions.digest(i.provider || ':' || i.provider_id, 'sha256'), 'hex'),
         case when private.config_int('moderation_retention_days') is null then null
              else now() + make_interval(days => private.config_int('moderation_retention_days')) end
  from auth.identities i where i.user_id = p_user
  on conflict (identity_hash) do nothing
$$;

-- Moderatör işlemi. p_report verilirse rapor kapanır; p_user verilmezse raporun hedefi.
--   dismiss        rapor geçersiz
--   remove_content raporlanan kare yayından kalkar (delil kalır), strike
--   warn           strike
--   suspend        hesap askıya alınır, etkin kare gizlenir
--   ban            hesap banlanır, kare gizlenir, giriş kimliklerinin özeti saklanır (yeniden kayıt engeli)
--   reinstate      askı ya da ban kalkar
create or replace function public.mod_act(p_action text, p_report uuid default null, p_user uuid default null,
                                          p_note text default null, p_mod uuid default null, p_mod_label text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.reports;
  v_user uuid := p_user;
  v_ref text;
begin
  if p_report is not null then
    select * into r from public.reports where id = p_report for update;
    if r.id is null then
      raise exception 'report_not_found';
    end if;
    v_user := coalesce(v_user, r.target_user);
    v_ref := r.target_ref;
  end if;
  v_ref := coalesce(private.ref(v_user), v_ref);
  if v_ref is null then
    raise exception 'target_required';
  end if;
  if p_action not in ('dismiss', 'remove_content', 'warn', 'suspend', 'ban', 'reinstate') then
    raise exception 'invalid_action';
  end if;
  if p_action = 'dismiss' and p_report is null then
    raise exception 'report_required';
  end if;
  if p_action in ('suspend', 'ban', 'reinstate') and v_user is null then
    raise exception 'account_deleted';
  end if;

  if p_action = 'remove_content' and r.photo_id is not null then
    update public.photos set status = 'removed' where id = r.photo_id and status in ('active', 'hidden');
  elsif p_action in ('suspend', 'ban') then
    update public.profiles set status = case when p_action = 'ban' then 'banned' else 'suspended' end::public.account_status
    where id = v_user;
    update public.photos set status = 'hidden' where user_id = v_user and status = 'active';
    if p_action = 'ban' then
      perform private.ban_identities(v_user);
    end if;
  elsif p_action = 'reinstate' then
    update public.profiles set status = 'active' where id = v_user;
    delete from private.banned_identities b using auth.identities i
    where i.user_id = v_user and b.identity_hash = encode(extensions.digest(i.provider || ':' || i.provider_id, 'sha256'), 'hex');
  end if;

  insert into private.moderation_actions (target_user, target_ref, report_id, action, note, mod_id, mod_label)
  values (v_user, v_ref, p_report, p_action, left(p_note, 1000), p_mod, left(p_mod_label, 60));

  if p_report is not null and p_action <> 'reinstate' then
    update public.reports set status = case when p_action = 'dismiss' then 'dismissed' else 'actioned' end::public.report_status,
      resolved_at = now(), resolved_by = p_mod, resolution = p_action
    where id = p_report;
  end if;

  return jsonb_build_object('target_ref', v_ref, 'strikes', private.strike_count(v_ref),
    'status', (select status from public.profiles where id = v_user));
end
$$;

-- Moderasyon kuyruğu: raporlar, delil ve hedefin geçmişi. Dosya yolları döner; CMS süreli imzalı adres üretir.
create or replace function public.mod_reports(p_status public.report_status default 'open', p_limit integer default 50,
                                              p_before timestamptz default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x order by x->>'created_at' desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', r.id, 'reason', r.reason, 'status', r.status, 'created_at', r.created_at,
      'resolution', r.resolution, 'resolved_at', r.resolved_at,
      'reporter', case when rp.id is null then null else jsonb_build_object('id', rp.id, 'name', rp.display_name) end,
      'target', case when t.id is null then null
                     else jsonb_build_object('id', t.id, 'name', t.display_name, 'status', t.status) end,
      'target_ref', r.target_ref,
      'strikes', private.strike_count(r.target_ref),
      'reports_against', (select count(*) from public.reports r2 where r2.target_ref = r.target_ref),
      'evidence', (select coalesce(jsonb_agg(jsonb_build_object('kind', e.kind, 'item_id', e.item_id, 'data', e.data,
                                                                'media_paths', e.media_paths) order by e.id), '[]'::jsonb)
                   from private.report_evidence e where e.report_id = r.id)
    ) as x
    from public.reports r
    left join public.profiles rp on rp.id = r.reporter
    left join public.profiles t on t.id = r.target_user
    where r.status = p_status and (p_before is null or r.created_at < p_before)
    order by r.created_at desc
    limit least(greatest(p_limit, 1), 200)
  ) s
$$;

-- ── İtiraz ───────────────────────────────────────────────────────────────
create table private.appeals (
  id          bigint generated always as identity primary key,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  body        text not null check (char_length(body) between 1 and 1000),
  status      text not null default 'open' check (status in ('open', 'accepted', 'rejected')),
  response    text,
  created_at  timestamptz not null default now(),
  decided_at  timestamptz,
  decided_by  uuid
);
create unique index appeals_one_open on private.appeals (user_id) where status = 'open';

-- Askıya alınan ya da banlanan kullanıcı (ve içeriği kaldırılan kullanıcı) itiraz bırakabilir. Arayüz henüz yok.
create or replace function public.submit_appeal(p_body text)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid) then
    raise exception 'not_authenticated';
  end if;
  if not exists (select 1 from private.moderation_actions where target_user = uid and action <> 'dismiss') then
    raise exception 'nothing_to_appeal';
  end if;
  insert into private.appeals (user_id, body) values (uid, btrim(p_body))
  on conflict (user_id) where status = 'open' do nothing;
end
$$;

create or replace function public.mod_appeals(p_status text default 'open', p_limit integer default 50)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x order by x->>'created_at'), '[]'::jsonb) from (
    select jsonb_build_object('id', a.id, 'body', a.body, 'status', a.status, 'response', a.response,
      'created_at', a.created_at, 'user', jsonb_build_object('id', p.id, 'name', p.display_name, 'status', p.status),
      'actions', (select coalesce(jsonb_agg(jsonb_build_object('action', m.action, 'note', m.note, 'at', m.created_at)
                                            order by m.id), '[]'::jsonb)
                  from private.moderation_actions m where m.target_user = a.user_id)) as x
    from private.appeals a join public.profiles p on p.id = a.user_id
    where a.status = p_status order by a.created_at limit least(greatest(p_limit, 1), 200)
  ) s
$$;

-- Kabul edilen itiraz hesabı yeniden açmaz; gerekiyorsa moderatör ayrıca reinstate yapar.
create or replace function public.mod_decide_appeal(p_appeal bigint, p_accept boolean, p_response text default null,
                                                    p_mod uuid default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  update private.appeals set status = case when p_accept then 'accepted' else 'rejected' end,
    response = left(p_response, 1000), decided_at = now(), decided_by = p_mod
  where id = p_appeal and status = 'open';
  if not found then
    raise exception 'appeal_not_found';
  end if;
end
$$;

-- ── Saklama süreleri (zamanlanmış iş) ────────────────────────────────────
create or replace function private.expire_photos()
returns integer language plpgsql volatile security definer set search_path = '' as $$
declare
  v int;
  r record;
  v_hold int := private.config_int('legal_hold_days');
  v_msg int := private.config_int('message_retention_days');
begin
  update public.photos set status = 'expired' where status = 'active' and expires_at <= now();
  get diagnostics v = row_count;

  -- Yayından kalkmış karelerin dosyaları (bekletme enqueue_media içinde denetlenir).
  for r in select id, path, thumb_path from public.photos
           where status <> 'active' and expires_at <= now() and media_queued_at is null loop
    perform private.enqueue_media(r.path, 'photo_expired', false);
    perform private.enqueue_media(r.thumb_path, 'photo_expired', false);
    update public.photos set media_queued_at = now() where id = r.id;
  end loop;

  -- Kapanan sohbetlerin fotoğrafları.
  for r in select m.id, m.media_path
           from public.messages m join public.conversations c on c.id = m.conversation_id
           where m.media_path is not null and m.media_queued_at is null and c.expires_at <= now() loop
    perform private.enqueue_media(r.media_path, 'chat_expired', false);
    update public.messages set media_queued_at = now() where id = r.id;
  end loop;

  -- Kapanan sohbetlerin mesajları, saklama süresi dolunca (dosyaları yukarıda kuyruğa girmiş olur).
  if v_msg is not null then
    delete from public.messages m using public.conversations c
    where c.id = m.conversation_id and c.expires_at <= now() - make_interval(days => v_msg)
      and (m.media_path is null or m.media_queued_at is not null);
  end if;

  -- Hukuki bekletme süresi dolan delil (raporun tarihinden).
  if v_hold is not null then
    delete from private.report_evidence where created_at <= now() - make_interval(days => v_hold);
    update public.photos set legal_hold = false
    where legal_hold and not exists (select 1 from public.reports rp
                                     where rp.photo_id = photos.id and rp.created_at > now() - make_interval(days => v_hold));
  end if;

  -- Saklama süresi dolan moderasyon kayıtları
  delete from private.moderation_archive where purge_after is not null and purge_after <= now();
  delete from private.banned_identities where purge_after is not null and purge_after <= now();
  return v;
end
$$;

-- ── Hesap silme ──────────────────────────────────────────────────────────
-- Önceki sürüme ek: dosya bekletmesi enqueue_media'da; banlı hesabın kimlik özeti ban anında yazılmış olur.
-- Delil ve moderasyon işlemleri kişiye yabancı anahtarla bağlı olmadığından hesapla silinmez.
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
              else r.target_ref end,
         r.photo_id is not null, r.message_id is not null, v_until
  from public.reports r where uid in (r.target_user, r.reporter);

  if p.status = 'banned' then
    perform private.ban_identities(uid);
  end if;

  for o in select so.name from storage.objects so
           where so.bucket_id = 'photos' and so.name like uid::text || '/%' loop
    perform private.enqueue_media(o.name, 'account_deleted', false);
  end loop;

  delete from auth.users where id = uid;
end
$$;

-- ── Elle il seçimi (d27) ─────────────────────────────────────────────────
alter table public.profiles add column home_city_manual boolean not null default false;

-- Konum izni olmayan, konumu alınamayan ya da hizmet alanı dışında kalan kullanıcı ilini bir kez seçer (kayıtta).
-- İli zaten kayıtlıysa değiştirilemez. İmza Android oturumuyla eşlendi (2026-12-02).
create or replace function public.set_home_city(p_city_id integer)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  if not private.config_bool('manual_city_enabled') then
    raise exception 'manual_city_disabled';
  end if;
  if me.home_city_id is not null then
    raise exception 'home_city_locked';
  end if;
  if not exists (select 1 from public.cities where id = p_city_id) then
    raise exception 'invalid_city';
  end if;
  update public.profiles set home_city_id = p_city_id, home_city_manual = true,
    feed_city_id = coalesce(feed_city_id, p_city_id)
  where id = me.id;
  return public.my_state();
end
$$;

-- ── Yetkiler ─────────────────────────────────────────────────────────────
revoke execute on function
  private.media_held(text), private.hold_media(text[]), private.capture_photo_evidence(uuid, uuid),
  private.capture_chat_evidence(uuid, uuid, uuid, uuid), private.clear_conversation(uuid),
  private.strike_count(text), private.ban_identities(uuid)
from public, anon, authenticated;
revoke execute on function
  public.mod_act(text, uuid, uuid, text, uuid, text), public.mod_reports(public.report_status, integer, timestamptz),
  public.mod_appeals(text, integer), public.mod_decide_appeal(bigint, boolean, text, uuid)
from public, anon, authenticated;
grant execute on function
  public.mod_act(text, uuid, uuid, text, uuid, text), public.mod_reports(public.report_status, integer, timestamptz),
  public.mod_appeals(text, integer), public.mod_decide_appeal(bigint, boolean, text, uuid)
to service_role;
revoke execute on function public.submit_appeal(text), public.set_home_city(integer) from public, anon;
grant execute on function public.submit_appeal(text), public.set_home_city(integer) to authenticated;
