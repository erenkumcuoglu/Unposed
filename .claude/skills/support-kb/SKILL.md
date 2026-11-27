---
name: support-kb
description: Bir Omega uygulaması için destek bilgi tabanı (SSS), destek makroları (hazır yanıtlar), bot sistem talimatı ve haftalık destek raporu üretir. SSS, destek, müşteri sorusu, makro, ticket, yorum analizi geçtiğinde kullan.
---
# Support KB

## Çıktı yapısı (app kökündeki `support/` klasörü)
App kökü, `app-profile.yaml` dosyasının bulunduğu klasördür. `<dil>` = profildeki `languages` listesinin her öğesi. Stüdyo kökünde (ortada `app-profile.yaml` yokken) dosya üretme.

- `faq.<dil>.md` — Kullanıcıya açık SSS. Soru → kısa cevap → gerekirse adımlar.
- `macros.<dil>.md` — Destek ekibinin kopyala-yapıştır yanıtları. Her makro: başlık, ne zaman kullanılır, metin, değişkenler (`{{kullanici_adi}}` vb.).
- `bot-instructions.md` — Destek botu/aracı için sistem talimatı: ton, bilgi kaynağı (faq + macros), insana devretme kuralları.
- `reports/YYYY-WW.md` — Haftalık analiz (support-analyst ajanı üretir).

## Kurallar
- Ton `app-profile.yaml` → `brand.voice`, hitap biçimi `brand.address_form` (sen/siz), dil `languages` alanından gelir. `brand.voice` boşsa `studio-standards` skill'indeki varsayılan tonu kullan. `languages` boşsa dil tahmin etme; sor.
- Ödeme ve iade sorularında mağaza kurallarına yönlendir (iadeyi Apple/Google yapar); kendi adına iade sözü verdirme.
- Hesap silme, veri talebi, hukuki şikayet → her zaman insana devret.
- Bug şikayetlerinde makro: özür + geçici çözüm (varsa) + cihaz/sürüm bilgisi iste.
- Bot talimatına şu satırı her zaman ekle: "Bilmediğin bir şeyi uydurma; emin değilsen insana devret."

## Standart makro seti (her app'te olmalı)
1. Abonelik iptali (iOS / Android ayrı adımlar)
2. Satın alımı geri yükleme
3. İade talebi (mağazaya yönlendirme)
4. Hesap / veri silme talebi
5. Bug bildirimi alındı
6. Özellik isteği alındı
7. Giriş yapamıyorum
