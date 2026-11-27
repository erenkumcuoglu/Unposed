---
name: intel-dispatch
description: Eren'in onayladığı intel önerilerini (INT kayıtları) hedeflerine dağıtır — mevcut app'lerin gelen kutusuna brief, yeni app oluşturma, stüdyo skill/standart (doktrin) güncellemesi veya kütüphaneye ekleme. Yalnızca intel-intake sonrasında, onay kaydı olan maddeler için kullan.
---
# Intel Dispatch

## Ön koşul (atlanamaz)
Tahlil dosyasının 7. bölümünde Eren'in onay tarihi ve onaylanan madde numaraları yazılı olmalı. Yoksa dur ve onay iste. Yalnızca onaylanan maddeleri dağıt.

## Seviyeye göre dağıtım

### mikro / makro → mevcut app
Dosya: `apps/<slug>/docs/inbox/<INT-ID>-<kisa-ad>.md`
```
# <Başlık>  (INT-..., <seviye>)
Kaynak tahlil: <stüdyo>/intel/analyses/<dosya>
Onay: Eren, <tarih>

## Ne öneriliyor
## Neden (bulgular, 3-5 madde, kaynaklı)
## Beklenen etki ve ölçüm
## Önerilen sahip ajan  (product / growth / monetization / content-seo-geo)
## Açık sorular / kısıtlar
```
App beyni bir sonraki oturumda bunu okur, kendi bağlamında değerlendirir ve kararını `docs/decisions.md`'ye yazar. Dispatch app'in roadmap'ine veya koduna doğrudan dokunmaz.

### yeni-app
1. Eren'den app adını teyit et.
2. `./scripts/new-app.sh "<Ad>"` çalıştır.
3. Yeni app'in `app-profile.yaml` dosyasında tahlilden bilinen alanları doldur (one_liner, category, markets, competitors, monetization.model taslak); bilinmeyenleri boş bırak.
4. Tahlil dosyasını `apps/<slug>/docs/research/` altına kopyala.
5. `docs/decisions.md`'ye "Proje INT-... ile başlatıldı" kaydı ekle.
6. Eren'e: "Bu app'in beynini başlatmak için `apps/<slug>` klasörünü Claude Code'da aç" de.

### doktrin → stüdyo
- Mevcut bir skill/standart değişiyorsa değişikliği diff olarak göster, Eren onaylarsa uygula.
- Yeni skill ise `studio-plugin/skills/<ad>/SKILL.md` oluştur.
- `studio-plugin/.claude-plugin/plugin.json` sürümünü artır (küçük değişiklik: yama, yeni skill/ajan: minör).
- `./scripts/sync-studio.sh` çalıştırarak değişikliği kök ve tüm app'lere yay.
- Etkilenen app'lere `docs/inbox/` altına kısa bilgi notu bırak ("studio-standards güncellendi: ...").

### kütüphane
`intel/library/<konu>.md` dosyasına `intel/library/README.md` formatında ekle.

## Kapanış
- Tahlil dosyasının 8. bölümüne her maddenin hedef yolunu ve tarihini yaz.
- Tüm onaylı maddeler dağıtıldıysa durum `dağıtıldı`; `intel/index.md`'deki Hedef ve Durum sütunlarını güncelle.
- Eren'e tek mesajda özet: hangi madde nereye gitti.
