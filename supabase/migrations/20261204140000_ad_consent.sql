-- Reklam ölçümü rıza kaydı (hukuk incelemesi, 2026-12-04): rızanın ispatı için her verme ve geri almada bir satır.
-- Kapsam (reklam ölçümü), tarih-saat, metin sürümü, platform ve kullanıcı kimliği tutulur. Satırlar değiştirilmez.
-- İstemci yalnız record_ad_consent ile yazar; RLS ayrıca kullanıcının yalnız kendi satırını ekleyebilmesini sağlar.
-- Hesap silinince satırlar da silinir (profiles üzerinden cascade).

create table public.ad_consent (
  id           bigint generated always as identity primary key,
  user_id      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  platform     text not null check (platform in ('ios', 'android')),
  granted      boolean not null,
  text_version text not null check (char_length(text_version) between 1 and 32),
  at           timestamptz not null default now()
);
create index ad_consent_user on public.ad_consent (user_id, at desc);

alter table public.ad_consent enable row level security;
revoke all on public.ad_consent from anon, authenticated;
grant insert (platform, granted, text_version) on public.ad_consent to authenticated;
create policy ad_consent_insert_own on public.ad_consent for insert to authenticated
  with check (user_id = (select auth.uid()));

-- İstemcinin tek yolu. Yetkiyi çağıranın kendisiyle çalışır (security invoker): RLS politikası geçerlidir.
create or replace function public.record_ad_consent(p_platform text, p_granted boolean, p_text_version text)
returns void language plpgsql volatile security invoker set search_path = '' as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated' using errcode = '42501';
  end if;
  if p_platform not in ('ios', 'android') or p_granted is null or coalesce(p_text_version, '') = '' then
    raise exception 'bad_request';
  end if;
  insert into public.ad_consent (platform, granted, text_version) values (p_platform, p_granted, p_text_version);
end
$$;

revoke execute on function public.record_ad_consent(text, boolean, text) from public, anon;
grant execute on function public.record_ad_consent(text, boolean, text) to authenticated;
