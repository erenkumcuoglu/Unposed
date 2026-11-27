DURUM: TASLAK — avukat onayı bekliyor | Profil sürümü: {{profile_date}}

# {{app.name}} — Mağaza Veri Beyanları

Son güncelleme: {{date}}

<!-- Bu dosya kullanıcıya yayınlanmaz; App Store Connect ve Google Play Console formlarını dolduran kişi içindir. Her cevap app-profile.yaml ve koddaki SDK'larla tutarlı olmalı. Mağaza formlarındaki kategori adları zamanla değişir: doldurmadan önce güncel formu aç, burada karşılığı olmayan ya da yeni eklenmiş bir kategori görürsen "MANUEL — formda kontrol et" diye işaretle. -->

## 1. Kaynak eşlemesi
Her veri kalemi ve her SDK için tek satır. Beyanların tamamı bu tablodan türetilir.

| Kaynak (profil kalemi / SDK) | Veri | Kullanıcıyla ilişkili mi | Takip için mi | Amaç | Üçüncü tarafla paylaşılıyor mu |
|---|---|---|---|---|---|
{{#data.collected}}| {{type}} | | | {{purpose}} | |
{{/data.collected}}
{{#data.third_party_sdks}}| SDK: {{name}} | {{data}} | | | {{purpose}} | |
{{/data.third_party_sdks}}

<!-- Boş sütunları SDK'nın kendi gizlilik belgesine (ve varsa gizlilik manifestine) bakarak doldur; bilmediğini tahmin etme, "MANUEL" yaz. Kodda olup profilde olmayan SDK varsa burada değil, tutarsızlık raporunda belirt ve dur. -->

## 2. App Store — App Privacy
Her veri türü için: toplanıyor mu, kullanıcıya bağlı mı ("Linked to You"), takip için kullanılıyor mu ("Used to Track You"), hangi amaçla.

| Apple veri türü | Toplanıyor | Kullanıcıya bağlı | Takip | Amaç(lar) |
|---|---|---|---|---|
| Contact Info (ad, e-posta, telefon, adres) | | | | |
| Health & Fitness | | | | |
| Financial Info | | | | |
| Location (hassas / yaklaşık) | | | | |
| Sensitive Info | | | | |
| Contacts | | | | |
| User Content (fotoğraf, ses, mesaj, destek içeriği) | | | | |
| Browsing History | | | | |
| Search History | | | | |
| Identifiers (kullanıcı kimliği, cihaz kimliği) | | | | |
| Purchases | | | | |
| Usage Data (ürün etkileşimi, reklam verisi) | | | | |
| Diagnostics (çökme, performans) | | | | |
| Other Data | | | | |

Amaç seçenekleri: Third-Party Advertising · Developer's Advertising or Marketing · Analytics · Product Personalization · App Functionality · Other Purposes.

- Hiçbir satır "evet" değilse beyan: **Data Not Collected**. Bunu yalnızca hiçbir SDK veri toplamıyorsa seç.
- "Takip" = veriyi başka şirketlerin verisiyle reklam/ölçüm amacıyla birleştirmek ya da veri simsarıyla paylaşmak. Herhangi bir satırda "evet" ise ATT izni zorunludur (aşağıda §4).
- Gizlilik politikası URL'si: <yayındaki adres>

## 3. Google Play — Data Safety
| Soru | Cevap |
|---|---|
| Uygulama kullanıcı verisi topluyor veya paylaşıyor mu? | |
| Toplanan tüm veriler aktarım sırasında şifreleniyor mu? | |
| Kullanıcı verilerinin silinmesini talep edebiliyor mu? | |
| Hesap silme sayfası (uygulama dışından erişilen URL) | {{data.deletion_url}} |

Her veri türü için:

| Google veri türü | Toplanıyor | Paylaşılıyor | Geçici işleme mi | Zorunlu / isteğe bağlı | Amaç(lar) |
|---|---|---|---|---|---|
| Konum | | | | | |
| Kişisel bilgiler (ad, e-posta, kullanıcı kimliği…) | | | | | |
| Finansal bilgiler (satın alma geçmişi…) | | | | | |
| Sağlık ve fitness | | | | | |
| Mesajlar | | | | | |
| Fotoğraflar ve videolar | | | | | |
| Ses dosyaları | | | | | |
| Dosyalar ve dokümanlar | | | | | |
| Takvim | | | | | |
| Kişiler | | | | | |
| Uygulama etkinliği | | | | | |
| Web'de gezinme | | | | | |
| Uygulama bilgileri ve performansı (çökme, tanılama) | | | | | |
| Cihaz veya diğer kimlikler | | | | | |

Amaç seçenekleri: Uygulama işlevselliği · Analiz · Geliştirici iletişimi · Reklam veya pazarlama · Sahtekârlık önleme, güvenlik ve uyumluluk · Kişiselleştirme · Hesap yönetimi.

- "Paylaşım" = verinin üçüncü tarafa aktarılması. Bizim adımıza işleyen hizmet sağlayıcıya aktarım Google'ın tanımında paylaşım sayılmayabilir; her SDK için ayrı değerlendir, emin değilsen "MANUEL".
- `data.account_required: true` ise hesap silme URL'si zorunludur; boşsa bu beyan tamamlanamaz.

## 4. iOS — takip izni ve gizlilik manifesti
| Kalem | Değer |
|---|---|
| ATT gerekli mi (profil: `data.tracking_across_apps`) | {{data.tracking_across_apps}} |
| `NSUserTrackingUsageDescription` metni (ATT gerekliyse) | |
| `PrivacyInfo.xcprivacy` uygulamada mevcut mu | |
| `NSPrivacyTracking` değeri | |
| `NSPrivacyTrackingDomains` | |
| `NSPrivacyCollectedDataTypes` §2 tablosuyla aynı mı | |
| `NSPrivacyAccessedAPITypes` (gerekçe kodu isteyen API'ler: UserDefaults, dosya zaman damgası, sistem açılış süresi, disk alanı, etkin klavye) | |
| Üçüncü taraf SDK'ların kendi manifestleri ve imzaları | |

<!-- ATT metni iznin neden istendiğini sade dille söylemeli; "daha iyi deneyim" gibi belirsiz ifade ret sebebidir. Gerekçe kodu isteyen API listesi Apple tarafından güncellenir; güncel listeyi Apple belgelerinden teyit et. Koda erişimin yoksa bu tabloyu "MANUEL" bırak. -->

## 5. Yaş derecelendirmesi ve içerik
| Kalem | Değer |
|---|---|
| Hedef yaş (profil: `audience.min_age`) | {{audience.min_age}} |
| App Store yaş derecelendirme anketi cevapları | |
| Google Play içerik derecelendirme (IARC) anketi cevapları | |
| Google Play hedef kitle ve içerik beyanı | |
| Kullanıcı içeriği (UGC) var mı (profil: `data.user_generated_content`) | {{data.user_generated_content}} |
| Yapay zekâ ile üretilen içerik var mı | |
| Reklam içeriyor mu | |

<!-- Yaş derecelendirmesi profildeki min_age ve gizlilik politikasındaki "Çocuklar" bölümüyle çelişmemeli. Çelişki varsa raporla. -->

## 6. Tutarlılık kontrolü
- [ ] §1'deki her satır gizlilik politikasının 2. ve 3. bölümlerinde geçiyor
- [ ] §2 ve §3 aynı veri için aynı cevabı veriyor (toplanıyor / paylaşılıyor / amaç)
- [ ] Koddaki SDK listesi = profildeki `data.third_party_sdks`
- [ ] ATT cevabı = `data.tracking_across_apps` = gizlilik politikası 6. bölüm
- [ ] Hesap silme: uygulama içi yol çalışıyor, Play için URL yayında
