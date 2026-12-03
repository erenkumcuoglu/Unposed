package com.omegadijital.unposed.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonPrimitive
import java.time.Instant
import java.time.OffsetDateTime

/** Sunucudaki zaman damgaları (timestamptz → ISO 8601). Milisaniye cinsinden epoch tutulur. */
object InstantSerializer : KSerializer<Long> {
  override val descriptor = PrimitiveSerialDescriptor("Instant", PrimitiveKind.STRING)
  override fun deserialize(decoder: Decoder): Long {
    val s = decoder.decodeString()
    return runCatching { OffsetDateTime.parse(s).toInstant().toEpochMilli() }
      .getOrElse { Instant.parse(s).toEpochMilli() }
  }
  override fun serialize(encoder: Encoder, value: Long) = encoder.encodeString(Instant.ofEpochMilli(value).toString())
}

typealias Millis = @Serializable(with = InstantSerializer::class) Long

@Serializable
data class City(val id: Int, val name: String)

@Serializable
data class Profile(
  val id: String,
  @SerialName("display_name") val displayName: String,
  val age: Int,
  val gender: String,
  @SerialName("home_city") val homeCity: City? = null,
  @SerialName("feed_city") val feedCity: City? = null,
  @SerialName("invite_code") val inviteCode: String,
  val status: String,
)

@Serializable
data class ActivePhoto(
  val id: String,
  val path: String,
  @SerialName("thumb_path") val thumbPath: String,
  @SerialName("created_at") val createdAt: Millis,
  @SerialName("expires_at") val expiresAt: Millis,
  @SerialName("like_count") val likeCount: Int,
  val boosted: Boolean = false,
  @SerialName("boosted_until") val boostedUntil: Millis? = null,
  val mood: String? = null,
  val note: String? = null,
  @SerialName("caption_locked") val captionLocked: Boolean? = null,
)

/** Kredi paketi (app_config.credit_packs). Gerçek fiyat mağazadan gelir. */
data class CreditPack(val productId: String, val credits: Int, val examplePrice: String?, val featured: Boolean)

/** Uzaktan ayarlanabilir sayılar (public.app_config). Kodda sabit bedel yok; değerler sunucudan gelir. */
@Serializable(with = RemoteConfigSerializer::class)
data class RemoteConfig(val values: JsonObject = JsonObject(emptyMap())) {
  private fun prim(key: String) = (values[key] as? JsonPrimitive)
  fun int(key: String): Int? = prim(key)?.let { it.doubleOrNull ?: it.content.toDoubleOrNull() }?.toInt()
  fun string(key: String): String? = (values[key] as? JsonPrimitive)?.takeIf { it.isString }?.content
  fun bool(key: String): Boolean = prim(key)?.let { it.booleanOrNull ?: (it.content == "true") } ?: false
  val photoLifetimeMs: Long get() = (int("photo_lifetime_hours") ?: 24) * 3_600_000L
  val devPurchases: Boolean get() = bool("dev_purchases")
  val packs: List<CreditPack>
    get() = ((values["credit_packs"] as? JsonArray) ?: JsonArray(emptyList())).mapNotNull { e ->
      val o = e as? JsonObject ?: return@mapNotNull null
      val id = (o["product_id"] as? JsonPrimitive)?.content ?: return@mapNotNull null
      val c = (o["credits"] as? JsonPrimitive)?.doubleOrNull ?: return@mapNotNull null
      CreditPack(
        id, c.toInt(),
        (o["example_price"] as? JsonPrimitive)?.takeIf { it.isString }?.content,
        (o["featured"] as? JsonPrimitive)?.booleanOrNull ?: false,
      )
    }
  /** Bedel; sunucuda değer yoksa 0. */
  fun cost(key: String): Int = int(key) ?: 0
}

object RemoteConfigSerializer : KSerializer<RemoteConfig> {
  override val descriptor = JsonObject.serializer().descriptor
  override fun deserialize(decoder: Decoder) = RemoteConfig(JsonObject.serializer().deserialize(decoder))
  override fun serialize(encoder: Encoder, value: RemoteConfig) = JsonObject.serializer().serialize(encoder, value.values)
}

@Serializable
data class FeedFilter(val gender: String, val until: Millis)

@Serializable
data class AppState(
  val profile: Profile? = null,
  @SerialName("active_photo") val activePhoto: ActivePhoto? = null,
  val balance: Int = 0,
  @SerialName("free_messages_left") val freeMessagesLeft: Int? = null,
  @SerialName("free_city_change_left") val freeCityChangeLeft: Boolean? = null,
  val filter: FeedFilter? = null,
  val unread: Int? = null,
  val config: RemoteConfig = RemoteConfig(),
)

@Serializable
data class FeedItem(
  @SerialName("photo_id") val photoId: String,
  @SerialName("user_id") val userId: String,
  @SerialName("display_name") val displayName: String,
  val age: Int,
  @SerialName("city_name") val cityName: String,
  @SerialName("like_count") val likeCount: Int,
  @SerialName("liked_by_me") val likedByMe: Boolean,
  @SerialName("is_mine") val isMine: Boolean,
  @SerialName("is_match") val isMatch: Boolean,
  val boosted: Boolean = false,
  @SerialName("created_at") val createdAt: Millis,
  @SerialName("expires_at") val expiresAt: Millis,
  val path: String,
  @SerialName("thumb_path") val thumbPath: String,
  val mood: String? = null,
  val note: String? = null,
) {
  val id get() = photoId
}

@Serializable
data class LikeResult(
  val liked: Boolean,
  @SerialName("like_count") val likeCount: Int,
  val matched: Boolean,
  @SerialName("conversation_id") val conversationId: String? = null,
)

@Serializable
data class Reach(val photo: Stats? = null, val likers: List<Liker> = emptyList()) {
  @Serializable
  data class Stats(
    val id: String, val path: String,
    @SerialName("thumb_path") val thumbPath: String,
    @SerialName("expires_at") val expiresAt: Millis,
    val seen: Int, val opened: Int, val likes: Int,
  )

  @Serializable
  data class Liker(
    @SerialName("user_id") val userId: String,
    @SerialName("display_name") val displayName: String,
    val age: Int,
    @SerialName("photo") private val rawPhoto: RawPhoto? = null,
  ) {
    /** Beğenenin etkin karesi. Karesi yoksa sunucu alanları boş bir nesne döndürür; o durumda null. */
    val photo: Photo?
      get() = rawPhoto?.let { r ->
        if (r.id == null || r.path == null || r.thumbPath == null || r.expiresAt == null) null
        else Photo(r.id, r.path, r.thumbPath, r.expiresAt, r.likeCount ?: 0, r.cityName ?: "")
      }

    data class Photo(val id: String, val path: String, val thumbPath: String, val expiresAt: Long, val likeCount: Int, val cityName: String)

    @Serializable
    data class RawPhoto(
      val id: String? = null, val path: String? = null,
      @SerialName("thumb_path") val thumbPath: String? = null,
      @SerialName("expires_at") val expiresAt: Millis? = null,
      @SerialName("like_count") val likeCount: Int? = null,
      @SerialName("city_name") val cityName: String? = null,
    )
  }
}

@Serializable
data class ConversationSummary(
  val id: String,
  @SerialName("other_id") val otherId: String,
  @SerialName("display_name") val displayName: String,
  val age: Int,
  @SerialName("thumb_path") val thumbPath: String? = null,
  @SerialName("expires_at") val expiresAt: Millis,
  @SerialName("last_message") val lastMessage: String? = null,
  @SerialName("last_mine") val lastMine: Boolean? = null,
  val unread: Int = 0,
  val origin: String,
  @SerialName("awaiting_reply") val awaitingReply: Boolean = false,
  @SerialName("incoming_request") val incomingRequest: Boolean = false,
)

/** Sohbet başlığı ve durumu (open_chat). */
@Serializable
data class ChatInfo(
  @SerialName("conversation_id") val conversationId: String? = null,
  @SerialName("other_id") val otherId: String,
  @SerialName("display_name") val displayName: String,
  val age: Int,
  @SerialName("thumb_path") val thumbPath: String? = null,
  val origin: String? = null,
  @SerialName("expires_at") val expiresAt: Millis? = null,
  @SerialName("awaiting_reply") val awaitingReply: Boolean = false,
  @SerialName("incoming_request") val incomingRequest: Boolean = false,
  @SerialName("has_photo") val hasPhoto: Boolean = false,
) {
  val isOpen get() = conversationId != null
  val isMatch get() = origin == "match"
}

@Serializable
data class ChatMessage(
  val id: String,
  val mine: Boolean,
  val body: String? = null,
  @SerialName("media_path") val mediaPath: String? = null,
  @SerialName("created_at") val createdAt: Millis,
  @kotlinx.serialization.Transient val pending: Boolean = false,
)

@Serializable
data class SendResult(
  @SerialName("message_id") val messageId: String,
  @SerialName("conversation_id") val conversationId: String,
  val charged: String,
  val state: AppState,
)

@Serializable
data class PurchaseResult(val credits: Int, val state: AppState)

/** Davet programı (my_referrals; göç 20261203120000_referral_program.sql). */
@Serializable
data class Referrals(
  val code: String = "",
  val rules: Rules = Rules(),
  val invited: Int = 0,
  val joined: Int = 0,
  val earned: Int = 0,
  val pending: Int = 0,
  val people: List<Person> = emptyList(),
) {
  @Serializable
  data class Rules(
    val referrer: Int = 15, val referee: Int = 10,
    @SerialName("purchase_bonus") val purchaseBonus: Int = 5,
    @SerialName("purchase_days") val purchaseDays: Int = 90,
    @SerialName("delay_hours") val delayHours: Int = 48,
  )

  @Serializable
  /** Kişi başına kazanç gösterilmez (yalnız toplam). Aranızda engel varsa ad ve bonus_until gelmez, hidden true olur.
   *  Kayıt tarihi (since) gizlilik metniyle uyum için gönderilmez; liste sunucudan kayıt sırasıyla gelir. */
  data class Person(
    val name: String? = null, val hidden: Boolean = false, val joined: Boolean,
    @SerialName("bonus_until") val bonusUntil: Millis? = null,
  )
}

/** Bildirim tercihleri (my_push_prefs / set_push_prefs). */
@Serializable
data class PushPrefs(val messages: Boolean = true, val likes: Boolean = true, val matches: Boolean = true)

@Serializable
data class BlockedUser(@SerialName("user_id") val userId: String, @SerialName("display_name") val displayName: String)

enum class Gender(val raw: String, val label: String) {
  K("k", "Kadın"), E("e", "Erkek"), X("x", "Belirtmiyorum")
}

enum class ReportReason(val raw: String, val label: String) {
  NSFW("nsfw", "Müstehcen içerik"),
  MINOR("minor", "18 yaşından küçük görünüyor"),
  IRRELEVANT("irrelevant", "Boş ya da alakasız kare"),
  HARASSMENT("harassment", "Taciz ya da tehdit"),
  FAKE("fake", "Sahte hesap ya da dolandırıcılık"),
}


/** Karedeki duygu (sunucudaki sabit listeyle aynı: photos.mood). */
enum class Mood(val raw: String, val emoji: String, val label: String) {
  IYI("iyi", "😊", "iyi"), SAKIN("sakin", "😌", "sakin"), UYKULU("uykulu", "😴", "uykulu"),
  HEYECANLI("heyecanli", "🤩", "heyecanlı"), DUSUNCELI("dusunceli", "🤔", "düşünceli"),
  HUZUNLU("huzunlu", "🥲", "hüzünlü"), FLORTOZ("flortoz", "😏", "flörtöz"), ERIYOR("eriyor", "🫠", "eriyor");
  companion object { fun of(raw: String?) = entries.firstOrNull { it.raw == raw } }
}
