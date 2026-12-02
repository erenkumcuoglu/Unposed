package com.omegadijital.unposed.core

/**
 * Web kökü, hukuk metinleri ve destek adresi tek yerden. Değerler değişebilir (yayın oturumu); yalnızca burası güncellenir.
 * Boş değer "henüz yok" demektir: ilgili satır dokunulunca bunu söyler.
 */
object Links {
  const val WEB_ROOT = "https://unposed.omegadijital.com"
  const val TERMS = "$WEB_ROOT/sartlar/"
  const val PRIVACY = "$WEB_ROOT/gizlilik/"
  const val KVKK = "$WEB_ROOT/kvkk/"
  const val COMMUNITY = "$WEB_ROOT/topluluk-kurallari/"

  /** Destek e-postası (app-profile.yaml → support.email). Eren belirleyecek; boşken Profil'de Destek satırı görünmez (iOS ile aynı). */
  const val SUPPORT_EMAIL = ""

  fun invite(code: String) = "$WEB_ROOT/d/$code"

  /** Uzak bildirim (push) sağlayıcısı seçilene kadar Bildirimler satırı ve izin isteği kapalı (izin isteyip kullanmamak inceleme sorusu doğurur). */
  const val PUSH_NOTIFICATIONS = false
}

/**
 * Hukuki metin parçaları; iOS ile birebir aynı tutulur (Features/Credits). Kesin metinler avukattan gelecek.
 * Ödeme ön bilgisi sunucudan (app_config.purchase_notice) okunur; böylece iki platform birlikte değişir.
 */
object LegalCopy {
  const val PURCHASE_NOTICE_FALLBACK = "Krediler satın alındığı anda hesabına eklenen dijital içeriktir; cayma hakkı yoktur."
  fun deleteAccount(balance: Int) =
    "Hesabın, karen, eşleşmelerin, sohbetlerin ve fotoğrafların kalıcı olarak silinir. Kalan $balance kredin de silinir, iade edilmez. Geri alınamaz."
  const val DELETE_ACCOUNT_RETENTION =
    "Hakkında ya da senin yaptığın bir rapor varsa, yasal yükümlülük nedeniyle raporun kimliğinden ayrılmış özeti ve raporlanan içerik belirli bir süre saklanır."
}
