-- Erişim ekranı: karesi olmayan beğenen için photo alanı null döner (önceden alanları boş bir nesne dönüyordu;
-- iOS yanıtın tamamını çözemiyor, ekran boş kalıyordu). Android oturumu 2026-12-02'de buldu.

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
          'photo', (select case when a.id is null then null else jsonb_build_object('id', a.id, 'path', a.path, 'thumb_path', a.thumb_path,
                                              'expires_at', a.expires_at, 'like_count', a.like_count,
                                              'city_name', (select name from public.cities where id = a.city_id)) end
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
