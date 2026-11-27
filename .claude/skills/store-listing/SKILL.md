---
name: store-listing
description: App Store ve Google Play mağaza sayfası metinleri (başlık, alt başlık, kısa/uzun açıklama, anahtar kelimeler, "Yenilikler" notları) ve ekran görüntüsü brief'i üretir; ASO odaklıdır. Mağaza, ASO, listing, release notes, ekran görüntüsü geçtiğinde kullan.
---
# Store Listing (ASO)

## Girdiler
- `app-profile.yaml` → app adı, kategori, hedef kitle, markets, brand.voice
- `docs/positioning.md` (varsa) → değer önerisi
- Rakip app adları (kullanıcıdan iste veya profilde `competitors`)

## Çıktı: `store/` klasörü
- `appstore.<dil>.md`: Name (≤30), Subtitle (≤30), Keywords (≤100 karakter, virgülle, boşluksuz, isimde geçen kelimeyi tekrarlama), Promotional Text (≤170), Description
- `googleplay.<dil>.md`: Title (≤30), Short description (≤80), Full description (≤4000)
- `screenshots-brief.md`: 5–8 ekran; her biri için başlık metni (≤6 kelime), gösterilecek ekran, vurgu
- `release-notes/<sürüm>.<dil>.md`

## Kurallar
- Karakter limitlerini say ve her alanın yanına `(n/limit)` yaz.
- İlk 3 ekran görüntüsü tek başına değer önerisini anlatmalı.
- Fiyat, "en iyi", "#1" gibi doğrulanamayan iddialar kullanma (mağaza reddi riski).
- Her market için yerel dilde yaz; çeviri değil, yerelleştirme yap.
