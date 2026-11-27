---
name: decision-log
description: Ürün, teknik, growth veya monetizasyon kararlarını docs/decisions.md dosyasına standart formatta kaydeder ve geçmiş kararları sorgular. "Karar verdik", "bunu kaydet", "neden böyle yapmıştık" geçtiğinde veya önemli bir yön değişikliğinden sonra kullan.
---
# Decision Log

Ajanların oturumlar arası hafızası bu dosyadır. Yeni kayıtları en üste ekle.

## Format
```
## [YYYY-MM-DD] <Kısa başlık>
- **Alan:** ürün | teknik | growth | monetizasyon | içerik | hukuk
- **Karar:** <ne karar verildi>
- **Gerekçe:** <neden; hangi veri/varsayım>
- **Alternatifler:** <değerlendirilip elenenler>
- **Geri dönüş koşulu:** <hangi durumda bu kararı yeniden ele alırız>
- **Durum:** aktif | revize edildi (→ link) | iptal
```

## Kurallar
- Eski kararı silme; revize ediliyorsa durumunu "revize edildi" yap ve yeni karara bağla.
- Sorgu gelirse ilgili kayıtları tarih sırasıyla özetle.
