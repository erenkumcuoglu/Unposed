package com.omegadijital.unposed.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** my_referrals yanıtı (yerel sunucudaki güncel biçim: kişi kaydında yalnız name, hidden, joined, bonus_until). */
class ReferralsDecodingTest {
  @Test fun decodesServerResponse() {
    val raw = """{"code": "CJB327", "rules": {"referee": 10, "referrer": 15, "delay_hours": 48, "purchase_days": 90, "purchase_bonus": 5}, "earned": 15, "joined": 1, "people": [{"name": "Mert", "hidden": false, "joined": true, "bonus_until": "2027-03-03T19:39:37.888109+00:00"}, {"name": null, "hidden": true, "joined": false, "bonus_until": null}], "invited": 2, "pending": 0}"""
    val r = Backend.json.decodeFromString(Referrals.serializer(), raw)
    assertEquals(15, r.rules.referrer); assertEquals(48, r.rules.delayHours); assertEquals(1, r.joined); assertEquals(15, r.earned)
    val p = r.people[0]
    assertEquals("Mert", p.name); assertTrue(p.joined); assertTrue(p.bonusUntil!! > System.currentTimeMillis())
    // Engel varsa ad ve bonus tarihi gelmez.
    val h = r.people[1]
    assertTrue(h.hidden); assertEquals(null, h.name); assertEquals(null, h.bonusUntil)
  }
}
