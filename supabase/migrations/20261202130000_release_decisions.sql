-- Eren'in yayın kararları (yayın oturumu, 2026-12-02):
--  1) d28: kayıtta tam doğum tarihi; sunucu tam yaşı hesaplar, 18'ini doldurmayan kayıt olamaz. Profilde yalnız yaş.
--  2) Raporlanan içerik 5 gün (legal_hold_days = 5). Moderasyon işlem kaydı kalıcı; işlem yapılan herkesin giriş kimliği
--     özeti tutulur, aynı Apple/Google kimliğiyle dönen kullanıcının geçmişi moderatöre görünür.
--  3) Strike: 5 uyarıda hesap kapanır ama otomatik değil; sunucu işaretler, moderatör mod_act ile kapatır.
--  4) İade: iade edilen kredi kadar düşülür (eksiye inmez); aynı kullanıcının ikinci iadesinde hesap askıya alınır,
--     moderatör kuyruğuna (mod_flagged) düşer.
--  5) mod_act'e isteğe bağlı "krediyi sıfırla" (deftere 'moderation' nedeniyle yazılır). Varsayılan kapalı.
--  6) Web formları (KVKK başvurusu, hesap silme talebi, moderasyon itirazı): istemciye kapalı tablo, web-form edge function,
--     CMS için servis anahtarlı okuma. IP saklanmaz.

insert into public.app_config (key, value, note) values
  ('strike_limit', '5', 'Bu kadar strike (içerik kaldırma ve uyarı) olan hesap moderatöre işaretlenir; kapatma moderatörün kararı')
on conflict (key) do nothing;
update public.app_config set value = '5',
  note = 'Raporlanan içerik (delil ve dosyası) raporun tarihinden itibaren kaç gün tutulur (Eren 2026-12-02: 5)'
where key = 'legal_hold_days';
update public.app_config set
  note = 'Silinen hesabın kişiden ayrıştırılmış rapor özeti ve ban özeti kaç gün saklanır. null: süresiz (Eren: moderasyon kaydı kalıcı)'
where key = 'moderation_retention_days';

-- ── 1) Doğum tarihi ve tam yaş ───────────────────────────────────────────
alter table public.profiles add column birth_date date;

-- Tam yaş (İstanbul günü). Doğum tarihi olmayan eski profillerde (ve personalarda) yıl farkı.
create or replace function private.age_of(p_date date, p_year integer)
returns integer language sql stable set search_path = '' as $$
  select case when p_date is not null
              then extract(year from age(private.istanbul_today()::timestamp, p_date::timestamp))::int
              else extract(year from private.istanbul_today())::int - p_year end
$$;
grant execute on function private.age_of(date, integer) to authenticated, service_role;

-- Yaşı yıl farkıyla hesaplayan bütün fonksiyonlar tam yaşa geçer (persona masası hariç: kapalı konu, personalarda tarih yok).
do $$
declare
  f record;
  v_src text;
  v_new text;
begin
  for f in
    select p.oid, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and p.prokind = 'f'
      and p.proname not like 'persona%' and p.proname not in ('complete_onboarding', 'age_of')
      and p.prosrc ~ '- *[a-z_]+\.birth_year'
  loop
    v_src := pg_get_functiondef(f.oid);
    v_new := regexp_replace(v_src, 'extract\(year from private\.istanbul_today\(\)\)::int - ([a-z_]+)\.birth_year',
                            'private.age_of(\1.birth_date, \1.birth_year)', 'g');
    v_new := regexp_replace(v_new, 'v_year - ([a-z_]+)\.birth_year', 'private.age_of(\1.birth_date, \1.birth_year)', 'g');
    if v_new = v_src then
      raise exception 'yaş ifadesi tanınmadı: %', f.proname;
    end if;
    execute v_new;
  end loop;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname in ('public', 'private') and p.proname not like 'persona%'
               and p.proname not in ('complete_onboarding', 'age_of') and p.prosrc ~ '- *[a-z_]+\.birth_year') then
    raise exception 'yıl farkıyla yaş hesaplayan fonksiyon kaldı';
  end if;
end
$$;

drop function public.complete_onboarding(text, integer, public.gender, text);
create function public.complete_onboarding(
  p_name text, p_birth_date date, p_gender public.gender, p_invite_code text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  v_name text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
  v_code text := upper(btrim(coalesce(p_invite_code, '')));
  v_referrer uuid;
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
  if p_birth_date is null or p_birth_date < date '1920-01-01' or p_birth_date > private.istanbul_today() then
    raise exception 'invalid_birth_date';
  end if;
  -- 18+ beyanla (kimlik doğrulaması yok); tam yaş, İstanbul günü (d28).
  if private.age_of(p_birth_date, null) < 18 then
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

  insert into public.profiles (id, display_name, birth_year, birth_date, gender, invite_code)
  values (uid, v_name, extract(year from p_birth_date)::int, p_birth_date, p_gender, private.new_invite_code());
  insert into public.wallets (user_id) values (uid);
  if v_referrer is not null then
    insert into public.referrals (referee, referrer, code) values (uid, v_referrer, v_code);
  end if;
  return public.my_state();
end
$$;
revoke execute on function public.complete_onboarding(text, date, public.gender, text) from public, anon;
grant execute on function public.complete_onboarding(text, date, public.gender, text) to authenticated;

-- ── 2) Kalıcı moderasyon geçmişi: kimlik özetleri ────────────────────────
-- Hakkında moderasyon işlemi yapılan her hesabın giriş kimliği özeti. Hesap silinip aynı Apple/Google hesabıyla
-- yeniden açılırsa geçmişi bu özet üzerinden bulunur. Süresiz (Eren 2026-12-02).
create table private.moderation_identities (
  identity_hash text not null,
  target_ref    text not null,
  first_seen    timestamptz not null default now(),
  primary key (identity_hash, target_ref)
);
create index moderation_identities_ref on private.moderation_identities (target_ref);

create or replace function private.identity_hash(p_provider text, p_provider_id text)
returns text language sql immutable set search_path = '' as $$
  select encode(extensions.digest(p_provider || ':' || p_provider_id, 'sha256'), 'hex')
$$;

create or replace function private.record_identities(p_user uuid)
returns void language sql volatile security definer set search_path = '' as $$
  insert into private.moderation_identities (identity_hash, target_ref)
  select private.identity_hash(i.provider, i.provider_id), private.ref(p_user)
  from auth.identities i where i.user_id = p_user and p_user is not null
  on conflict do nothing
$$;

-- Bir hesabın (ya da silinmiş hesabın özetinin) aynı giriş kimliğini paylaşan bütün özetleri.
create or replace function private.related_refs(p_ref text, p_user uuid)
returns text[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(distinct r), '{}') from (
    select p_ref as r where p_ref is not null
    union select private.ref(p_user) where p_user is not null
    union select m2.target_ref from private.moderation_identities m1
          join private.moderation_identities m2 using (identity_hash) where m1.target_ref = p_ref
    union select m.target_ref from auth.identities i
          join private.moderation_identities m on m.identity_hash = private.identity_hash(i.provider, i.provider_id)
          where i.user_id = p_user
  ) s
$$;

create or replace function private.strikes_of(p_refs text[])
returns integer language sql stable security definer set search_path = '' as $$
  select count(*)::int from private.moderation_actions where target_ref = any (p_refs) and action in ('remove_content', 'warn')
$$;

create or replace function private.history_of(p_refs text[])
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('action', m.action, 'note', m.note, 'at', m.created_at, 'by', m.mod_label,
                                               'earlier_account', m.target_user is null) order by m.id), '[]'::jsonb)
  from private.moderation_actions m where m.target_ref = any (p_refs)
$$;

-- Mevcut işlemlerin kimliklerini kaydet (hesap hâlâ duruyorsa).
do $$
begin
  perform private.record_identities(target_user) from (select distinct target_user from private.moderation_actions
                                                       where target_user is not null) s;
end
$$;

-- ── 4) İade ──────────────────────────────────────────────────────────────
create table private.store_refunds (
  transaction_id text primary key,
  user_id        uuid not null,
  credits_taken  integer not null,
  created_at     timestamptz not null default now()
);
create index store_refunds_user on private.store_refunds (user_id);

-- RevenueCat web kancası (CANCELLATION) çağırır. İade edilen satın almanın kredisi kadar düşülür, bakiye eksiye inmez.
-- Aynı kullanıcının ikinci iadesinde hesap askıya alınır ve moderatör kuyruğuna (mod_flagged) düşer.
create or replace function public.revoke_purchase_from_store(p_user uuid, p_transaction text)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_amount int;
  v_balance int;
  v_take int;
  v_count int;
  v_suspended boolean := false;
begin
  if p_user is null or coalesce(btrim(p_transaction), '') = '' then
    raise exception 'invalid_transaction';
  end if;
  if exists (select 1 from private.store_refunds where transaction_id = p_transaction) then
    return jsonb_build_object('status', 'duplicate');
  end if;
  select delta into v_amount from public.credit_ledger
  where reason = 'purchase' and ref_id = p_transaction and user_id = p_user;
  if v_amount is null then
    return jsonb_build_object('status', 'unknown_purchase');  -- hesap silinmiş ya da başka kullanıcı: yalnız kayıt
  end if;
  select balance into v_balance from public.wallets where user_id = p_user for update;
  v_take := least(v_amount, coalesce(v_balance, 0));
  if v_take > 0 then
    update public.wallets set balance = balance - v_take, updated_at = now() where user_id = p_user;
    insert into public.credit_ledger (user_id, delta, reason, ref_id) values (p_user, -v_take, 'refund', p_transaction);
  end if;
  insert into private.store_refunds (transaction_id, user_id, credits_taken) values (p_transaction, p_user, v_take);

  select count(*) into v_count from private.store_refunds where user_id = p_user;
  if v_count >= 2 and exists (select 1 from public.profiles where id = p_user and status = 'active') then
    update public.profiles set status = 'suspended' where id = p_user;
    update public.photos set status = 'hidden' where user_id = p_user and status = 'active';
    insert into private.moderation_actions (target_user, target_ref, action, note, mod_label)
    values (p_user, private.ref(p_user), 'suspend', 'İkinci iade: hesap otomatik askıya alındı, moderatör incelemeli', 'sistem');
    perform private.record_identities(p_user);
    v_suspended := true;
  end if;
  return jsonb_build_object('status', 'refunded', 'credits_taken', v_take, 'refund_count', v_count, 'suspended', v_suspended);
end
$$;

-- ── 3, 5) Moderatör işlemi: kimlik kaydı, strike işareti, isteğe bağlı kredi sıfırlama ─────────
drop function public.mod_act(text, uuid, uuid, text, uuid, text);
create function public.mod_act(p_action text, p_report uuid default null, p_user uuid default null,
                               p_note text default null, p_mod uuid default null, p_mod_label text default null,
                               p_reset_credits boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  r public.reports;
  v_user uuid := p_user;
  v_ref text;
  v_refs text[];
  v_action bigint;
  v_balance int;
  v_strikes int;
  v_limit int := coalesce(private.config_int('strike_limit'), 5);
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
  if (p_action in ('suspend', 'ban', 'reinstate') or p_reset_credits) and v_user is null then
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
    where i.user_id = v_user and b.identity_hash = private.identity_hash(i.provider, i.provider_id);
  end if;

  insert into private.moderation_actions (target_user, target_ref, report_id, action, note, mod_id, mod_label)
  values (v_user, v_ref, p_report, p_action, left(p_note, 1000), p_mod, left(p_mod_label, 60))
  returning id into v_action;
  if p_action <> 'dismiss' then
    perform private.record_identities(v_user);
  end if;

  -- İhlalde kalan kredi (Eren 2026-12-02; varsayılan yayın oturumundan gelecek).
  if p_reset_credits then
    select balance into v_balance from public.wallets where user_id = v_user for update;
    if coalesce(v_balance, 0) > 0 then
      update public.wallets set balance = 0, updated_at = now() where user_id = v_user;
      insert into public.credit_ledger (user_id, delta, reason, ref_id) values (v_user, -v_balance, 'moderation', 'mod-' || v_action);
    end if;
  end if;

  if p_report is not null and p_action <> 'reinstate' then
    update public.reports set status = case when p_action = 'dismiss' then 'dismissed' else 'actioned' end::public.report_status,
      resolved_at = now(), resolved_by = p_mod, resolution = p_action
    where id = p_report;
  end if;

  v_refs := private.related_refs(v_ref, v_user);
  v_strikes := private.strikes_of(v_refs);
  return jsonb_build_object('target_ref', v_ref, 'strikes', v_strikes, 'strike_limit', v_limit,
    'strike_limit_reached', v_strikes >= v_limit, 'credits_reset', coalesce(v_balance, 0),
    'status', (select status from public.profiles where id = v_user));
end
$$;

-- Moderasyon kuyruğu: geçmiş, dönen hesap ve strike işareti eklendi.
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
      'returning', cardinality(refs.v) > 1,
      'strikes', private.strikes_of(refs.v),
      'strike_limit_reached', private.strikes_of(refs.v) >= coalesce(private.config_int('strike_limit'), 5),
      'history', private.history_of(refs.v),
      'reports_against', (select count(*) from public.reports r2 where r2.target_ref = any (refs.v)),
      'evidence', (select coalesce(jsonb_agg(jsonb_build_object('kind', e.kind, 'item_id', e.item_id, 'data', e.data,
                                                                'media_paths', e.media_paths) order by e.id), '[]'::jsonb)
                   from private.report_evidence e where e.report_id = r.id)
    ) as x
    from public.reports r
    left join public.profiles rp on rp.id = r.reporter
    left join public.profiles t on t.id = r.target_user
    cross join lateral (select private.related_refs(r.target_ref, r.target_user) as v) refs
    where r.status = p_status and (p_before is null or r.created_at < p_before)
    order by r.created_at desc
    limit least(greatest(p_limit, 1), 200)
  ) s
$$;

-- Moderatörün bakması gereken hesaplar: strike sınırına ulaşan etkin hesaplar ve sistemin askıya aldıkları.
create or replace function public.mod_flagged()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x), '[]'::jsonb) from (
    select jsonb_build_object('user', jsonb_build_object('id', p.id, 'name', p.display_name, 'status', p.status),
      'reason', case when p.status = 'suspended' then 'system_suspended' else 'strike_limit' end,
      'strikes', private.strikes_of(refs.v), 'returning', cardinality(refs.v) > 1,
      'history', private.history_of(refs.v)) as x
    from public.profiles p
    cross join lateral (select private.related_refs(private.ref(p.id), p.id) as v) refs
    where (p.status = 'active' and private.strikes_of(refs.v) >= coalesce(private.config_int('strike_limit'), 5))
       or (p.status = 'suspended' and (select m.mod_label from private.moderation_actions m
                                        where m.target_user = p.id order by m.id desc limit 1) = 'sistem')
  ) s
$$;

-- Bir hesabın tüm moderasyon geçmişi (önceki hesapları dahil).
create or replace function public.mod_user_history(p_user uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('returning', cardinality(refs.v) > 1, 'strikes', private.strikes_of(refs.v),
    'history', private.history_of(refs.v),
    'reports_against', (select count(*) from public.reports r where r.target_ref = any (refs.v)),
    'refunds', (select count(*) from private.store_refunds where user_id = p_user))
  from (select private.related_refs(private.ref(p_user), p_user) as v) refs
$$;

-- ── 6) Web formları ──────────────────────────────────────────────────────
-- Web sitesindeki formlar (web-form edge function) yazar. İstemciye kapalı; CMS servis anahtarıyla okur. IP saklanmaz.
create table private.web_requests (
  id          bigint generated always as identity primary key,
  kind        text not null check (kind in ('kvkk', 'delete_account', 'appeal')),
  name        text not null check (char_length(name) between 1 and 100),
  email       text not null check (char_length(email) between 3 and 254),
  message     text not null default '' check (char_length(message) <= 2000),
  provider    text check (provider in ('apple', 'google')),  -- hesap silme talebinde hangi girişle açıldığı
  status      text not null default 'open' check (status in ('open', 'in_progress', 'done', 'rejected')),
  mod_note    text,
  created_at  timestamptz not null default now(),
  handled_at  timestamptz,
  handled_by  uuid
);
create index web_requests_open on private.web_requests (created_at) where status in ('open', 'in_progress');
create index web_requests_email on private.web_requests (lower(email), created_at);

create or replace function public.submit_web_form(p_kind text, p_name text, p_email text, p_message text default '',
                                                  p_provider text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_msg text := btrim(coalesce(p_message, ''));
  v_id bigint;
begin
  if p_kind not in ('kvkk', 'delete_account', 'appeal') then
    raise exception 'invalid_kind';
  end if;
  if char_length(v_name) not between 1 and 100 then
    raise exception 'invalid_name';
  end if;
  if char_length(v_email) > 254 or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'invalid_email';
  end if;
  if char_length(v_msg) > 2000 or (p_kind <> 'delete_account' and v_msg = '') then
    raise exception 'invalid_message';
  end if;
  if p_kind = 'delete_account' and coalesce(p_provider, '') not in ('apple', 'google') then
    raise exception 'invalid_provider';
  end if;
  -- Hız sınırı (IP olmadan): aynı e-postadan günde 3, tümünden saatte 60.
  if (select count(*) from private.web_requests where lower(email) = v_email and created_at > now() - interval '1 day') >= 3
     or (select count(*) from private.web_requests where created_at > now() - interval '1 hour') >= 60 then
    raise exception 'rate_limited';
  end if;
  insert into private.web_requests (kind, name, email, message, provider)
  values (p_kind, v_name, v_email, v_msg, case when p_kind = 'delete_account' then p_provider end)
  returning id into v_id;
  return jsonb_build_object('ref', 'UNP-' || v_id);
end
$$;

create or replace function public.mod_web_requests(p_status text default 'open', p_kind text default null,
                                                   p_limit integer default 100)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(to_jsonb(w) || jsonb_build_object('ref', 'UNP-' || w.id) order by w.created_at), '[]'::jsonb)
  from (select * from private.web_requests
        where status = p_status and (p_kind is null or kind = p_kind)
        order by created_at limit least(greatest(p_limit, 1), 500)) w
$$;

create or replace function public.mod_handle_web_request(p_id bigint, p_status text, p_note text default null,
                                                         p_mod uuid default null)
returns void language plpgsql volatile security definer set search_path = '' as $$
begin
  if p_status not in ('open', 'in_progress', 'done', 'rejected') then
    raise exception 'invalid_status';
  end if;
  update private.web_requests set status = p_status, mod_note = coalesce(left(p_note, 1000), mod_note),
    handled_at = case when p_status in ('done', 'rejected') then now() end, handled_by = p_mod
  where id = p_id;
  if not found then
    raise exception 'request_not_found';
  end if;
end
$$;

-- ── Yetkiler ─────────────────────────────────────────────────────────────
revoke execute on function
  private.identity_hash(text, text), private.record_identities(uuid), private.related_refs(text, uuid),
  private.strikes_of(text[]), private.history_of(text[])
from public, anon, authenticated;
revoke execute on function
  public.revoke_purchase_from_store(uuid, text),
  public.mod_act(text, uuid, uuid, text, uuid, text, boolean), public.mod_reports(public.report_status, integer, timestamptz),
  public.mod_flagged(), public.mod_user_history(uuid),
  public.submit_web_form(text, text, text, text, text), public.mod_web_requests(text, text, integer),
  public.mod_handle_web_request(bigint, text, text, uuid)
from public, anon, authenticated;
grant execute on function
  public.revoke_purchase_from_store(uuid, text),
  public.mod_act(text, uuid, uuid, text, uuid, text, boolean), public.mod_reports(public.report_status, integer, timestamptz),
  public.mod_flagged(), public.mod_user_history(uuid),
  public.submit_web_form(text, text, text, text, text), public.mod_web_requests(text, text, integer),
  public.mod_handle_web_request(bigint, text, text, uuid)
to service_role;
