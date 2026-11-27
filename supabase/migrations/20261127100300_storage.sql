-- Medya deposu: gizli kova. Herkese açık adres yok; okuma yalnızca süreli imzalı adresle.
-- Yükleme: kullanıcı yalnızca kendi klasörüne ({uid}/...) yazar. Silme ve üzerine yazma istemciye kapalı
-- (zamanlanmış silme sunucuda, Storage API ile: iş kaydı #15).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 2097152, array['image/jpeg'])
on conflict (id) do nothing;

-- İmzalı adres üretebilmek için okuma yetkisi: kendi dosyaları ya da akışta görebileceği etkin bir kare.
create or replace function private.can_view_media(p_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select
    split_part(p_name, '/', 1) = auth.uid()::text
    or exists (
      select 1 from public.photos ph
      join public.profiles pr on pr.id = ph.user_id
      where (ph.path = p_name or ph.thumb_path = p_name)
        and ph.status = 'active' and ph.expires_at > now()
        and pr.status = 'active'
        and not private.is_blocked(auth.uid(), ph.user_id))
$$;
revoke execute on function private.can_view_media(text) from public, anon;
grant execute on function private.can_view_media(text) to authenticated;

create policy "photos: kendi klasörüne yükler" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "photos: görebildiği kareyi okur" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and private.can_view_media(name));
