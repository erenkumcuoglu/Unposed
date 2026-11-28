-- Okundu işareti yalnızca okunmamış mesaj varken yazılır. Önceden her open_chat / chat_messages çağrısı
-- conversations satırını güncelliyordu; bu güncelleme Realtime olayı doğurup istemcinin yeniden çağırmasına,
-- yani durmayan bir döngüye yol açıyordu (Android oturumu ölçtü: saniyede 6-8 çağrı).

create or replace function public.open_chat(p_other uuid)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  o public.profiles;
  cv public.conversations;
  v_year int := extract(year from private.istanbul_today())::int;
  v_live boolean;
begin
  select * into o from public.profiles where id = p_other;
  if o.id is null or o.id = me.id or o.status <> 'active' or private.is_blocked(me.id, o.id) then
    raise exception 'user_unavailable';
  end if;
  select * into cv from public.conversations where user_a = least(me.id, o.id) and user_b = greatest(me.id, o.id);
  v_live := cv.id is not null and cv.expires_at > now();
  if v_live then
    update public.conversations set
      read_a = case when user_a = me.id then now() else read_a end,
      read_b = case when user_b = me.id then now() else read_b end
    where id = cv.id
      and coalesce(case when user_a = me.id then read_a else read_b end, '-infinity') < coalesce(last_message_at, '-infinity');
  end if;
  return jsonb_build_object(
    'conversation_id', case when v_live then cv.id end,
    'other_id', o.id, 'display_name', o.display_name, 'age', v_year - o.birth_year,
    'thumb_path', (select a.thumb_path from private.active_photo_of(o.id) a),
    'origin', case when v_live then cv.origin end,
    'expires_at', case when v_live then cv.expires_at end,
    -- Eşleşmeden mesaj attım, yanıt bekliyorum
    'awaiting_reply', v_live and cv.paid_pending_reply and cv.paid_by = me.id,
    -- Bana eşleşmeden mesaj geldi
    'incoming_request', v_live and cv.paid_pending_reply and cv.paid_by = o.id,
    'has_photo', (select id from private.active_photo_of(me.id)) is not null
  );
end
$$;

create or replace function public.chat_messages(p_conversation uuid, p_limit integer default 200)
returns table (id uuid, mine boolean, body text, media_path text, created_at timestamptz)
language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  cv public.conversations;
begin
  select * into cv from public.conversations c where c.id = p_conversation and me.id in (c.user_a, c.user_b);
  if cv.id is null or cv.expires_at <= now() or private.is_blocked(cv.user_a, cv.user_b) then
    raise exception 'conversation_unavailable';
  end if;
  update public.conversations set
    read_a = case when user_a = me.id then now() else read_a end,
    read_b = case when user_b = me.id then now() else read_b end
  where public.conversations.id = cv.id
    and coalesce(case when public.conversations.user_a = me.id then public.conversations.read_a else public.conversations.read_b end, '-infinity')
        < coalesce(public.conversations.last_message_at, '-infinity');
  return query
  select * from (
    select m.id, m.sender_id = me.id, m.body, m.media_path, m.created_at
    from public.messages m where m.conversation_id = cv.id
    order by m.created_at desc limit least(greatest(p_limit, 1), 500)) s
  order by s.created_at;
end
$$;

