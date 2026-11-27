DURUM: TASLAK — avukat onayı bekliyor | Profil sürümü: {{profile_date}}

# {{app.name}} Gizlilik Politikası

Son güncelleme: {{date}}

## 1. Biz kimiz
{{company.legal_name}} ("biz"), {{app.name}} uygulamasının veri sorumlusudur.
- Adres: {{company.address}}
- İletişim: {{support.email}}
<!-- KOŞUL: company.mersis_no doluysa "MERSİS No: ..." satırı ekle. -->
<!-- KOŞUL: markets EU içeriyor ve company.eu_representative doluysa "AB temsilcimiz: ..." satırı ekle. Boşsa AVUKATA SOR: GDPR md.27 kapsamında AB temsilcisi gerekli mi? -->

## 2. Hangi verileri topluyoruz ve neden
| Veri | Amaç | Hukuki dayanak | Saklama süresi |
|---|---|---|---|
{{#data.collected}}| {{type}} | {{purpose}} | {{legal_basis}} | {{retention}} |
{{/data.collected}}

<!-- KOŞUL: data.account_required false ise "Uygulamayı hesap oluşturmadan kullanabilirsiniz." cümlesini ekle. -->
<!-- KOŞUL: data.sensitive_categories doluysa her kategori için ayrı alt başlık aç: hangi veri, neden gerekli, açık rızanın nerede alındığı ve nasıl geri alınacağı. Risk notu: yüksek. -->

## 3. Üçüncü taraflar
Verilerinizi aşağıdaki hizmet sağlayıcılarla, yalnızca belirtilen amaçla paylaşırız. Verilerinizi satmayız.

| Sağlayıcı | Amaç | Paylaşılan veri | Konum |
|---|---|---|---|
{{#data.third_party_sdks}}| {{name}} | {{purpose}} | {{data}} | {{region}} |
{{/data.third_party_sdks}}

## 4. Yurt dışına veri aktarımı
<!-- KOŞUL: data.transfers_abroad true ise ya da SDK tablosunda Türkiye dışı konum varsa. Yoksa bölümü çıkar ve sonraki başlıkları yeniden numarala. -->
Yukarıdaki sağlayıcılardan bazılarının sunucuları Türkiye dışındadır; bu nedenle verileriniz şu ülkelere/bölgelere aktarılır: <tablodaki Türkiye dışı konumlar>.
Aktarımın dayanağı: {{data.transfer_basis}}
<!-- AVUKATA SOR: KVKK md.9 (2024 değişikliği sonrası) kapsamında her sağlayıcı için aktarım dayanağı nedir — yeterlilik kararı, standart sözleşme (ve Kurul'a bildirim), yoksa istisnai hal mi? EU pazarı varsa GDPR Bölüm V (SCC) ayrıca belirtilmeli mi? transfer_basis boşsa bu cümleyi yazma, soruyu listeye ekle. -->

## 5. Ödeme ve abonelik bilgileri
<!-- KOŞUL: monetization.model ücretli bir model ise (subscription, one_time, freemium_iap, hybrid). -->
Satın alımlar {{monetization.payment_provider}} ve ilgili uygulama mağazası (Apple App Store / Google Play) üzerinden yapılır. Kart bilgilerinizi biz görmeyiz ve saklamayız. Bize yalnızca satın alma durumu (ürün, tarih, yenileme/iptal durumu) ulaşır; bunu aboneliğinizi tanımak ve destek vermek için kullanırız.

## 6. Reklam ve uygulamalar arası takip
<!-- KOŞUL: data.tracking_across_apps true ya da monetization.ads_networks dolu ise. İkisi de değilse bölüm yerine tek cümle: "Sizi diğer şirketlerin uygulama ve sitelerinde takip etmiyoruz." -->
- Reklam ağları: {{monetization.ads_networks}}
- iOS'ta sizi diğer şirketlerin uygulama ve sitelerinde takip etmek için önce izninizi isteriz (App Tracking Transparency). İzin vermezseniz reklam kimliğiniz paylaşılmaz; uygulamayı kullanmaya devam edebilirsiniz.
- İzninizi Ayarlar > Gizlilik ve Güvenlik > Takip bölümünden; Android'de Ayarlar > Google > Reklamlar bölümünden değiştirebilirsiniz.

## 7. Yapay zekâ özellikleri
<!-- KOŞUL: data.ai_features dolu ise. -->
| Sağlayıcı | Gönderilen veri | Model eğitiminde kullanılıyor mu |
|---|---|---|
{{#data.ai_features}}| {{provider}} | {{data_sent}} | {{used_for_training}} |
{{/data.ai_features}}

Yapay zekâ çıktıları hatalı olabilir; önemli kararlar için tek başına dayanak almayın.
<!-- AVUKATA SOR: Yapay zekâ çıktısı kullanıcı hakkında hukuki ya da benzer önemde sonuç doğuruyor mu (GDPR md.22 / KVKK md.11-g)? -->

## 8. Verilerinizi nasıl koruyoruz
Verileriniz aktarım sırasında şifrelenir; erişim, görevi gereği ihtiyacı olan kişilerle sınırlıdır. Hiçbir sistem tamamen güvenli değildir; bir ihlal sizi etkilerse yasal süreler içinde bilgilendiririz.
<!-- Yalnızca doğrulanabilen önlemleri yaz; kodda/altyapıda teyit edemediğin güvenlik iddiası ekleme. -->

## 9. Haklarınız
Haklarınızı kullanmak için {{support.email}} adresine yazabilirsiniz. Talebinizi en geç 30 gün içinde yanıtlarız.

<!-- KOŞUL: markets TR içeriyorsa -->
**Türkiye (KVKK md.11).** Şunları isteme hakkınız vardır:
- Verilerinizin işlenip işlenmediğini öğrenmek ve işlenmişse bilgi almak
- İşleme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenmek
- Verilerinizin yurt içinde veya yurt dışında aktarıldığı üçüncü kişileri bilmek
- Eksik veya yanlış işlenen verilerin düzeltilmesini istemek
- Verilerinizin silinmesini veya yok edilmesini istemek
- Düzeltme ve silme işlemlerinin, verilerin aktarıldığı üçüncü kişilere bildirilmesini istemek
- Yalnızca otomatik sistemlerle yapılan analiz sonucunda aleyhinize çıkan bir sonuca itiraz etmek
- Kanuna aykırı işleme nedeniyle uğradığınız zararın giderilmesini talep etmek

Başvuru adresi: {{company.kvkk_contact}}. Yanıtımız sizi tatmin etmezse Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz.

<!-- KOŞUL: markets EU içeriyorsa -->
**Avrupa Birliği / AEA (GDPR).** Verilerinize erişme, düzeltme, silme, işlemeyi kısıtlama, verilerinizi taşıma, işlemeye itiraz etme ve yalnızca otomatik işlemeye dayalı kararlara tabi olmama haklarınız vardır. Rızaya dayalı işlemelerde rızanızı dilediğiniz zaman geri alabilirsiniz. Bulunduğunuz ülkenin veri koruma otoritesine şikâyet edebilirsiniz.

<!-- KOŞUL: markets US ya da US-CA içeriyorsa -->
**Kaliforniya (CCPA/CPRA).** Hangi kişisel bilgilerin toplandığını öğrenme, silinmesini ve düzeltilmesini isteme, bilgilerinizin satışına veya paylaşılmasına karşı çıkma ve hassas bilgilerin kullanımını sınırlama haklarınız vardır. Bu hakları kullandığınız için size farklı davranmayız.
<!-- AVUKATA SOR: CCPA eşikleri (gelir / kayıt sayısı) açısından kapsamda mıyız? Kapsam dışıysak bu paragraf çıkarılır. -->

## 10. Hesap ve verilerin silinmesi
Hesabınızı ve verilerinizi uygulama içinden silebilirsiniz: {{data.deletion_method}}
<!-- KOŞUL: data.deletion_url doluysa "Uygulamayı kaldırdıysanız şu sayfadan da talep edebilirsiniz: ..." ekle. -->
Silme talebinden sonra verileriniz, yasal olarak saklamak zorunda olduklarımız dışında silinir veya anonim hâle getirilir. Aktif bir aboneliğiniz varsa hesabı silmek aboneliği iptal etmez; aboneliği mağaza hesabınızdan ayrıca iptal etmeniz gerekir.

## 11. Çocuklar
{{app.name}} {{audience.min_age}} yaş altı kullanıcılara yönelik değildir ve bu yaşın altındaki kişilerden bilerek veri toplamayız. Böyle bir veri topladığımızı fark edersek sileriz.
<!-- AVUKATA SOR (min_age 18'den küçükse): AB'de dijital rıza yaşı üye ülkeye göre 13-16 (GDPR md.8); Türkiye'de 18 yaş altı için veli/vasi rızası gerekir mi? -->

## 12. Değişiklikler
Bu politikayı güncellediğimizde uygulama içinde bildiririz; önemli değişikliklerde yürürlüğe girmeden önce haber veririz. Güncel sürüm her zaman bu sayfadadır.

## 13. İletişim
{{company.legal_name}} — {{company.address}} — {{support.email}}
