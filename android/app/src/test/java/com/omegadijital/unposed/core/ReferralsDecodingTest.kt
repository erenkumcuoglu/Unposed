package com.omegadijital.unposed.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** my_referrals yanıtı (yerel sunucudan alınan gerçek örnek). */
class ReferralsDecodingTest {
  @Test fun decodesServerResponse() {
    val raw = """{"code": "CJB327", "rules": {"referee": 10, "referrer": 15, "delay_hours": 48, "purchase_days": 90, "purchase_bonus": 5}, "earned": 15, "joined": 1, "people": [{"name": "Mert", "since": "2026-12-03T19:39:37.888109+00:00", "earned": 15, "joined": true, "bonus_until": "2027-03-03T19:39:37.888109+00:00"}], "invited": 1, "pending": 0}"""
    val r = Backend.json.decodeFromString(Referrals.serializer(), raw)
    assertEquals(15, r.rules.referrer); assertEquals(48, r.rules.delayHours); assertEquals(1, r.joined); assertEquals(15, r.earned)
    val p = r.people.single()
    assertEquals("Mert", p.name); assertTrue(p.joined); assertEquals(15, p.earned)
    assertTrue(p.bonusUntil > p.since)
  }
}
