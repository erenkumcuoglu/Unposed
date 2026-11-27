# Tasarım İnceleme Kapısı

Bir ekran, akış ya da görsel "bitti" denmeden önce iki adımdan geçer. Kapı, tasarımı üreten aracın (ör. `impeccable`) yerine geçmez; onun çıktısını kabul etmeden önce uygulanır.

## 1. Durumlar ve gerçek içerik
Veri yükleyen her ekran dört durumda, gerçek içerikle görülür:

| Durum | Test |
|---|---|
| Boş | İlk adım belli mi, yoksa "veri yok" yazan gri bir kutu mu? |
| Yükleniyor | Yerleşim yerinde duruyor mu, veri gelince sayfa zıplıyor mu? |
| Hata | Neyin başarısız olduğu belli mi, kullanıcı yeniden deneyebiliyor mu? |
| Taşma | Beklenenin üç katı uzunlukta ad, dokuz haneli rakam, uzun dil (Almanca), telefonda 60 satır |

Yer tutucu yok: "John Doe", "Acme", "1.234,56" gibi içerik yerleşim hatalarını gizler. Projedeki gerçek adlar, rakamlar ve uzun metinler kullanılır; yoksa biçimi zor olan örnek uydurulur (34 karakterlik ad, eksi bakiye, sıfırları çok bir fiyat).

## 2. "Bitti" kapısı: altı soru
Her biri tek satırla yanıtlanır. "Hayır" yanıtı kalan iştir, çıtayı düşürme gerekçesi değildir.

1. **Özgüllük:** Bu ekran rakibin ürününde hiç değişmeden kullanılabilir mi? Evetse henüz bu ürüne dair bir şey yok.
2. **Referans:** Hangi karar gerçek bir app'e ya da kaynağa bakılarak verildi, neyi değiştirdi? Referansa bakılmadıysa bu açıkça söylenir; görülmemiş bir ekran anlatılmaz.
3. **Durumlar:** Boş, yükleniyor, hata, taşma gerçek içerikle görüldü mü?
4. **İçerik:** Yer tutucu ad ya da yuvarlak sahte rakam kaldı mı?
5. **Hiyerarşi:** Gözün ilk gideceği tek öğe hangisi? Ekrana bakmadan söylenebiliyor mu?
6. **Dürüst sınırlar:** Ne render edilmedi, ne test edilmedi, ne düzeltilmedi?

Rapor üç satırdır: Karar (referansın çözdüğü şey), Değişen (dosyalar, durumlar), Doğrulanmayan (render ya da test edilemeyenler).

## 3. Tamlık denetimi
Ekran türü için hazır liste varsa (paywall, onboarding, ayarlar, izin, arama...) `/checklist-design audit` ile denetlenir. "Yok" çıkan her madde ya kapatılır ya da gerekçesiyle "burada gereksiz" diye işaretlenir. Eleştiri modu (`critique`) ekran görüntüsü ister; görüntü yoksa yalnızca `audit` kaynaktan çalışır.

## Kaynak
- Altı soru ve durum tablosu: ThinkUI `thinkui-anti-slop` v1.0.0 (MIT), uyarlanmış ve Türkçeleştirilmiş; ücretli MCP adımı çıkarıldı. INT-20261126-06.
- Tamlık denetimi: `checklist-design` skill'i (MIT). INT-20261126-15.
