import Foundation

/// Notta iletişim bilgisi engeli: telefon, @kullanıcı, adres, platform adları ve kısaltmaları, kullanıcı adına benzeyen girişler.
/// Sunucudaki private.contains_contact ile aynı kurallar; asıl denetim sunucuda, bu yazarken anında uyarmak için.
enum ContactFilter {
  static let message = "Notta telefon numarası, kullanıcı adı ya da sosyal medya hesabı paylaşılamaz."

  static func containsContact(_ text: String) -> Bool {
    let raw = text.lowercased(with: Locale(identifier: "tr_TR")).replacingOccurrences(of: "\u{0307}", with: "")
    if raw.trimmingCharacters(in: .whitespaces).isEmpty { return false }
    let map: [Character: Character] = ["ı": "i", "ş": "s", "ğ": "g", "ü": "u", "ö": "o", "ç": "c", "â": "a", "î": "i", "û": "u",
                                       "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "8": "b", "$": "s"]
    let t = String(raw.map { map[$0] ?? $0 })

    if matches(raw, #"(\d[\s\-\.\(\)/_]*){7,}"#) { return true }
    if matches(raw, #"@\s*[\p{L}\p{N}_]"#) { return true }
    if matches(raw, #"(https?://|www\.|\.(com|net|org|io|me|tr|co|app|link|ly)(\b|/))"#) { return true }
    if matches(t, #"(instagram|insta|inst4|snapchat|snap|telegram|whatsapp|watsap|vatsap|whatsap|tiktok|twitter|facebook|onlyfans|discord|tinder|bumble|linkedin|threads|numara|telefon|kullaniciad|takip|follow|hesabim|hesabima)"#) { return true }
    if matches(t, #"\b(ig|igm|sc|tg|wp|wa|fb|tw|dm|tel|gsm|nick|nik|id|add|ekle|face|snp|tt|x)\b"#) { return true }
    if matches(raw, #"\b\p{L}{2,}[._][\p{L}\p{N}]"#) || matches(raw, #"\b\p{L}{2,}\d{2,}"#) || matches(raw, #"[\p{L}\p{N}]_[\p{L}\p{N}]"#) { return true }

    // Harf harf ayrılmış yazım ve yazıyla numara
    let numbers: Set<String> = ["sifir", "bir", "iki", "uc", "dort", "bes", "alti", "yedi", "sekiz", "dokuz", "on", "yirmi", "otuz",
                                "kirk", "elli", "altmis", "yetmis", "seksen", "doksan", "yuz"]
    var run = "", numRun = 0
    let spaced = #"(insta|snap|tele|whats|tiktok|face|numara|ig|wp|tg)"#
    for w in t.components(separatedBy: CharacterSet.lowercaseLetters.inverted) {
      if w.count == 1 { run += w } else {
        if run.count >= 3 && matches(run, spaced) { return true }
        run = ""
      }
      if numbers.contains(w) { numRun += 1; if numRun >= 4 { return true } } else if !w.isEmpty { numRun = 0 }
    }
    return run.count >= 3 && matches(run, spaced)
  }

  private static func matches(_ s: String, _ pattern: String) -> Bool {
    s.range(of: pattern, options: .regularExpression) != nil
  }
}

/// Görünen adda telefon numarası olmasın: sunucudaki kuralın aynısı (private.name_has_phone_digits).
/// Boşluk . - _ ( ) + / atıldıktan sonra iki rakam yan yana ya da toplam ikiden fazla rakam varsa geçersiz.
/// Her Unicode rakamı sayılır (tam genişlik, Arapça-Hint vb.). Son söz sunucuda.
enum NameDigits {
  static let message = "Adında art arda rakam olamaz."

  static func invalid(_ name: String) -> Bool {
    let skip = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".-_()+/"))
    let scalars = name.precomposedStringWithCompatibilityMapping.unicodeScalars.filter { !skip.contains($0) }
    var total = 0, run = 0
    for u in scalars {
      if u.properties.numericType == .decimal {
        total += 1; run += 1
        if run >= 2 || total > 2 { return true }
      } else {
        run = 0
      }
    }
    return false
  }
}
