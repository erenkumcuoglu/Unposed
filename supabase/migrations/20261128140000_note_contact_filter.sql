-- Karedeki notta iletişim bilgisi paylaşılamaz (Eren, 2026-11-28): telefon numarasına benzeyen her şey,
-- sosyal medya ve mesajlaşma uygulaması adları (ve kısaltmaları), kullanıcı adına benzeyen girişler, adresler.
-- Aynı kurallar uygulamada da var (ContactFilter.swift); asıl denetim burada.

create or replace function private.contains_contact(p text)
returns boolean language plpgsql immutable set search_path = '' as $$
declare
  raw text := regexp_replace(lower(coalesce(p, '')), E'\u0307', '', 'g');
  -- Türkçe harfleri sadeleştir, rakamla yazılmış harfleri harfe çevir (1nst4 → insta)
  t text := translate(raw, 'ışğüöçâîû0134578$', 'isguocaiuoieastbs');
  words text[];
  run text := '';
  w text;
  numrun int := 0;
begin
  if raw = '' then
    return false;
  end if;
  -- 1) Telefon: araya boşluk, tire, nokta, parantez girse de 7 ya da daha fazla rakam
  if raw ~ '(\d[\s\-\.\(\)/_]*){7,}' then
    return true;
  end if;
  -- 2) @kullanici
  if raw ~ '@\s*[[:alnum:]_]' then
    return true;
  end if;
  -- 3) Adres ve alan adı
  if raw ~ '(https?://|www\.|\.(com|net|org|io|me|tr|co|app|link|ly)(\M|/))' then
    return true;
  end if;
  -- 4) Platform ve iletişim sözcükleri (sözcük içinde de)
  if t ~ '(instagram|insta|inst4|snapchat|snap|telegram|whatsapp|watsap|vatsap|whatsap|tiktok|twitter|facebook|onlyfans|discord|tinder|bumble|linkedin|threads|numara|telefon|kullaniciad|takip|follow|hesabim|hesabima)' then
    return true;
  end if;
  -- 5) Kısaltmalar (yalnızca ayrı sözcükken)
  if t ~ '\m(ig|igm|sc|tg|wp|wa|fb|tw|dm|tel|gsm|nick|nik|id|add|ekle|face|snp|tt|x)\M' then
    return true;
  end if;
  -- 6) Kullanıcı adına benzeyen: harf+rakam (eren95), alt çizgi ya da sözcük içi nokta (eren_k, eren.k)
  if raw ~ '\m[[:alpha:]]{2,}[._][[:alnum:]]{1,}' or raw ~ '\m[[:alpha:]]{2,}\d{2,}' or raw ~ '[[:alnum:]]_[[:alnum:]]' then
    return true;
  end if;
  -- 7) Harf harf ayrılmış yazım (i n s t a) ve yazıyla numara (sıfır beş üç ...)
  words := regexp_split_to_array(t, '[^a-z]+');
  foreach w in array words loop
    if char_length(w) = 1 then
      run := run || w;
    else
      if char_length(run) >= 3 and run ~ '(insta|snap|tele|whats|tiktok|face|numara|ig|wp|tg)' then
        return true;
      end if;
      run := '';
    end if;
    -- Art arda gelen sayı sözcükleri (yazıyla numara)
    if w in ('sifir', 'bir', 'iki', 'uc', 'dort', 'bes', 'alti', 'yedi', 'sekiz', 'dokuz', 'on', 'yirmi', 'otuz',
             'kirk', 'elli', 'altmis', 'yetmis', 'seksen', 'doksan', 'yuz') then
      numrun := numrun + 1;
      if numrun >= 4 then
        return true;
      end if;
    elsif w <> '' then
      numrun := 0;
    end if;
  end loop;
  if char_length(run) >= 3 and run ~ '(insta|snap|tele|whats|tiktok|face|numara|ig|wp|tg)' then
    return true;
  end if;
  return false;
end
$$;
revoke execute on function private.contains_contact(text) from public, anon, authenticated;

create or replace function public.set_photo_caption(p_mood text default null, p_note text default null)
returns jsonb language plpgsql volatile security definer set search_path = '' as $$
declare
  me public.profiles := private.require_profile();
  ph public.photos;
  v_note text := nullif(btrim(regexp_replace(coalesce(p_note, ''), '\s+', ' ', 'g')), '');
begin
  select * into ph from private.active_photo_of(me.id);
  if ph.id is null then
    raise exception 'need_photo';
  end if;
  if ph.caption_set_at is not null then
    raise exception 'caption_locked';
  end if;
  if v_note is not null and char_length(v_note) > 140 then
    raise exception 'note_too_long';
  end if;
  if private.contains_contact(v_note) then
    raise exception 'note_contact';
  end if;
  if p_mood is null and v_note is null then
    return public.my_state();
  end if;
  update public.photos set mood = p_mood, note = v_note, caption_set_at = now() where id = ph.id;
  return public.my_state();
end
$$;
