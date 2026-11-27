-- Sohbet listesi: karşı tarafın adı, etkin karesinin küçük görseli, kalan süre ve son mesaj.
-- Profil satırları istemciye kapalı olduğu için liste RPC ile gelir. Mesajlaşma: iş kaydı #14.
create or replace function public.my_conversations()
returns table (id uuid, other_id uuid, display_name text, age integer, thumb_path text,
               expires_at timestamptz, last_message text)
language plpgsql stable security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  v_year int := extract(year from private.istanbul_today())::int;
begin
  return query
  select c.id, o.id, o.display_name, v_year - o.birth_year,
         (select a.thumb_path from private.active_photo_of(o.id) a),
         c.expires_at,
         (select case when m.body is not null then m.body else 'Anlık fotoğraf' end
          from public.messages m where m.conversation_id = c.id order by m.created_at desc limit 1)
  from public.conversations c
  join public.profiles o on o.id = case when c.user_a = me.id then c.user_b else c.user_a end
  where me.id in (c.user_a, c.user_b)
    and c.expires_at > now()
    and o.status = 'active'
    and not private.is_blocked(me.id, o.id)
  order by coalesce(c.last_message_at, c.created_at) desc;
end
$$;
revoke execute on function public.my_conversations() from public, anon;
grant execute on function public.my_conversations() to authenticated;
