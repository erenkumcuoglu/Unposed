-- CMS Kullanıcılar raporu (Unposed): gerçek hesapların cinsiyet, il ve ödeme kırılımı.
-- Eren'in kararı (2026-11-28): bu bilgiler CMS'te tutulmaz, Unposed sunucusundan canlı okunur.
-- Yalnızca persona-desk edge function'ı (servis anahtarı) çağırır; o da CMS'te
-- panel_persona_access ile yetkiyi doğrular (izleyici rolü göremez).
-- Personalar hariçtir. "Ödeyen" = en az bir kredi satın alımı (credit_ledger, reason = 'purchase').
-- Son giriş auth.users.last_sign_in_at'ten gelir. Kişi başına olay akışı verilmez.

create or replace function public.persona_users(
  p_search text default null,
  p_gender text default null,      -- 'k' | 'e' | 'x'
  p_city smallint default null,
  p_paying boolean default null,
  p_status text default null,      -- 'active' | 'suspended' | 'banned'
  p_sort text default 'joined',    -- name | age | gender | city | joined | last_seen | purchased | balance
  p_desc boolean default true,
  p_limit int default 50,
  p_offset int default 0
)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_year int := extract(year from private.istanbul_today())::int;
  v_q text := nullif(btrim(coalesce(p_search, '')), '');
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 500);
  v_offset int := greatest(coalesce(p_offset, 0), 0);
  v_result jsonb;
begin
  if p_sort not in ('name', 'age', 'gender', 'city', 'joined', 'last_seen', 'purchased', 'balance') then
    raise exception 'bad_request';
  end if;

  with base as (
    select p.id, p.display_name as name, v_year - p.birth_year as age, p.gender::text as gender,
           p.home_city_id as city_id, c.name as city, p.status::text as status, p.created_at as joined,
           u.last_sign_in_at as last_seen,
           coalesce(w.balance, 0) as balance,
           coalesce(pur.credits, 0) as purchased,
           pur.credits is not null as paying
    from public.profiles p
    join auth.users u on u.id = p.id
    left join public.cities c on c.id = p.home_city_id
    left join public.wallets w on w.user_id = p.id
    left join lateral (
      select sum(l.delta) as credits from public.credit_ledger l
      where l.user_id = p.id and l.reason = 'purchase' and l.delta > 0
    ) pur on pur.credits is not null
    where not exists (select 1 from persona.accounts a where a.user_id = p.id)
  ),
  f as (
    select * from base b
    where (v_q is null or b.name ilike '%' || v_q || '%')
      and (p_gender is null or b.gender = p_gender)
      and (p_city is null or b.city_id = p_city)
      and (p_paying is null or b.paying = p_paying)
      and (p_status is null or b.status = p_status)
  ),
  page as (
    select * from f
    order by
      case when not p_desc and p_sort = 'name' then f.name end asc,
      case when p_desc and p_sort = 'name' then f.name end desc,
      case when not p_desc and p_sort = 'age' then f.age end asc,
      case when p_desc and p_sort = 'age' then f.age end desc,
      case when not p_desc and p_sort = 'gender' then f.gender end asc,
      case when p_desc and p_sort = 'gender' then f.gender end desc,
      case when not p_desc and p_sort = 'city' then f.city end asc nulls last,
      case when p_desc and p_sort = 'city' then f.city end desc nulls last,
      case when not p_desc and p_sort = 'joined' then f.joined end asc,
      case when p_desc and p_sort = 'joined' then f.joined end desc,
      case when not p_desc and p_sort = 'last_seen' then f.last_seen end asc nulls last,
      case when p_desc and p_sort = 'last_seen' then f.last_seen end desc nulls last,
      case when not p_desc and p_sort = 'purchased' then f.purchased end asc,
      case when p_desc and p_sort = 'purchased' then f.purchased end desc,
      case when not p_desc and p_sort = 'balance' then f.balance end asc,
      case when p_desc and p_sort = 'balance' then f.balance end desc,
      f.joined desc, f.id
    limit v_limit offset v_offset
  )
  select jsonb_build_object(
    'total', (select count(*) from f),
    'gender', (select coalesce(jsonb_agg(jsonb_build_object('key', g, 'n', n) order by n desc), '[]'::jsonb)
               from (select f.gender as g, count(*) as n from f group by 1) x),
    'city', (select coalesce(jsonb_agg(jsonb_build_object('key', k, 'name', nm, 'n', n) order by n desc, nm), '[]'::jsonb)
             from (select f.city_id as k, coalesce(f.city, 'İl yok') as nm, count(*) as n from f group by 1, 2) x),
    'paying', (select jsonb_build_object('paying', count(*) filter (where f.paying), 'non', count(*) filter (where not f.paying)) from f),
    'rows', (select coalesce(jsonb_agg(jsonb_build_object(
               'id', page.id, 'name', page.name, 'age', page.age, 'gender', page.gender, 'city_id', page.city_id,
               'city', page.city, 'status', page.status, 'joined', page.joined, 'last_seen', page.last_seen,
               'paying', page.paying, 'purchased', page.purchased, 'balance', page.balance)), '[]'::jsonb)
             from page)
  ) into v_result;
  return v_result;
end
$$;

revoke execute on function public.persona_users(text, text, smallint, boolean, text, text, boolean, int, int) from public, anon, authenticated;
grant execute on function public.persona_users(text, text, smallint, boolean, text, text, boolean, int, int) to service_role;
