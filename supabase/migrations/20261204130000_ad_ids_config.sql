-- Reklam ölçümü kimlikleri sunucudan da okunabilsin (yayın oturumu, 2026-12-04): TikTok uygulama kaydı yayındaki bir
-- uygulama isteyebilir; değerler yayından sonra gelince yeni derleme gerekmesin. Derlemedeki değer boşsa bunlar kullanılır.
-- Yalnız herkese açık istemci değerleri (uygulamaya zaten gömülen türden); gizli anahtar girilmez.
insert into public.app_config (key, value, note) values
  ('meta_app_id', 'null', 'Meta App ID (herkese açık). Derlemedeki META_APP_ID boşsa uygulama bunu kullanır'),
  ('meta_client_token', 'null', 'Meta Client Token (herkese açık istemci değeri). Derlemedeki değer boşsa kullanılır'),
  ('tiktok_app_id', 'null', 'TikTok App ID. Derlemedeki TIKTOK_APP_ID boşsa kullanılır'),
  ('tiktok_sdk_token', 'null', 'TikTok SDK erişim belirteci (uygulamaya gömülen istemci belirteci). Derlemedeki değer boşsa kullanılır')
on conflict (key) do nothing;
