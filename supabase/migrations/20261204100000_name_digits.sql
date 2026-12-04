-- Görünen adda telefon numarası olmasın (Eren, 2026-12-04).
-- Boşluk . - _ ( ) + / çıkarıldıktan sonra iki rakam yan yana gelirse ya da toplam rakam 2'yi geçerse ad reddedilir.
-- Unicode rakamları da sayılır: tam genişlik rakamlar NFKC ile, Arapça-Hint, Farsça ve Devanagari rakamlar çeviriyle
-- ASCII'ye indirilir. Kural tetikleyicide: kayıt, persona masası ve ad değiştiren her yol aynı denetimden geçer.
-- Var olan adlar dokunulmadan kalır; yalnız ad yazılırken ya da değişirken denetlenir.

create or replace function private.name_digits(p text)
returns text language sql immutable set search_path = '' as $$
  select regexp_replace(
    translate(normalize(coalesce(p, ''), NFKC),
              '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹०१२३४५६७८९',
              '012345678901234567890123456789'),
    '[[:space:].\-_()+/]', '', 'g')
$$;

create or replace function private.name_has_phone_digits(p text)
returns boolean language sql immutable set search_path = '' as $$
  select private.name_digits(p) ~ '[0-9][0-9]'
      or char_length(regexp_replace(private.name_digits(p), '[^0-9]', '', 'g')) > 2
$$;

create or replace function private.check_display_name() returns trigger
language plpgsql set search_path = '' as $$
begin
  if (tg_op = 'INSERT' or new.display_name is distinct from old.display_name)
     and private.name_has_phone_digits(new.display_name) then
    raise exception 'invalid_name_digits';
  end if;
  return new;
end
$$;
create trigger profiles_check_display_name before insert or update of display_name on public.profiles
  for each row execute function private.check_display_name();

revoke execute on function private.name_digits(text), private.name_has_phone_digits(text), private.check_display_name()
from public, anon, authenticated;
