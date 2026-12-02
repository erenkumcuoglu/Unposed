package com.omegadijital.unposed.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** my_reach, karesi olmayan beğenen için alanları null bir photo nesnesi döndürür (2 Aralık'ta görüldü). */
class ReachDecodingTest {
  @Test fun likerWithoutPhoto() {
    val json = """{"photo": null, "likers": [
      {"age": 24, "photo": {"id": null, "path": null, "city_name": null, "expires_at": null, "like_count": null, "thumb_path": null},
       "user_id": "u1", "display_name": "A"},
      {"age": 25, "photo": {"id": "p2", "path": "u2/p2.jpg", "city_name": "İzmir", "expires_at": "2026-12-03T10:00:00+00:00",
       "like_count": 3, "thumb_path": "u2/p2_t.jpg"}, "user_id": "u2", "display_name": "B"}]}"""
    val r = Backend.json.decodeFromString<Reach>(json)
    assertEquals(2, r.likers.size)
    assertNull(r.likers[0].photo)
    assertNotNull(r.likers[1].photo)
    assertEquals("İzmir", r.likers[1].photo!!.cityName)
  }
}
