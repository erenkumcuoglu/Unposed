---
name: release-checklist
description: Bir Omega uygulamasının sürüm yayını öncesi kontrol listesini çalıştırır (teknik, hukuk, mağaza, analytics, destek hazırlığı) ve eksikleri raporlar. Yayın, release, sürüm, submit, mağazaya gönder geçtiğinde kullan.
---
# Release Checklist

Her maddeyi projede kontrol et; kanıt (dosya yolu / komut çıktısı) göster. Kontrol edemediklerini "MANUEL" olarak işaretle.

## Teknik
- [ ] Sürüm ve build numarası artırıldı
- [ ] Testler geçiyor
- [ ] Crash raporlama aktif, debug log'ları kapalı
- [ ] API anahtarları koda gömülü değil

## Hukuk (legal-docs)
- [ ] `app-profile.yaml` → `company.legal_name` ticaret sicilindeki tam unvan (marka adı değil), `company.address` dolu
- [ ] `legal/` metinleri güncel; son SDK değişikliği yansıtılmış; içlerinde `{{...}}` ya da yönerge notu kalmamış
- [ ] Avukat onayı alındı: `legal/` dosyalarının durum satırı artık "TASLAK" değil, onay tarihi `legal/CHANGELOG.md`'de (MANUEL)
- [ ] Gizlilik politikası URL'si yayında
- [ ] Mağaza veri beyanları (`legal/store-data-declarations.md`) kodla ve mağaza formlarıyla tutarlı
- [ ] iOS: `PrivacyInfo.xcprivacy` mevcut; toplanan veri türleri ve gerekçe kodu isteyen API'ler beyan edilmiş; üçüncü taraf SDK manifestleri dâhil
- [ ] iOS: uygulamalar arası takip varsa ATT izni isteniyor ve `NSUserTrackingUsageDescription` metni dolu; takip yoksa izin istenmiyor
- [ ] Yaş derecelendirmesi: App Store ve Google Play anketleri güncel, `audience.min_age` ile tutarlı
- [ ] Uygulama içi hesap silme çalışıyor
- [ ] Android: hesap silme URL'si (`data.deletion_url`) yayında ve Play Console'a girilmiş

## Monetizasyon
- [ ] Paywall metinleri: fiyat, dönem, otomatik yenileme, iptal bilgisi görünür
- [ ] Satın alımı geri yükle butonu var
- [ ] Sandbox/test satın alımları denendi

## Analytics
- [ ] `studio-standards` analytics şemasındaki zorunlu event'ler tetikleniyor

## Mağaza (store-listing)
- [ ] Release notes yazıldı (tüm diller)
- [ ] Yeni özellik varsa ekran görüntüleri güncel

## Destek (support-kb)
- [ ] Yeni özellik için SSS/makro eklendi

Sonuç: GEÇTİ / KALDI ve engelleyici maddeler. Sonucu `docs/decisions.md`'ye ekleme önerisi yap.
