-- Gece özeti (CMS ingest_kpis_with_token; cms/docs/ingest-sozlesmesi.md → "Sunucudan günlük sayılar").
-- Kişisel veri gitmez; yalnızca günün toplamları. Persona hesaplarının kendi eylemleri (kare, beğeni, mesaj) sayılmaz.
-- Gün sınırı Europe/Istanbul. kpi-nightly edge function'ı çağırır, CMS'e gönderir; pg_cron her gece 00:15 (İstanbul).

create or replace function public.daily_kpis(p_day date)
returns jsonb language sql stable security definer set search_path = '' as $$
  with w as (
    select (p_day::timestamp at time zone 'Europe/Istanbul') as t0,
           ((p_day + 1)::timestamp at time zone 'Europe/Istanbul') as t1,
           ((p_day - 6)::timestamp at time zone 'Europe/Istanbul') as t7
  ),
  spent as (
    select l.reason, -sum(l.delta)::int as n from public.credit_ledger l, w
    where l.delta < 0 and l.created_at >= w.t0 and l.created_at < w.t1 group by l.reason
  ),
  senders7 as (
    select distinct m.conversation_id, m.sender_id from public.messages m, w
    where m.created_at >= w.t7 and m.created_at < w.t1
      and not exists (select 1 from persona.accounts a where a.user_id = m.sender_id)
  )
  select jsonb_build_object(
    'posts', (select count(*) from public.photos p, w where p.created_at >= w.t0 and p.created_at < w.t1
              and not exists (select 1 from persona.accounts a where a.user_id = p.user_id)),
    'likes', (select count(*) from public.likes l, w where l.created_at >= w.t0 and l.created_at < w.t1
              and not exists (select 1 from persona.accounts a where a.user_id = l.from_user)),
    'matches', (select count(*) from public.conversations c, w where c.origin = 'match'
                and c.created_at >= w.t0 and c.created_at < w.t1),
    'messages', (select count(*) from public.messages m, w where m.created_at >= w.t0 and m.created_at < w.t1
                 and not exists (select 1 from persona.accounts a where a.user_id = m.sender_id)),
    -- Son 7 günde karşılıklı yazışmış (sohbette karşı taraf da yazmış) gerçek kullanıcılar.
    'mutual_chat_users_7d', (select count(distinct s.sender_id) from senders7 s
                             where exists (select 1 from public.messages m2, w where m2.conversation_id = s.conversation_id
                                           and m2.sender_id <> s.sender_id and m2.created_at >= w.t7 and m2.created_at < w.t1)),
    'credits_purchased', (select coalesce(sum(l.delta), 0)::int from public.credit_ledger l, w
                          where l.reason = 'purchase' and l.created_at >= w.t0 and l.created_at < w.t1),
    'credits_spent_message', coalesce((select sum(n) from spent where reason in ('message', 'first_message')), 0)::int,
    'credits_spent_boost', coalesce((select n from spent where reason = 'boost'), 0),
    'credits_spent_extend', coalesce((select n from spent where reason = 'life'), 0),
    'credits_spent_filter', coalesce((select n from spent where reason = 'filter'), 0),
    'credits_spent_city', coalesce((select n from spent where reason = 'city'), 0),
    'reports', (select count(*) from public.reports r, w where r.created_at >= w.t0 and r.created_at < w.t1)
  )
$$;
revoke execute on function public.daily_kpis(date) from public, anon, authenticated;
grant execute on function public.daily_kpis(date) to service_role;

-- pg_cron → edge function. Vault'taki adres ve servis anahtarıyla (purge-media ile aynı yol); yoksa sessizce geçer.
create or replace function private.invoke_function(p_name text)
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
    url := rtrim(v_url, '/') || '/' || p_name,
    headers := jsonb_build_object('Authorization', 'Bearer ' || v_key, 'Content-Type', 'application/json'),
    body := '{}'::jsonb);
end
$$;
revoke execute on function private.invoke_function(text) from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    -- 21:15 UTC = 00:15 İstanbul; dünün özeti gönderilir.
    perform cron.schedule('unposed-kpi-nightly', '15 21 * * *', 'select private.invoke_function(''kpi-nightly'')');
  end if;
end
$$;
