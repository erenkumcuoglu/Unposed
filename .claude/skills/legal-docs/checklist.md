# Hukuk Metinleri Kontrol Listesi

## Her app için
- [ ] Veri sorumlusu: ticaret sicilindeki tam unvan, adres, iletişim (marka adı yetmez)
- [ ] Toplanan veri kategorileri ve amaçları
- [ ] Hukuki dayanak (açık rıza / sözleşme / hukuki yükümlülük / meşru menfaat)
- [ ] Üçüncü taraf SDK'lar: ad, amaç, veri, sunucu konumu
- [ ] Yurt dışına aktarım var mı; varsa dayanağı (KVKK md.9) — dayanak belli değilse avukat sorusu
- [ ] Saklama süreleri
- [ ] Kullanıcı hakları ve başvuru yolu (pazara göre: KVKK md.11 / GDPR / CCPA)
- [ ] Hesap ve veri silme: uygulama içi yol (App Store zorunluluğu) + uygulama dışı URL (Google Play zorunluluğu)
- [ ] Çerez / takip (web varsa), ATT (iOS'ta uygulamalar arası takip varsa)
- [ ] Güvenlik önlemleri: yalnızca doğrulanabilenler
- [ ] Güncelleme ve bildirim yöntemi
- [ ] Yetkili mahkeme maddesi tüketicinin emredici haklarını saklı tutuyor

## Pazara göre
- TR → KVKK aydınlatma metni ayrı belge; açık rıza metni aydınlatmadan ayrı; VERBIS durumu avukata sorulur
- EU → GDPR hakları, AB temsilcisi (md.27) gerekli mi, dijital rıza yaşı ülkeye göre 13-16 (md.8)
- US-CA → CCPA/CPRA hakları; eşiklerin altındaysak paragraf çıkar (avukata sor)

## Profile göre
- Abonelik → ayrı "Abonelik Koşulları": otomatik yenileme, 24 saat kuralı, iptal yolu (iOS/Android), deneme süresi, iade (mağazaya atıf), cayma hakkı sorusu
- Reklam → reklam ağları, kişiselleştirme ve opt-out
- Konum / sağlık / finans / biyometrik → özel nitelikli veri uyarısı, ayrı açık rıza (risk: yüksek)
- Kullanıcı içeriği (UGC) → içerik kuralları, şikâyet ve kaldırma süreci, kullanıcı engelleme
- AI özellikleri → hangi verinin model sağlayıcısına gittiği, eğitimde kullanılıp kullanılmadığı, çıktı uyarısı
- 13 yaş altı → DUR, avukata yönlendir
- 13-17 yaş → metni üret, veli rızası ve dijital rıza yaşı için avukat sorusu ekle

## Mağaza beyanları (`store-data-declarations.md`)
- [ ] App Store App Privacy (Used to Track You / Linked to You / Not Linked to You)
- [ ] Google Play Data Safety (toplanan / paylaşılan / şifreleme / silme talebi / hesap silme URL'si)
- [ ] iOS gizlilik manifesti (`PrivacyInfo.xcprivacy`) beyanlarla tutarlı
- [ ] ATT izin metni (`NSUserTrackingUsageDescription`) — takip varsa
- [ ] Yaş derecelendirme anketleri profildeki `audience.min_age` ile tutarlı
- [ ] Gizlilik politikası URL'si yayında ve erişilebilir

## Çıktı temizliği
- [ ] Hiçbir dosyada `{{...}}` yer tutucusu ya da `<!-- ... -->` yönerge notu kalmadı
- [ ] Her dosyanın ilk satırı durum satırı
- [ ] "AVUKATA SOR" notlarının tamamı açık sorular listesine taşındı
