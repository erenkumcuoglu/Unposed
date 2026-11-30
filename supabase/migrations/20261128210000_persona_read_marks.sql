-- Persona masası: okundu işareti yalnızca okunmamış mesaj varsa yazılır.
-- Panel açık sohbeti 10 saniyede bir yeniler; her yenilemede conversations satırına yazmak uygulamadaki
-- gerçek zamanlı aboneliklerde gereksiz güncelleme (ve döngü) üretir. Uygulamadaki open_chat / chat_messages
-- ile aynı koşul (20261128120000_read_marks_no_loop.sql).

create or replace function public.persona_thread(p_conversation uuid, p_mark_read boolean default true)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  c public.conversations;
  v_persona uuid;
  v_other uuid;
  v_year int := extract(year from private.istanbul_today())::int;
begin
  select * into c from public.conversations where id = p_conversation;
  if c.id is null then
    raise exception 'conversation_unavailable';
  end if;
  select a.user_id into v_persona from persona.accounts a where a.user_id in (c.user_a, c.user_b) limit 1;
  if v_persona is null then
    raise exception 'not_persona';
  end if;
  v_other := case when c.user_a = v_persona then c.user_b else c.user_a end;
  if p_mark_read and exists (
      select 1 from public.messages m
      where m.conversation_id = c.id and m.sender_id = v_other
        and m.created_at > coalesce(persona.read_at(c, v_persona), '-infinity')) then
    update public.conversations set
      read_a = case when user_a = v_persona then now() else read_a end,
      read_b = case when user_b = v_persona then now() else read_b end
    where id = c.id;
  end if;
  return jsonb_build_object(
    'id', c.id, 'persona_id', v_persona, 'other_id', v_other,
    'origin', c.origin, 'expires_at', c.expires_at, 'live', c.expires_at > now(),
    'awaiting_reply', c.paid_pending_reply and c.paid_by = v_persona,
    'incoming_request', c.paid_pending_reply and c.paid_by = v_other,
    'other', (select jsonb_build_object('name', o.display_name, 'age', v_year - o.birth_year,
                     'city', (select ci.name from public.cities ci where ci.id = o.home_city_id),
                     'photo', (select jsonb_build_object('path', ph.path, 'thumb_path', ph.thumb_path, 'expires_at', ph.expires_at, 'likes', ph.like_count)
                               from private.active_photo_of(o.id) ph))
              from public.profiles o where o.id = v_other),
    'owner_id', (select ow.moderator_id from persona.conversation_owners ow where ow.conversation_id = c.id and ow.claimed_at >= c.created_at),
    'owner', (select md.label from persona.conversation_owners ow join persona.moderators md on md.id = ow.moderator_id
              where ow.conversation_id = c.id and ow.claimed_at >= c.created_at),
    'note', (select ow.note from persona.conversation_owners ow where ow.conversation_id = c.id and ow.note_at >= c.created_at),
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'mine', m.sender_id = v_persona, 'body', m.body, 'media_path', m.media_path,
               'created_at', m.created_at,
               'by', (select md.label from persona.message_authors ma join persona.moderators md on md.id = ma.moderator_id
                      where ma.message_id = m.id))
             order by m.created_at)
      from public.messages m where m.conversation_id = c.id), '[]'::jsonb));
end
$$;

revoke execute on function public.persona_thread(uuid, boolean) from public, anon, authenticated;
grant execute on function public.persona_thread(uuid, boolean) to service_role;
