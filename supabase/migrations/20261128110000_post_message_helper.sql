-- Mesaj gönderme kurallarını ortak yardımcıya taşır: uygulama (send_message) ve persona masası (CMS) aynı kuralları
-- kullanır. p_charge = false: kota ve kredi düşmez (personalar). Diğer her kural aynı:
-- eşleşmeden tek mesaj, ilk mesajda fotoğraf yok, yanıt gelince sohbet açılır, her mesaj süreyi 24 saate kurar.
create or replace function private.post_message(p_sender uuid, p_message_id uuid, p_other uuid, p_body text, p_with_media boolean, p_charge boolean)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles;
  o public.profiles;
  cv public.conversations;
  u public.daily_usage;
  v_body text := nullif(btrim(coalesce(p_body, '')), '');
  v_media text;
  v_hours int := coalesce(private.config_int('conversation_hours'), 24);
  v_free int := coalesce(private.config_int('free_messages_per_day'), 5);
  v_charge text := 'none';  -- none | free | message | first_message
  v_existing public.messages;
begin
  select * into me from public.profiles where id = p_sender;
  if me.id is null or me.status <> 'active' then
    raise exception 'account_inactive';
  end if;
  select * into v_existing from public.messages where id = p_message_id;
  if v_existing.id is not null then
    if v_existing.sender_id <> me.id then
      raise exception 'duplicate_message';
    end if;
    return jsonb_build_object('message_id', v_existing.id, 'conversation_id', v_existing.conversation_id, 'charged', 'none');
  end if;

  select * into o from public.profiles where id = p_other;
  if o.id is null or o.id = me.id or o.status <> 'active' or private.is_blocked(me.id, o.id) then
    raise exception 'user_unavailable';
  end if;
  if v_body is not null and char_length(v_body) > 400 then
    raise exception 'message_too_long';
  end if;
  if p_with_media then
    v_media := me.id::text || '/m_' || p_message_id::text || '.jpg';
    if not exists (select 1 from storage.objects where bucket_id = 'photos' and name = v_media) then
      raise exception 'upload_missing';
    end if;
  end if;
  if v_body is null and v_media is null then
    raise exception 'empty_message';
  end if;

  select * into cv from public.conversations
  where user_a = least(me.id, o.id) and user_b = greatest(me.id, o.id) for update;

  if cv.id is null or cv.expires_at <= now() then
    -- Eşleşmeden mesaj: yanıt gelene kadar tek mesaj, fotoğraf yok, bedeli kredi.
    if v_media is not null then
      raise exception 'no_media_first';
    end if;
    if private.config_bool('paid_requires_photo') and (select id from private.active_photo_of(me.id)) is null then
      raise exception 'need_photo';
    end if;
    if p_charge then
      perform private.spend(me.id, coalesce(private.config_int('cost_first_message'), 2), 'first_message', p_message_id::text);
      v_charge := 'first_message';
    end if;
    insert into public.conversations (user_a, user_b, origin, expires_at, paid_pending_reply, paid_by)
    values (least(me.id, o.id), greatest(me.id, o.id), 'paid', now() + make_interval(hours => v_hours), true, me.id)
    on conflict (user_a, user_b) do update
      set origin = 'paid', paid_pending_reply = true, paid_by = me.id, created_at = now(),
          expires_at = excluded.expires_at, last_message_at = null, read_a = null, read_b = null
    returning * into cv;
    -- Önceki, süresi dolmuş sohbetin mesajları yeni sohbete taşınmaz.
    delete from public.messages where conversation_id = cv.id;
  else
    if cv.paid_pending_reply then
      if cv.paid_by = me.id then
        raise exception 'awaiting_reply';
      end if;
      -- Karşı taraf yanıtladı: sohbet açılır.
      update public.conversations set paid_pending_reply = false where id = cv.id;
    end if;
    -- Günlük ücretsiz kota, sonrası mesaj başı kredi.
    if not p_charge then
      v_charge := 'none';
    else
    u := private.usage_today(me.id);
    if u.free_messages_used < v_free then
      update public.daily_usage set free_messages_used = free_messages_used + 1
      where user_id = me.id and day = u.day;
      v_charge := 'free';
    else
      perform private.spend(me.id, coalesce(private.config_int('cost_message'), 1), 'message', p_message_id::text);
      v_charge := 'message';
    end if;
    end if;
  end if;

  insert into public.messages (id, conversation_id, sender_id, body, media_path)
  values (p_message_id, cv.id, me.id, v_body, v_media);
  -- Her mesaj sohbet sayacını yeniden 24 saate kurar.
  update public.conversations set last_message_at = now(), expires_at = now() + make_interval(hours => v_hours),
    read_a = case when user_a = me.id then now() else read_a end,
    read_b = case when user_b = me.id then now() else read_b end
  where id = cv.id;

  return jsonb_build_object('message_id', p_message_id, 'conversation_id', cv.id, 'charged', v_charge);
end
$$;


create or replace function public.send_message(p_message_id uuid, p_other uuid, p_body text default null, p_with_media boolean default false)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
begin
  return private.post_message(me.id, p_message_id, p_other, p_body, p_with_media, true)
         || jsonb_build_object('state', public.my_state());
end
$$;

revoke execute on function private.post_message(uuid, uuid, uuid, text, boolean, boolean) from public, anon, authenticated;
grant execute on function private.post_message(uuid, uuid, uuid, text, boolean, boolean) to service_role;
