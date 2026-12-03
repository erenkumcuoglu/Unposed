# Unposed iOS — geliştirme

SwiftUI, en düşük iOS 18. Sunucu: `../supabase` (yerel Supabase). Ürün kuralları `../docs/decisions.md`, tasarım kaynağı `../prototype/index.html`.

## Yerelde çalıştırma
1. Docker Desktop açık olsun.
2. Yerel sunucu ve tohum veri (ilk kez ya da kareler 24 saati doldurunca):
   ```bash
   cd apps/unposed && supabase start && supabase db reset && ./supabase/scripts/seed-media.sh
   ```
3. `ios/Unposed.xcodeproj` dosyasını Xcode'da aç, bir iPhone simülatörü seç, Çalıştır (⌘R).
4. Simülatörde konum: Features → Location → Custom Location (ör. 41.01, 28.98 İstanbul).
5. Girişte **Geliştirici girişi**ne dokun (yalnızca hata ayıklama derlemesinde var).

Sunucu kuralları testi: `supabase test db`

## Geçici olanlar
- **Geliştirici girişi** (`SignInView.swift`, `#if DEBUG`): yerel Supabase'te anonim oturum. Apple ve Google girişi bağlanınca silinir. Bulut projede anonim giriş kapalı kalmalı.
- **Simülatör örnek karesi** (`FramePipeline.swift`, `#if targetEnvironment(simulator)`): simülatörde kamera olmadığı için. Gerçek cihazda hiç derlenmez.
- **Tohum kişiler** (`supabase/seed.sql`): prototipteki örnek kişiler; Zeynep, Elif Naz ve Deniz yeni paylaşılan her kareyi beğenir (yalnızca yerel tetikleyici), böylece eşleşme denenebilir.
- **Paket kimliği** yayında `social.revolutions.unposed` (Revolution ekibi H742FD54V9); hata ayıklamada `social.revolutions.unposed.dev`.
- **Deneme satın alması** (`dev_purchase`): mağaza (App Store + RevenueCat, #18) bağlanana kadar kredi paketleri yalnızca yerelde, ödeme alınmadan bakiyeye yazılır. Sunucuda `app_config.dev_purchases` yalnızca `seed.sql` ile açılır; bulutta kapalı kalır ve ödeme duvarı "mağaza bağlantısından sonra açılacak" der. Gösterilen fiyatlar `credit_packs.example_price` (örnek).

## Denemek için
- **Sohbet:** Kare paylaş, akışta Zeynep'i beğen → eşleşme → "Sohbete başla". Karşı tarafın yanıtını denemek için yerel veritabanına mesaj ekle; sohbet ekranı gerçek zamanlı yenilenir.
- **Kota ve kredi:** Günde 5 ücretsiz mesaj, sonrası mesaj başı kredi; eşleşmeden ilk mesaj 2 kredi (hepsi örnek, `app_config`). Kredi yetmezse ödeme duvarı ilgili sayfada açılır.
- **Haklar:** Akış başlığında şehir çipi (günde bir ücretsiz) ve filtre; Profil'de öne çıkar ve süreyi uzat.

## Yapı
- `Unposed/App` uygulama durumu ve yönlendirme · `Core` sunucu istemcisi, modeller, medya · `Design` renk, yazı, buton, çip, cam alt bar · `Features/*` ekranlar.
- Ayarlar `Config/*.xcconfig` dosyalarında; proje dosyası boş tutulur. Dosya eklemek için klasöre koymak yeter (Xcode klasörü kendisi izler).
- Kredi bedelleri ve kotalar kodda yok: `public.app_config` tablosundan gelir (değerler örnek).
