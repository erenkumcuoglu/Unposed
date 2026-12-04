# Karar Günlüğü — Unposed

Format için: `/decision-log`. Yeni kayıtlar en üste.

## [2026-12-04] Reklam ölçümü: Meta ve TikTok SDK, rıza önce
- **Alan:** teknik / hukuk
- **Karar:** İlk günden reklam başlayacağı için iOS'a Meta (FacebookCore) ve TikTok Business SDK eklendi. SDK'lar yalnızca kullanıcı kayıttan sonraki ön ekranı geçip ATT'de izin verirse başlatılır; reddedilirse hiç başlatılmaz. Otomatik olaylar, reklam kimliği toplama (izin olmadan) ve gelişmiş eşleştirme kapalı. Gönderilen olaylar: uygulama açılışı, kayıt, ilk kare, satın alma (tutar, para birimi). Profil → "Reklam ölçümü" rızayı geri çeker. SKAdNetwork dönüşüm değeri (kayıt 1, ilk kare 2, satın alma 3) rızadan bağımsız. PrivacyInfo: NSPrivacyTracking = true.
- **Gerekçe:** Eren'in kararı (yayın oturumu, 4 Aralık; bu oturumda doğrudan teyit: "Evet, ekle"). Bu, 2026-11-27 teknik yığın kararındaki "Analytics: üçüncü parti yok" ilkesinden sapmadır: kullanım analitiği yine stüdyonun kendi sunucusunda, üçüncü taraf yalnız reklam ölçümü için ve yalnız izin verenlerde.
- **Alternatifler:** Yalnız SKAdNetwork (üçüncü taraf yok, toplu ölçüm); ölçümsüz yayın.
- **Geri dönüş koşulu:** İzin oranı düşük kalır ya da hukuk/mağaza incelemesi sorun çıkarırsa SDK'lar kaldırılır, yalnız SKAdNetwork kalır.
- **Ek (aynı gün, hukuk incelemesi):** Rıza metni `legal/tr/acik-riza-metinleri.md` → "Reklam ölçümü" (sürüm 2026-12-04): iOS ön ekranda kısa metin ve "Ayrıntılar" (tam metin); Android'de tam metin, rıza cümlesi, "Evet, izin veriyorum" / "Hayır"; Profil'de açarken tam metin. Her verme ve geri alma sunucuya yazılır (`public.ad_consent`: kullanıcı, platform, karar, metin sürümü, zaman; hesapla birlikte silinir). Android de aynı tasarımla eklendi (facebook-core, TikTok SDK, AD_ID izni). Geri almada o oturumda gönderim ve TikTok'un ön plan ayar isteği kesilir; sonraki açılışta SDK'lar başlatılmaz. PrivacyInfo amacı DeveloperAdvertising.
- **Durum:** aktif

## [2026-12-04] Görünen adda telefon numarası engeli
- **Alan:** ürün / güvenlik
- **Karar:** Boşluk ve . - _ ( ) + / atıldıktan sonra iki rakam yan yana gelirse ya da toplam rakam 2'yi geçerse ad reddedilir (Unicode rakamlar dahil). Kural sunucuda tetikleyicide, istemcide anlık uyarı.
- **Gerekçe:** Eren'in kararı; ad alanı iletişim bilgisi paylaşma yolu olmasın.
- **Alternatifler:** Yalnız istemci kontrolü.
- **Geri dönüş koşulu:** Gerçek adlarda yanlış red bildirimi gelirse kural gevşetilir.
- **Durum:** aktif

## [2026-11-27] Proje oluşturuldu
- **Alan:** ürün
- **Karar:** Unposed stüdyo şablonundan oluşturuldu.
- **Gerekçe:** —
- **Alternatifler:** —
- **Geri dönüş koşulu:** —
- **Durum:** aktif
