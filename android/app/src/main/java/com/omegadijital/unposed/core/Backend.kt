package com.omegadijital.unposed.core

import android.util.Log
import com.omegadijital.unposed.BuildConfig
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.postgrest.Postgrest
import io.github.jan.supabase.postgrest.exception.PostgrestRestException
import io.github.jan.supabase.realtime.Realtime
import io.github.jan.supabase.serializer.KotlinXSerializer
import io.github.jan.supabase.storage.Storage
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.json.Json

/** Supabase istemcisi. Adres ve anahtar derleme yapılandırmasından (app/build.gradle.kts → BuildConfig) gelir. */
object Backend {
  val url: String = BuildConfig.SUPABASE_URL
  private val key: String = BuildConfig.SUPABASE_ANON_KEY
  val configured: Boolean = url.isNotEmpty() && key.isNotEmpty()

  val json = Json { ignoreUnknownKeys = true; explicitNulls = false; coerceInputValues = true }

  val client: SupabaseClient by lazy {
    createSupabaseClient(
      supabaseUrl = if (configured) url else "http://127.0.0.1:1",
      supabaseKey = if (configured) key else "unconfigured",
    ) {
      defaultSerializer = KotlinXSerializer(json)
      install(Auth) {
        // Apple ile Giriş (OAuth web akışı) dönüşü: unposed://auth-callback (AndroidManifest ve Supabase Redirect URLs)
        scheme = "unposed"
        host = "auth-callback"
      }
      install(Postgrest)
      install(Storage)
      install(Realtime)
    }
  }
}

/** Sunucu RPC'lerinin döndürdüğü hata kodlarını kullanıcı metnine çevirir (iOS AppError ile aynı metinler). */
sealed class AppError(message: String?) : Exception(message) {
  class Server(val serverCode: String) : AppError(serverCode)
  class Message(val text: String) : AppError(text)
  /** İstek iptal edildi (ekran kapandı): kullanıcıya gösterilmez. */
  object Cancelled : AppError(null)

  val code: String? get() = (this as? Server)?.serverCode

  val description: String?
    get() = when (this) {
      is Message -> text
      Cancelled -> null
      is Server -> when (serverCode) {
        "underage" -> "Unposed yalnızca 18 yaş ve üzeri içindir."
        "invalid_name" -> "Adını yaz; profilinde bu görünecek."
        "invalid_name_digits" -> "Adında art arda rakam olamaz."
        "invalid_birth_date" -> "Doğum tarihini gün, ay ve yıl olarak yaz; örneğin 07 03 2001."
        "invalid_gender" -> "Cinsiyet seçeneklerinden birine dokun."
        "invalid_invite" -> "Bu davet kodu geçerli değil."
        "outside_service_area" -> "Unposed şimdilik yalnızca Türkiye'de."
        "need_photo" -> "Yeni biriyle etkileşmek için önce bir kare paylaş."
        "photo_unavailable" -> "Bu kare artık yayında değil."
        "account_inactive" -> "Hesabın şu an kullanılamıyor."
        "account_banned" -> "Bu hesapla Unposed kullanılamıyor."
        "home_city_locked" -> "Şehrin zaten kayıtlı; sonradan değiştirilemez."
        "invalid_city" -> "Bu şehir listede yok."
        "manual_city_disabled" -> "Şehri elle seçmek şu an kapalı. Konumunu kullanarak devam et."
        "upload_missing" -> "Kare yüklenemedi. Yeniden dene."
        "caption_locked" -> "Bu karenin notu zaten yazıldı."
        "note_too_long" -> "Not en fazla 140 karakter olabilir."
        "note_contact" -> ContactFilter.MESSAGE
        "insufficient_credits" -> "Bunun için yeterli kredin yok."
        "awaiting_reply" -> "Yanıt gelene kadar tek mesaj hakkın var."
        "no_media_first" -> "Eşleşmeden atılan ilk mesajda fotoğraf gönderilemez."
        "user_unavailable", "conversation_unavailable" -> "Bu kişiyle artık yazışamazsın."
        "message_too_long" -> "Mesaj en fazla 400 karakter olabilir."
        "not_available" -> "Satın alma şu an kullanılamıyor."
        "unknown_product" -> "Bu paket artık satışta değil."
        else -> "Bir şeyler ters gitti. Yeniden dene."
      }
    }

  companion object {
    fun from(e: Throwable): AppError = when (e) {
      is AppError -> e
      is PostgrestRestException -> Server(e.error)
      is CancellationException -> Cancelled
      else -> {
        if (BuildConfig.DEBUG) Log.w("Unposed", "AppError", e)
        Message("Bağlantı kurulamadı. Biraz sonra yeniden dene.")
      }
    }
  }
}
