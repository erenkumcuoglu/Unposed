package com.omegadijital.unposed.core

import java.util.Locale
import java.util.regex.Pattern

/**
 * Notta iletişim bilgisi engeli: telefon, @kullanıcı, adres, platform adları ve kısaltmaları, kullanıcı adına benzeyen girişler.
 * Sunucudaki private.contains_contact ve iOS ContactFilter ile aynı kurallar; asıl denetim sunucuda, bu yazarken anında uyarmak için.
 */
object ContactFilter {
  const val MESSAGE = "Notta telefon numarası, kullanıcı adı ya da sosyal medya hesabı paylaşılamaz."

  private val map = mapOf(
    'ı' to 'i', 'ş' to 's', 'ğ' to 'g', 'ü' to 'u', 'ö' to 'o', 'ç' to 'c', 'â' to 'a', 'î' to 'i', 'û' to 'u',
    '0' to 'o', '1' to 'i', '3' to 'e', '4' to 'a', '5' to 's', '7' to 't', '8' to 'b', '$' to 's',
  )
  private val numbers = setOf(
    "sifir", "bir", "iki", "uc", "dort", "bes", "alti", "yedi", "sekiz", "dokuz", "on", "yirmi", "otuz",
    "kirk", "elli", "altmis", "yetmis", "seksen", "doksan", "yuz",
  )

  // Android'in regex motoru ICU'dur (iOS gibi) ve \b, \d zaten Unicode'a duyarlıdır; bu bayrağı desteklemez.
  // JVM'de (birim testleri) aynı davranış için bayrak gerekir.
  private fun p(s: String): Pattern =
    try { Pattern.compile(s, Pattern.UNICODE_CHARACTER_CLASS) } catch (_: IllegalArgumentException) { Pattern.compile(s) }
  private val phone = p("""(\d[\s\-\.\(\)/_]*){7,}""")
  private val handle = p("""@\s*[\p{L}\p{N}_]""")
  private val url = p("""(https?://|www\.|\.(com|net|org|io|me|tr|co|app|link|ly)(\b|/))""")
  private val platforms = p("""(instagram|insta|inst4|snapchat|snap|telegram|whatsapp|watsap|vatsap|whatsap|tiktok|twitter|facebook|onlyfans|discord|tinder|bumble|linkedin|threads|numara|telefon|kullaniciad|takip|follow|hesabim|hesabima)""")
  private val shorts = p("""\b(ig|igm|sc|tg|wp|wa|fb|tw|dm|tel|gsm|nick|nik|id|add|ekle|face|snp|tt|x)\b""")
  private val user1 = p("""\b\p{L}{2,}[._][\p{L}\p{N}]""")
  private val user2 = p("""\b\p{L}{2,}\d{2,}""")
  private val user3 = p("""[\p{L}\p{N}]_[\p{L}\p{N}]""")
  private val spaced = p("""(insta|snap|tele|whats|tiktok|face|numara|ig|wp|tg)""")
  private val nonLower = Regex("""[^\p{Ll}]""")

  fun containsContact(text: String): Boolean {
    val raw = text.lowercase(Locale("tr", "TR")).replace("̇", "")
    if (raw.isBlank()) return false
    val t = raw.map { map[it] ?: it }.joinToString("")

    if (phone.matcher(raw).find()) return true
    if (handle.matcher(raw).find()) return true
    if (url.matcher(raw).find()) return true
    if (platforms.matcher(t).find()) return true
    if (shorts.matcher(t).find()) return true
    if (user1.matcher(raw).find() || user2.matcher(raw).find() || user3.matcher(raw).find()) return true

    // Harf harf ayrılmış yazım ve yazıyla numara
    var run = ""; var numRun = 0
    for (w in t.split(nonLower)) {
      if (w.length == 1) run += w else {
        if (run.length >= 3 && spaced.matcher(run).find()) return true
        run = ""
      }
      if (w in numbers) { numRun++; if (numRun >= 4) return true } else if (w.isNotEmpty()) numRun = 0
    }
    return run.length >= 3 && spaced.matcher(run).find()
  }
}
