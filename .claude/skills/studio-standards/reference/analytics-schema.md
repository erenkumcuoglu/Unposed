# Analytics Şeması (tüm app'ler)

İsimlendirme: `snake_case`, `nesne_eylem` (ör. `paywall_viewed`).

## Zorunlu event'ler
| Event | Ne zaman | Zorunlu parametreler |
|---|---|---|
| `app_opened` | Uygulama ön plana geldiğinde | `source` |
| `onboarding_step_completed` | Her onboarding adımı | `step`, `step_name` |
| `onboarding_completed` | Onboarding bitti | `duration_sec` |
| `paywall_viewed` | Paywall gösterildi | `placement`, `variant` |
| `purchase_started` | Satın alma akışı başladı | `product_id`, `placement` |
| `purchase_completed` | Satın alma başarılı | `product_id`, `price`, `currency`, `is_trial` |
| `purchase_restored` | Geri yükleme | `product_id` |
| `core_action_completed` | App'in ana değer aksiyonu | app'e özel (`app-profile.yaml` → `metrics.core_action`) |
| `share_tapped` | Paylaşım | `content_type` |
| `error_shown` | Kullanıcıya hata gösterildi | `error_code`, `screen` |

## Kuzey yıldızı metrikleri (her app raporlar)
- D1 / D7 / D30 retention
- Trial → paid dönüşüm
- Install başına gelir (ARPI / LTV)
- `core_action_completed` / aktif kullanıcı
