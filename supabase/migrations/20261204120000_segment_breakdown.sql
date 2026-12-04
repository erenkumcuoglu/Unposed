-- Kırılım: CMS'ten gelen hesap listesini profillerle birleştirir, yalnızca sayıları döner (CMS, Eren 2026-12-04).
-- Yalnız servis anahtarıyla; persona-desk `segments` işlemi çağırır (moderatör ve üstü; izleyici CMS'te reddedilir).
-- Gizlilik: 5'ten küçük gruplar tek tek gösterilmez, "Diğer (küçük gruplar)"a katılır; o da 5'ten küçükse hiç gösterilmez.
-- Bir grubun içindeki 1-4 arası sayılar da açık yazılmaz (null döner; panel "<5" gösterir).
-- Personalar sayılmaz. Profili olmayan (silinmiş) hesaplar "bilinmiyor"a eklenir.
--
-- p_members: funnel için [{user_id, step}], aktiflik için [{user_id, active_days}]
-- p_by: 'gender' | 'age' | 'city'     p_kind: 'funnel' | 'active'     p_nsteps: huni adım sayısı (aktiflikte 1)

create or replace function public.segment_breakdown(p_members jsonb, p_by text, p_kind text, p_nsteps integer default 1)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_year int := extract(year from private.istanbul_today())::int;
  v_k int := 5;
begin
  if p_by not in ('gender', 'age', 'city') or p_kind not in ('funnel', 'active')
     or jsonb_typeof(p_members) <> 'array' or coalesce(p_nsteps, 0) not between 1 and 20 then
    raise exception 'bad_request';
  end if;

  return (
    with m as (
      select (x ->> 'user_id') as uid, coalesce((x ->> 'step')::int, 1) as step
      from jsonb_array_elements(p_members) x
      where (x ->> 'user_id') ~ '^[0-9a-fA-F-]{36}$'
    ),
    seg as (
      select m.step,
             case when p.id is null then null
                  when p_by = 'gender' then p.gender::text
                  when p_by = 'age' then private.age_group(private.age_of(p.birth_date, p.birth_year))
                  else coalesce(c.name, 'İl yok') end as g
      from m
      left join public.profiles p on p.id = m.uid::uuid
        and not exists (select 1 from persona.accounts a where a.user_id = p.id)
      left join public.cities c on c.id = p.home_city_id
    ),
    sizes as (select g, count(*) as n from seg where g is not null group by g),
    labeled as (
      select case when s.n >= v_k then seg.g else '__small' end as g, seg.step
      from seg join sizes s on s.g = seg.g
    ),
    grp as (
      select l.g, gs.o, count(*) filter (where l.step >= gs.o) as c
      from labeled l cross join generate_series(1, p_nsteps) as gs (o)
      group by l.g, gs.o
    ),
    tot as (select g, max(c) filter (where o = 1) as n from grp group by g)
    select jsonb_build_object(
      'by', p_by,
      'min_group', v_k,
      'groups', (select coalesce(jsonb_agg(jsonb_build_object(
                   'key', t.g,
                   'counts', (select jsonb_agg(case when g2.c between 1 and v_k - 1 then null else g2.c end order by g2.o)
                              from grp g2 where g2.g = t.g))
                 order by (t.g = '__small'), t.n desc, t.g), '[]'::jsonb)
                 from tot t where t.g <> '__small' or t.n >= v_k),
      'hidden_accounts', (select coalesce(sum(n), 0) from tot where g = '__small' and n < v_k),
      'unknown_accounts', (select count(*) from seg where g is null)
    )
  );
end
$$;

revoke execute on function public.segment_breakdown(jsonb, text, text, integer) from public, anon, authenticated;
grant execute on function public.segment_breakdown(jsonb, text, text, integer) to service_role;
