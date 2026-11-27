---
name: legal-docs
description: Bir Omega uygulaması için gizlilik politikası, kullanım şartları, KVKK aydınlatma metni, abonelik koşulları ve App Store "Privacy Nutrition Label" / Google Play "Data Safety" beyanlarını app-profile.yaml'dan üretir veya günceller. Hukuk metni, gizlilik, KVKK, GDPR, veri beyanı, terms, privacy geçtiğinde kullan.
---
# Legal Docs

Bu skill app'e özel hukuk metinlerini **tek kaynaktan (app-profile.yaml)** üretir. Metinler taslaktır; yayın öncesi avukat onayı zorunludur.

## Adımlar
1. Proje kökündeki `app-profile.yaml` dosyasını oku ve aşağıdaki **ön kontrolü** yap.
2. `checklist.md` dosyasını oku ve profile göre hangi bölümlerin gerektiğini belirle.
3. Bu skill'in `templates/` klasöründeki şablonları kullanarak app kökündeki (`app-profile.yaml`'ın bulunduğu klasör) `legal/` klasörüne yaz (`<dil>` = profildeki `languages` listesinin her öğesi):
   - `legal/privacy-policy.<dil>.md` ← `templates/privacy-policy.md`
   - `legal/terms-of-use.<dil>.md` ← `templates/terms-of-use.md`
   - `legal/kvkk-aydinlatma.tr.md` ← `templates/kvkk-aydinlatma.md` (markets içinde TR varsa)
   - `legal/subscription-terms.<dil>.md` ← `templates/subscription-terms.md` (monetization abonelik içeriyorsa)
   - `legal/store-data-declarations.md` ← `templates/store-data-declarations.md` (App Store + Google Play formlarına girilecek cevaplar)
4. Her dosyanın en üstüne durum satırı (tek biçim, her yerde aynı): `DURUM: TASLAK — avukat onayı bekliyor | Profil sürümü: <profile_date>`
5. `legal/CHANGELOG.md` dosyasına neyin neden değiştiğini ekle.
6. Sonunda avukata sorulacak açık soruları listele (şablonlardaki `AVUKATA SOR` notları + profilde boş kalan isteğe bağlı hukuk alanları).

## Ön kontrol (atlanamaz)
**Zorunlu alanlar:** `app.name`, `company.legal_name`, `company.address`, `data.collected`, `data.third_party_sdks`, `data.deletion_method`, `markets`, `languages`, `monetization.model`, `support.email`.

- `company.legal_name` yalnızca ticaret sicilindeki **tam unvan** ise dolu sayılır. Boşsa, yalnızca marka adıysa ("Omega Dijital" gibi) ya da şirket türü eki (A.Ş., Ltd. Şti. vb.) taşımıyorsa **eksik** say.
- `data.collected` ve `data.third_party_sdks` gerçekten boşsa (hiç veri / hiç SDK yok) bunun doğru olduğu açıkça teyit edilmeli; teyitsiz boş liste eksik sayılır.
- **Eksik varsa:** hiçbir metin üretme ve tahminle doldurma. Eksik alanları listele ve dur.
  - Bu skill'i beyin yürütüyorsa: eksikleri Eren'e sor, cevaplar profile yazıldıktan sonra devam et.
  - `legal-reviewer` ajanı yürütüyorsa: eksik listesini beyne döndür; Eren'e beyin sorar.
- **Koşullu zorunlular** (eksikse aynı şekilde dur):
  - markets içinde TR → `company.kvkk_contact`
  - monetization abonelik içeriyor → `monetization.products` (dönem, deneme süresi) ve `monetization.payment_provider`
  - Android yayını var ve `data.account_required: true` → `data.deletion_url`
  - `data.ai_features` dolu → her öğede `provider`, `data_sent`, `used_for_training`
- **Boş kalabilir, ama avukat sorusuna dönüşür:** `company.verbis_registered`, `company.eu_representative` (EU varsa), `data.transfer_basis` (yurt dışı aktarım varsa), `company.legal_reviewer`.

## Kurallar
- `markets` içindeki her ülke/bölge için yasal çerçeveyi ekle (TR → KVKK, EU → GDPR, US-CA → CCPA/CPRA); metin dili `languages` alanından gelir.
- **Yaş:** `audience.min_age` 13'ün altındaysa dur ve kullanıcıyı uyar (COPPA / çocuk verisi özel rejim). 13-17 arasındaysa metni üret ama avukat sorusu ekle: AB'de dijital rıza yaşı üye ülkeye göre 13-16 arasında değişir (GDPR md.8); Türkiye'de 18 yaş altı için veli/vasi rızası gerekip gerekmediği avukata sorulur.
- **Yurt dışı aktarım:** SDK tablosunda Türkiye dışı `region` varsa `data.transfers_abroad` `true` olmalı; değilse tutarsızlığı raporla. Aktarım dayanağını (KVKK md.9) kendin seçme; profildeki `transfer_basis` yoksa avukat sorusu yaz.
- **Özel nitelikli veri:** `data.sensitive_categories` doluysa ayrı açık rıza akışı gerektiğini risk notu olarak yaz (yüksek).
- **Aydınlatma ≠ rıza:** KVKK aydınlatma metni ile açık rıza metni ayrı tutulur; aydınlatma metnine rıza beyanı gömme.
- **Yetkili mahkeme:** `company.jurisdiction` maddesi tüketicinin kendi ülkesindeki emredici haklarını kaldırmaz; AB/ABD pazarı varsa avukat sorusu ekle.
- SDK listesindeki her üçüncü tarafın adını, amacını ve veri kategorisini tablo olarak yaz.
- Şablonlardaki `<!-- KOŞUL: ... -->` notları yönergedir: koşul sağlanmıyorsa bölümü çıkar, sağlanıyorsa notu silip bölümü doldur. Çıktıda yönerge notu ve `{{...}}` yer tutucusu kalmamalı.
- Metinleri sade dille yaz; aynı şeyi iki kez söyleme.
- Hiçbir metin için "hukuken yeterlidir" deme.
