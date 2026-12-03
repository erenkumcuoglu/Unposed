-- Zamanlanmış işler (pg_cron → edge function) artık servis anahtarı taşımaz; Eren'in elle girmesi gereken bir şey yok.
-- Göç Vault'a rastgele bir iç belirteç (unposed_cron_token) ve fonksiyon adresini (unposed_functions_url) yazar.
-- Cron isteği x-cron-token başlığıyla gider; purge-media, kpi-nightly ve push-send belirteci verify_cron_token ile doğrular.
-- Adres bulut projesinindir; yerelde seed.sql adresi yerel ağ geçidine çevirir.
-- Kesin cayma cümlesi (kullanıcı sözleşmesi md. 13.9; avukat onaylı, 2026-12-03).

do $$
begin
  if not exists (select 1 from vault.secrets where name = 'unposed_cron_token') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'unposed_cron_token',
                                'pg_cron → edge function iç belirteci (Unposed)');
  end if;
  if not exists (select 1 from vault.secrets where name = 'unposed_functions_url') then
    perform vault.create_secret('https://fudpuejulawmggpfuttw.supabase.co/functions/v1', 'unposed_functions_url',
                                'Unposed edge function adresi');
  end if;
end
$$;

create or replace function private.invoke_function(p_name text)
returns void language plpgsql volatile security definer set search_path = '' as $$
declare
  v_url text;
  v_token text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'unposed_functions_url';
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'unposed_cron_token';
  if v_url is null or v_token is null then
    return;
  end if;
  perform net.http_post(
    url := rtrim(v_url, '/') || '/' || p_name,
    headers := jsonb_build_object('x-cron-token', v_token, 'Content-Type', 'application/json'),
    body := '{}'::jsonb);
end
$$;

create or replace function private.invoke_media_purge()
returns void language sql volatile security definer set search_path = '' as $$
  select private.invoke_function('purge-media')
$$;

-- Edge function'lar (servis istemcisiyle) gelen belirteci doğrular. Belirteç fonksiyon ortamına girmez.
create or replace function public.verify_cron_token(p_token text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_token is not null and p_token = (select decrypted_secret from vault.decrypted_secrets
                                                     where name = 'unposed_cron_token'), false)
$$;

revoke execute on function private.invoke_function(text), private.invoke_media_purge() from public, anon, authenticated;
revoke execute on function public.verify_cron_token(text) from public, anon, authenticated;
grant execute on function public.verify_cron_token(text) to service_role;

update public.app_config set
  value = to_jsonb('Kredi, satın alma onaylandığı anda hesabına tanımlanan dijital içeriktir; Mesafeli Sözleşmeler Yönetmeliği m.15/1-ğ uyarınca cayma hakkı yoktur.'::text),
  note = 'Ödeme ekranındaki ön bilgilendirme; kullanıcı sözleşmesi md. 13.9 ile aynı (avukat onaylı, 2026-12-03)'
where key = 'purchase_notice';
