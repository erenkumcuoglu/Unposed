-- Persona masası: il listesi.
-- Sunucu (service_role) public.cities tablosunu okuma iznine sahip değil; edge function'ın doğrudan
-- tablo sorgusu boş dönüyordu (yeni persona penceresindeki il listesi boştu). Listeyi bir RPC verir.

create or replace function public.persona_cities()
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.name), '[]'::jsonb)
  from public.cities c
$$;

revoke execute on function public.persona_cities() from public, anon, authenticated;
grant execute on function public.persona_cities() to service_role;
