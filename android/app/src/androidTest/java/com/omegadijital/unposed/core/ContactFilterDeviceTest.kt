package com.omegadijital.unposed.core

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Cihazdaki ICU regex motorunda. Sunucudaki supabase/tests/note_contact_test.sql ile aynı 20 örnek. */
@org.junit.runner.RunWith(androidx.test.ext.junit.runners.AndroidJUnit4::class)
class ContactFilterDeviceTest {
  @Test fun blocks() {
    listOf(
      "0532 123 45 67", "5321234567", "+90 (532) 123-45-67", "ig: erenk", "insta eren", "İnstagram hesabım", "1nst4 bak",
      "i n s t a", "@eren", "bana yaz: eren95", "eren_k", "eren.k", "sıfır beş üç iki bir", "wp den yaz", "snap", "www.site.com",
    ).forEach { assertTrue("engellenmeli: $it", ContactFilter.containsContact(it)) }
  }

  @Test fun allows() {
    listOf(
      "Moda sahilde kahve, gelen var mı?", "Bugün 2 kahve 1 simit", "saat 9.30'da çıkıyorum",
      "bir kahve bir sohbet bir yürüyüş bir film",
    ).forEach { assertFalse("geçmeli: $it", ContactFilter.containsContact(it)) }
  }
}
