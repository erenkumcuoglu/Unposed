package com.omegadijital.unposed.core

import android.app.Activity
import android.content.Context
import android.util.Log
import com.omegadijital.unposed.BuildConfig
import com.revenuecat.purchases.Purchases
import com.revenuecat.purchases.PurchasesConfiguration
import com.revenuecat.purchases.PurchasesException
import com.revenuecat.purchases.PurchasesTransactionException
import com.revenuecat.purchases.ProductType
import com.revenuecat.purchases.PurchaseParams
import com.revenuecat.purchases.awaitGetProducts
import com.revenuecat.purchases.awaitLogIn
import com.revenuecat.purchases.awaitLogOut
import com.revenuecat.purchases.awaitPurchase
import com.revenuecat.purchases.models.StoreProduct

/**
 * Kredi satın alma: RevenueCat üzerinden Google Play Billing. Krediyi uygulama değil sunucu yazar
 * (RevenueCat webhook → grant_purchase_from_store); uygulama satın almadan sonra bakiyeyi sunucudan tazeler.
 * Ürün kimlikleri app_config.credit_packs[].product_id ile aynıdır (Play Console'da tüketilebilir ürün).
 * RevenueCat kullanıcı kimliği = Supabase kullanıcı kimliği; webhook kredinin kime yazılacağını buradan bilir.
 */
object Store {
  /** Yayın ayarında anahtar yoksa satış kapalı; ödeme duvarı bunu söyler. */
  val configured: Boolean get() = BuildConfig.REVENUECAT_API_KEY.isNotEmpty()
  private var started = false
  private var products: Map<String, StoreProduct> = emptyMap()

  sealed class Outcome {
    object Purchased : Outcome()
    object Cancelled : Outcome()
    class Failed(val message: String) : Outcome()
  }

  fun start(context: Context) {
    if (!configured || started) return
    Purchases.configure(PurchasesConfiguration.Builder(context.applicationContext, BuildConfig.REVENUECAT_API_KEY).build())
    started = true
    // Analitik için Play vitrin ülkesi (ülke yalnızca buradan gelir; IP kullanılmaz).
    Purchases.sharedInstance.getStorefrontCountryCode(object : com.revenuecat.purchases.interfaces.GetStorefrontCallback {
      override fun onReceived(storefrontCountryCode: String) = Analytics.setStorefront(storefrontCountryCode)
      override fun onError(error: com.revenuecat.purchases.PurchasesError) {}
    })
  }

  /** Oturum açılınca satın almaları bu kullanıcıya bağlar. */
  suspend fun identify(userId: String) {
    if (!started) return
    runCatching { if (Purchases.sharedInstance.appUserID != userId) Purchases.sharedInstance.awaitLogIn(userId) }
      .onFailure { if (BuildConfig.DEBUG) Log.w("Unposed", "RevenueCat logIn", it) }
  }

  suspend fun reset() {
    if (!started || Purchases.sharedInstance.isAnonymous) return
    runCatching { Purchases.sharedInstance.awaitLogOut() }
  }

  /** Mağazadaki yerel fiyatlar (ör. "₺119,99"); bulunamayanlar haritada yer almaz. */
  suspend fun prices(ids: List<String>): Map<String, String> {
    if (!started || ids.isEmpty()) return emptyMap()
    return try {
      val list = Purchases.sharedInstance.awaitGetProducts(ids, ProductType.INAPP)
      products = products + list.associateBy { it.id }
      list.associate { it.id to it.price.formatted }
    } catch (e: PurchasesException) {
      if (BuildConfig.DEBUG) Log.w("Unposed", "RevenueCat products", e)
      emptyMap()
    }
  }

  const val UNAVAILABLE = "Kredi satışı şu an kapalı. Biraz sonra yeniden dene."

  /** Analitik için ürünün mağaza fiyatı (ör. 119.99) ve para birimi (TRY); bilinmiyorsa null. */
  fun priceInfo(productId: String): Pair<Double, String>? =
    products[productId]?.price?.let { it.amountMicros / 1_000_000.0 to it.currencyCode }

  suspend fun purchase(activity: Activity, productId: String): Outcome {
    // Mağaza bağlı değilse ya da ürün bulunamazsa iOS ile aynı mesaj.
    if (!started) return Outcome.Failed(UNAVAILABLE)
    val product = products[productId] ?: prices(listOf(productId)).let { products[productId] }
      ?: return Outcome.Failed(UNAVAILABLE)
    return try {
      Purchases.sharedInstance.awaitPurchase(PurchaseParams.Builder(activity, product).build())
      Outcome.Purchased
    } catch (e: PurchasesTransactionException) {
      if (e.userCancelled) Outcome.Cancelled else Outcome.Failed("Satın alma tamamlanamadı. Yeniden dene.")
    } catch (e: PurchasesException) {
      Outcome.Failed("Satın alma tamamlanamadı. Yeniden dene.")
    }
  }
}
