package com.omegadijital.unposed.core

import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.query.Order
import io.github.jan.supabase.storage.storage
import io.ktor.http.ContentType
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import kotlinx.serialization.json.putJsonObject
import kotlinx.serialization.json.add

/** Sunucu çağrıları. İstemci tablolara yazmaz; her yazma bir RPC'dir (supabase/migrations). */
object Api {
  private val db get() = Backend.client.postgrest
  private val bucket get() = Backend.client.storage.from("photos")

  private suspend inline fun <reified T : Any> rpc(fn: String, params: JsonObject = JsonObject(emptyMap())): T =
    call {
      val raw = db.rpc(fn, params).data
      try { Backend.json.decodeFromString<T>(raw) } catch (e: Throwable) {
        if (com.omegadijital.unposed.BuildConfig.DEBUG) android.util.Log.e("Unposed", "decode $fn", e)
        throw e
      }
    }

  private suspend fun rpcUnit(fn: String, params: JsonObject = JsonObject(emptyMap())) {
    call { db.rpc(fn, params) }
  }

  suspend fun myState(): AppState = rpc("my_state")

  /** birthDate: "yyyy-MM-dd" (d28). */
  suspend fun completeOnboarding(name: String, birthDate: String, gender: Gender, inviteCode: String?): AppState =
    rpc("complete_onboarding", buildJsonObject {
      put("p_name", name); put("p_birth_date", birthDate); put("p_gender", gender.raw); put("p_invite_code", inviteCode)
    })

  /** Konumsuz kayıtta ev şehri; yalnız ev şehri boşken bir kez (karar d27). */
  suspend fun setHomeCity(cityId: Int): AppState = rpc("set_home_city", buildJsonObject { put("p_city_id", cityId) })

  /** Bildirim belirteci (FCM). Sözleşme: supabase/migrations/20261202160000_push.sql. */
  suspend fun registerPush(token: String, env: String) =
    rpcUnit("register_push", buildJsonObject { put("p_token", token); put("p_platform", "android"); put("p_env", env) })

  /** Reklam ölçümü rıza kaydı (ispat için; her verme ve geri almada bir satır). */
  suspend fun recordAdConsent(granted: Boolean, version: String) =
    rpcUnit("record_ad_consent", buildJsonObject { put("p_platform", "android"); put("p_granted", granted); put("p_text_version", version) })

  suspend fun unregisterPush(token: String) = rpcUnit("unregister_push", buildJsonObject { put("p_token", token) })

  suspend fun myReferrals(): Referrals = rpc("my_referrals")

  suspend fun pushPrefs(): PushPrefs = rpc("my_push_prefs")

  suspend fun setPushPrefs(p: PushPrefs): PushPrefs =
    rpc("set_push_prefs", buildJsonObject { put("p_messages", p.messages); put("p_likes", p.likes); put("p_matches", p.matches) })

  suspend fun setLocation(lat: Double, lon: Double, area: String?): AppState =
    rpc("set_location", buildJsonObject { put("p_lat", lat); put("p_lon", lon); put("p_area", area) })

  suspend fun createPhoto(id: String, clientCheck: Map<String, Double>): AppState =
    rpc("create_photo", buildJsonObject {
      put("p_photo_id", id)
      putJsonObject("p_client_check") { clientCheck.forEach { (k, v) -> put(k, v) } }
    })

  suspend fun feed(): List<FeedItem> = rpc("feed")

  suspend fun recordViews(ids: List<String>, opened: Boolean) {
    runCatching {
      db.rpc("record_views", buildJsonObject {
        putJsonArray("p_photo_ids") { ids.forEach { add(it) } }; put("p_opened", opened)
      })
    }
  }

  suspend fun like(photo: String, on: Boolean): LikeResult =
    rpc(if (on) "like_photo" else "unlike_photo", buildJsonObject { put("p_photo_id", photo) })

  suspend fun reach(): Reach = rpc("my_reach")

  suspend fun conversations(): List<ConversationSummary> = rpc("my_conversations")

  suspend fun block(user: String) = rpcUnit("block_user", buildJsonObject { put("p_user", user) })

  suspend fun report(photo: String, reason: ReportReason) =
    rpcUnit("report_photo", buildJsonObject { put("p_photo_id", photo); put("p_reason", reason.raw) })

  // Sohbet

  suspend fun openChat(other: String): ChatInfo = rpc("open_chat", buildJsonObject { put("p_other", other) })

  suspend fun messages(conversation: String): List<ChatMessage> =
    rpc("chat_messages", buildJsonObject { put("p_conversation", conversation) })

  suspend fun send(id: String, to: String, body: String?, withMedia: Boolean): SendResult =
    rpc("send_message", buildJsonObject {
      put("p_message_id", id); put("p_other", to); put("p_body", body); put("p_with_media", withMedia)
    })

  /** Sohbet fotoğrafı: {uid}/m_{mesaj}.jpg */
  suspend fun uploadChatPhoto(message: String, user: String, data: ByteArray): String {
    val path = "${user.lowercase()}/m_${message.lowercase()}.jpg"
    call { upload(path, data) }
    return path
  }

  suspend fun reportUser(user: String, reason: ReportReason, message: String? = null) =
    rpcUnit("report_user", buildJsonObject { put("p_user", user); put("p_reason", reason.raw); put("p_message", message) })

  // Kredi ve haklar

  suspend fun boost(): AppState = rpc("boost_photo")
  suspend fun extendPhoto(): AppState = rpc("extend_photo")
  suspend fun setFilter(gender: String): AppState = rpc("set_feed_filter", buildJsonObject { put("p_gender", gender) })
  suspend fun setFeedCity(id: Int): AppState = rpc("set_feed_city", buildJsonObject { put("p_city_id", id) })

  suspend fun cities(): List<City> = call {
    Backend.json.decodeFromString(
      Backend.client.from("cities").select(io.github.jan.supabase.postgrest.query.Columns.list("id", "name")) {
        order("name", Order.ASCENDING)
      }.data
    )
  }

  suspend fun devPurchase(product: String): PurchaseResult = rpc("dev_purchase", buildJsonObject { put("p_product", product) })

  // Kare

  suspend fun setCaption(mood: Mood?, note: String?): AppState =
    rpc("set_photo_caption", buildJsonObject { put("p_mood", mood?.raw); put("p_note", note) })

  suspend fun deletePhoto(): AppState = rpc("delete_photo")

  // Hesap

  suspend fun blocks(): List<BlockedUser> = rpc("my_blocks")
  suspend fun unblock(user: String) = rpcUnit("unblock_user", buildJsonObject { put("p_user", user) })
  suspend fun deleteAccount() = rpcUnit("delete_account")

  /** Kendi klasörüne iki dosya yükler: {uid}/{id}.jpg ve {uid}/{id}_t.jpg */
  suspend fun uploadPhoto(id: String, user: String, full: ByteArray, thumb: ByteArray) = call {
    upload("${user.lowercase()}/${id.lowercase()}.jpg", full)
    upload("${user.lowercase()}/${id.lowercase()}_t.jpg", thumb)
  }

  private suspend fun upload(path: String, data: ByteArray) {
    bucket.upload(path, data) {
      upsert = false
      contentType = ContentType.Image.JPEG
    }
  }

  private inline fun <T> call(body: () -> T): T = try { body() } catch (e: Throwable) { throw AppError.from(e) }

}
