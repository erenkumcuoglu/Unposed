package com.omegadijital.unposed.core

import com.omegadijital.unposed.core.Analytics
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Sözleşme: cms/docs/ingest-sozlesmesi.md. Biçim iOS OmegaAnalytics ile aynı olmalı. */
class AnalyticsWireTest {
  @Test fun timestampIsUtcWithMillis() {
    assertEquals("2026-11-27T18:04:05.000Z", Analytics.timestamp(1795802645000))
    assertTrue(Regex("""\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z""").matches(Analytics.timestamp(System.currentTimeMillis())))
  }

  @Test fun idsAreLowercaseUuids() {
    assertTrue(Regex("[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}").matches(Analytics.newId()))
  }

  @Test fun nullUserIdAndStorefrontAreWrittenExplicitly() {
    val e = Analytics.Event(
      id = "a", ts = "t", name = "app_opened", anonId = "x", userId = null, sessionId = "s", seq = 0,
      appVersion = "1.0.0", build = "1", osVersion = "16", deviceClass = "Android", locale = "tr_TR",
      storefront = null, env = "dev", props = JsonObject(mapOf("source" to JsonPrimitive("launch"))),
    )
    val o = Analytics.json.parseToJsonElement(Analytics.json.encodeToString(Analytics.Event.serializer(), e)).jsonObject
    assertTrue(o.containsKey("user_id")); assertTrue(o.containsKey("storefront"))
    assertEquals(setOf("id", "ts", "name", "anon_id", "user_id", "session_id", "seq", "app_version", "build", "os_version", "device_class", "locale", "storefront", "env", "props"), o.keys)
  }

  @Test fun propsLimits() {
    assertNotNull(Analytics.propsObject(mapOf("step" to 1, "step_name" to "intro", "is_trial" to false, "price" to 119.99)))
    assertNull(Analytics.propsObject(mapOf("x" to "a".repeat(201))))
    assertNull(Analytics.propsObject((0 until 60).associate { "k$it" to "v".repeat(40) }))
    assertNull(Analytics.propsObject(mapOf("price" to Double.NaN)))
    // Bilinmeyen fiyat (null) anahtarı hiç yazılmaz.
    assertEquals(setOf("product_id"), Analytics.propsObject(mapOf("product_id" to "p", "price" to null))!!.keys)
  }
}
