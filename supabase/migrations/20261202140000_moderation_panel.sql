-- CMS Moderasyon sekmesi (CMS oturumunun hazırladığı sözleşme, 2026-12-02; yayın ön şartı):
--  mod_history(p_ref), mod_stats(p_days), web formları için mod_forms / mod_form_close.
--  Web sitesi formunun alanları (dil, hesap e-postası) eklendi.
-- Hepsi yalnız servis anahtarıyla; CMS persona-desk kapısından, moderatörü CMS'te doğrulayıp kimliğiyle çağırır.

-- İade nedeniyle askı 'sistem' etiketiyle yazılır; CMS mod_stats.refund_suspended bunu sayar, işlem kırılımına katmaz.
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
    return jsonb_build_object('status', 'unknown_purchase');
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

-- Hedefin geçmiş işlemleri (aynı giriş kimliğiyle açılmış önceki hesaplar dahil), en yeni önce.
create or replace function public.mod_history(p_ref text)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('action', m.action, 'note', m.note, 'mod_label', m.mod_label,
                                               'created_at', m.created_at, 'report_id', m.report_id,
                                               'earlier_account', m.target_ref <> p_ref)
                            order by m.id desc), '[]'::jsonb)
  from private.moderation_actions m where m.target_ref = any (private.related_refs(p_ref, null))
$$;

create or replace function public.mod_stats(p_days integer default 30)
returns jsonb language sql stable security definer set search_path = '' as $$
  with bounds as (
    select least(greatest(coalesce(p_days, 30), 1), 400) as n,
           (now() at time zone 'Europe/Istanbul')::date as today
  ),
  since as (select (b.today - (b.n - 1))::timestamp at time zone 'Europe/Istanbul' as t, b.* from bounds b),
  resolved as (
    select extract(epoch from (r.resolved_at - r.created_at)) / 60.0 as minutes
    from public.reports r, since s
    where r.resolved_at is not null and r.resolved_at >= s.t
  ),
  acts as (select m.* from private.moderation_actions m, since s where m.created_at >= s.t),
  appeals as (select a.* from private.appeals a, since s where a.created_at >= s.t)
  select jsonb_build_object(
    'days', (select n from bounds),
    'daily', (select coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'reports', d.n) order by d.day), '[]'::jsonb) from (
                select (r.created_at at time zone 'Europe/Istanbul')::date as day, count(*) as n
                from public.reports r, since s where r.created_at >= s.t group by 1) d),
    'open', (select count(*) from public.reports where status = 'open'),
    'oldest_open_at', (select min(created_at) from public.reports where status = 'open'),
    'first_action_median_min', (select percentile_cont(0.5) within group (order by minutes) from resolved),
    'first_action_p90_min', (select percentile_cont(0.9) within group (order by minutes) from resolved),
    'actions', (select coalesce(jsonb_object_agg(x.action, x.n), '{}'::jsonb) from (
                  select action, count(*) as n from acts where coalesce(mod_label, '') <> 'sistem' group by 1) x),
    'suspended_now', (select count(*) from public.profiles where status = 'suspended'),
    'banned_now', (select count(*) from public.profiles where status = 'banned'),
    'appeals', jsonb_build_object(
      'total', (select count(*) from appeals),
      'accepted', (select count(*) from appeals where status = 'accepted'),
      'rejected', (select count(*) from appeals where status = 'rejected'),
      'open', (select count(*) from appeals where status = 'open')),
    'refund_suspended', (select count(*) from acts where action = 'suspend' and mod_label = 'sistem'),
    'forms_open', (select count(*) from private.web_requests where status in ('open', 'in_progress'))
  )
$$;

-- ── Web formları: sitenin alanları ───────────────────────────────────────
alter table private.web_requests
  add column lang text not null default 'tr' check (lang in ('tr', 'en')),
  add column account_email text check (char_length(account_email) <= 254);

drop function public.submit_web_form(text, text, text, text, text);
create function public.submit_web_form(p_kind text, p_name text, p_email text, p_message text default '',
                                       p_provider text default null, p_lang text default 'tr',
                                       p_account_email text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_msg text := btrim(coalesce(p_message, ''));
  v_acct text := nullif(lower(btrim(coalesce(p_account_email, ''))), '');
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
  if v_acct is not null and (char_length(v_acct) > 254 or v_acct !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') then
    raise exception 'invalid_account_email';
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
  insert into private.web_requests (kind, name, email, message, provider, lang, account_email)
  values (p_kind, v_name, v_email, v_msg, case when p_kind = 'delete_account' then p_provider end,
          case when p_lang = 'en' then 'en' else 'tr' end, v_acct)
  returning id into v_id;
  return jsonb_build_object('ref', 'UNP-' || v_id);
end
$$;

-- CMS paneli: web formları. kind: appeal | deletion | kvkk. status: open (open + in_progress) | done (done + rejected).
-- Başvuran e-postası uygulamadaki bir hesapla eşleşirse hesap gösterilir (Apple gizli e-postasında eşleşmez).
create or replace function public.mod_forms(p_status text default 'open', p_limit integer default 100)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x order by x->>'created_at'), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', w.id, 'ref', 'UNP-' || w.id,
      'kind', case w.kind when 'delete_account' then 'deletion' else w.kind end,
      'status', w.status, 'created_at', w.created_at, 'lang', w.lang,
      'name', w.name, 'email', w.email, 'body', w.message, 'provider', w.provider, 'account_email', w.account_email,
      'note', w.mod_note, 'handled_at', w.handled_at,
      'user', (select jsonb_build_object('id', p.id, 'name', p.display_name, 'status', p.status)
               from auth.users u join public.profiles p on p.id = u.id
               where lower(u.email) in (w.email, coalesce(w.account_email, '')) limit 1)) as x
    from private.web_requests w
    where case when p_status = 'done' then w.status in ('done', 'rejected') else w.status in ('open', 'in_progress') end
    order by w.created_at limit least(greatest(p_limit, 1), 500)
  ) s
$$;

create or replace function public.mod_form_close(p_id bigint, p_note text default null, p_mod uuid default null)
returns void language sql volatile security definer set search_path = '' as $$
  select public.mod_handle_web_request(p_id, 'done', p_note, p_mod)
$$;

revoke execute on function
  public.mod_history(text), public.mod_stats(integer), public.mod_forms(text, integer),
  public.mod_form_close(bigint, text, uuid), public.submit_web_form(text, text, text, text, text, text, text)
from public, anon, authenticated;
grant execute on function
  public.mod_history(text), public.mod_stats(integer), public.mod_forms(text, integer),
  public.mod_form_close(bigint, text, uuid), public.submit_web_form(text, text, text, text, text, text, text)
to service_role;
