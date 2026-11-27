DURUM: TASLAK — avukat onayı bekliyor | Profil sürümü: {{profile_date}}

# {{app.name}} — Kişisel Verilerin İşlenmesine İlişkin Aydınlatma Metni

Son güncelleme: {{date}}

<!-- Bu metin KVKK md.10'daki aydınlatma yükümlülüğü içindir ve yalnızca bilgilendirir. Açık rıza beyanı bu metne gömülmez; rıza gereken işlemeler için ayrı bir rıza metni ve ayrı bir onay adımı gerekir. Yalnızca markets TR içeriyorsa üretilir. -->

## 1. Veri sorumlusu
6698 sayılı Kişisel Verilerin Korunması Kanunu ("KVKK") uyarınca kişisel verileriniz, veri sorumlusu sıfatıyla {{company.legal_name}} tarafından işlenmektedir.
- Adres: {{company.address}}
- Başvuru adresi: {{company.kvkk_contact}}
<!-- KOŞUL: company.mersis_no doluysa "MERSİS No: ..." satırı ekle. -->
<!-- AVUKATA SOR: VERBIS kaydı gerekli mi, yapıldı mı? (profil: company.verbis_registered = {{company.verbis_registered}}) -->

## 2. İşlenen veriler, amaçlar ve hukuki sebepler
| Veri | İşleme amacı | Hukuki sebep (KVKK md.5) | Saklama süresi |
|---|---|---|---|
{{#data.collected}}| {{type}} | {{purpose}} | {{legal_basis}} | {{retention}} |
{{/data.collected}}

<!-- Hukuki sebebi KVKK md.5'teki ifadeyle yaz: açık rıza / sözleşmenin kurulması veya ifası / hukuki yükümlülük / meşru menfaat vb. Profildeki legal_basis genel bir ifadeyse ("Sözleşme") md.5'teki karşılığına çevir; emin değilsen AVUKATA SOR. -->
<!-- KOŞUL: data.sensitive_categories doluysa ayrı tablo: özel nitelikli veri, amaç, hukuki sebep (KVKK md.6). Bu veriler için açık rızanın ayrıca alındığını belirt. Risk notu: yüksek. -->

## 3. Verilerin toplanma yöntemi
Verileriniz; uygulamayı kullanırken doğrudan sizin girmenizle, cihazınızdan otomatik yollarla ve aşağıda sayılan hizmet sağlayıcılar aracılığıyla, elektronik ortamda toplanır.
<!-- Yalnızca gerçekten kullanılan yöntemleri bırak (form girişi, cihaz/SDK otomatik toplama, mağazadan gelen satın alma bildirimi vb.). -->

## 4. Verilerin aktarıldığı taraflar ve aktarım amacı
| Alıcı | Aktarım amacı | Aktarılan veri | Konum |
|---|---|---|---|
{{#data.third_party_sdks}}| {{name}} | {{purpose}} | {{data}} | {{region}} |
{{/data.third_party_sdks}}

Yasal bir yükümlülük gereği yetkili kamu kurumlarıyla da paylaşım yapılabilir.

## 5. Yurt dışına aktarım
<!-- KOŞUL: data.transfers_abroad true ise ya da tabloda Türkiye dışı konum varsa. Yoksa bölümü çıkar. -->
Yukarıdaki alıcılardan sunucusu yurt dışında olanlara verileriniz KVKK md.9 kapsamında aktarılır. Aktarımın dayanağı: {{data.transfer_basis}}
<!-- AVUKATA SOR: Her alıcı için md.9'daki hangi yol kullanılıyor (yeterlilik kararı / standart sözleşme ve Kurul'a bildirim / bağlayıcı şirket kuralları / istisnai hal)? Dayanak açık rıza ise aydınlatmadan ayrı bir rıza metni hazırlanmalı. transfer_basis boşsa cümleyi yazma, soruyu listeye ekle. -->

## 6. Haklarınız (KVKK md.11)
Veri sorumlusuna başvurarak şunları talep edebilirsiniz:
- Kişisel verilerinizin işlenip işlenmediğini öğrenme
- İşlenmişse buna ilişkin bilgi talep etme
- İşlenme amacını ve amacına uygun kullanılıp kullanılmadığını öğrenme
- Yurt içinde veya yurt dışında aktarıldığı üçüncü kişileri bilme
- Eksik veya yanlış işlenmişse düzeltilmesini isteme
- KVKK md.7'deki şartlar çerçevesinde silinmesini veya yok edilmesini isteme
- Düzeltme, silme ve yok etme işlemlerinin, verilerin aktarıldığı üçüncü kişilere bildirilmesini isteme
- İşlenen verilerin münhasıran otomatik sistemlerle analiz edilmesi suretiyle aleyhinize bir sonucun ortaya çıkmasına itiraz etme
- Kanuna aykırı işleme sebebiyle zarara uğramanız hâlinde zararın giderilmesini talep etme

## 7. Başvuru yolu
Taleplerinizi {{company.kvkk_contact}} üzerinden iletebilirsiniz. Başvurunuz, talebin niteliğine göre en kısa sürede ve en geç 30 gün içinde ücretsiz olarak sonuçlandırılır. Başvurunuzun reddedilmesi, cevabın yetersiz bulunması veya süresinde cevap verilmemesi hâlinde Kişisel Verileri Koruma Kurulu'na şikâyette bulunabilirsiniz.
<!-- AVUKATA SOR: Başvuru kanalları Veri Sorumlusuna Başvuru Usul ve Esasları Hakkında Tebliğ'e uygun mu (yazılı, KEP, kayıtlı e-posta vb.) ve kimlik doğrulama nasıl yapılacak? -->
