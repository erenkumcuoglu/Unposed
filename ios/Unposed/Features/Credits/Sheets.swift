import SwiftUI

/// Alttan açılan pencerelerin ortak görünümü (prototip .sheet).
private struct SheetChrome: ViewModifier {
  var detents: Set<PresentationDetent> = [.medium]
  func body(content: Content) -> some View {
    content
      .padding(.horizontal, 20).padding(.top, 28)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .presentationDetents(detents)
      .presentationBackground(Palette.surface)
      .presentationCornerRadius(28)
      .presentationDragIndicator(.visible)
  }
}

private extension View {
  func sheetChrome(_ detents: Set<PresentationDetent> = [.medium]) -> some View { modifier(SheetChrome(detents: detents)) }
}

private struct SheetTitle: View {
  let title: String
  let message: String?
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
      if let message { Text(message).font(Typo.body(15)).foregroundStyle(Palette.muted) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

// MARK: - Akış filtresi (#20): Herkes / Kadınlar / Erkekler, filter_hours boyunca açık

struct FilterSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var pick: String?
  @State private var busy = false
  private static let options = ["all", "k", "e"]
  private static func label(_ g: String) -> String { ["all": "Herkes", "k": "Kadınlar", "e": "Erkekler"][g] ?? g }

  private var active: FeedFilter? { app.state?.filter.flatMap { $0.until > .now ? $0 : nil } }

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      VStack(alignment: .leading, spacing: 8) {
        Text("Akışta kimler olsun?").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
        if let active {
          HStack(spacing: 0) { Text("Filtren açık: "); Countdown(until: active.until) }
            .font(Typo.body(15)).foregroundStyle(Palette.muted)
        } else {
          Text("Filtre \(app.config.cost("filter_hours")) saat açık kalır.").font(Typo.body(15)).foregroundStyle(Palette.muted)
        }
      }
      Segmented(options: Self.options, selection: $pick, title: Self.label)
      Button { Task { await apply() } } label: {
        if busy { ProgressView().tint(Palette.accentInk) } else { Text(buttonTitle) }
      }
      .buttonStyle(.pill(.accent)).disabled(busy)
    }
    .sheetChrome([.height(262)])
    .onAppear { pick = active?.gender ?? "all" }
  }

  private var buttonTitle: String {
    let p = pick ?? "all"
    if active != nil || p == "all" { return "Uygula" }
    return "\(app.config.cost("filter_hours")) saat aç · \(app.config.cost("cost_filter")) kredi"
  }

  private func apply() async {
    let p = pick ?? "all"
    busy = true; defer { busy = false }
    if await app.spend(.filter, { try await API.setFilter(p) }) {
      dismiss()
      app.show(p == "all" ? "Akışta herkes görünüyor." : "Akışta yalnızca \(Self.label(p).lowercased()) görünüyor.")
    } else if app.paywall != nil { dismiss() }
  }
}

// MARK: - Akış şehri (#20): kendi şehrine dönmek ücretsiz, başka şehre günde bir ücretsiz

struct CitySheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var busy = false

  private var home: City? { app.profile?.homeCity }
  private var current: City? { app.profile?.feedCity ?? home }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      SheetTitle(title: "Hangi şehrin akışı?", message: (app.state?.freeCityChangeLeft ?? true
        ? "Bugünkü ücretsiz değişikliğin duruyor."
        : "Bugünkü ücretsiz değişikliğini kullandın; yenisi \(app.config.cost("cost_city_change")) kredi.") + " Kendi şehrine dönmek ücretsiz.")
      CityList(pinned: [current, home].compactMap { $0 }, busy: busy) { c in
        c == current ? ("şu an buradasın", true) : c == home ? ("konumun", false) : nil
      } onPick: { c in Task { await pick(c) } }
    }
    .sheetChrome([.medium, .large])
  }

  private func pick(_ c: City) async {
    guard c != current else { dismiss(); return }
    busy = true; defer { busy = false }
    if await app.spend(.city, { try await API.setFeedCity(c.id) }) {
      dismiss()
      app.show("Akışın artık \(c.name).")
    } else if app.paywall != nil { dismiss() }
  }
}

/// 81 il: arama kutusu ve liste. Akış şehri (CitySheet) ve kayıttaki elle il seçimi (CityPickView) ortak kullanır.
struct CityList: View {
  var pinned: [City] = []
  var busy = false
  /// Satırın sağındaki etiket ve vurgulu olup olmadığı.
  var tag: (City) -> (String, Bool)? = { _ in nil }
  let onPick: (City) -> Void
  @State private var cities: [City] = []
  @State private var query = ""

  private var shown: [City] {
    let tr = Locale(identifier: "tr_TR")
    let q = query.trimmingCharacters(in: .whitespaces).lowercased(with: tr)
    let list = q.isEmpty ? cities : cities.filter { $0.name.lowercased(with: tr).contains(q) }
    func rank(_ c: City) -> Int { pinned.firstIndex(of: c) ?? pinned.count }
    return list.sorted { a, b in rank(a) != rank(b) ? rank(a) < rank(b) : a.name.compare(b.name, locale: tr) == .orderedAscending }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      UnposedTextField(placeholder: "Şehir ara", text: $query)
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(shown, id: \.id) { c in
            let t = tag(c)
            Button { onPick(c) } label: {
              HStack {
                Text(c.name).font(Typo.body(16, weight: t?.1 == true ? .semibold : .regular))
                Spacer()
                Text(t?.0 ?? "").font(Typo.body(13)).foregroundStyle(t?.1 == true ? Palette.accent : Palette.muted)
              }
              .foregroundStyle(Palette.paper)
              .frame(minHeight: 50).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(busy)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
          }
        }
      }
      .scrollIndicators(.hidden)
    }
    .task { if let l = try? await API.cities() { cities = l } }
  }
}

// MARK: - Bildirimler (k18)

/// Sistem izni ve üç olayın tercihi (yeni mesaj, beğeni, eşleşme). Tercih sunucuda (set_push_prefs).
struct NotificationsSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.openURL) private var openURL
  @State private var push = Push.shared
  @State private var prefs: API.PushPrefs?

  private var allowed: Bool { [.authorized, .provisional, .ephemeral].contains(push.status) }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      SheetTitle(title: "Bildirimler", message: allowed
        ? "Bildirimde kimin yazdığı ya da ne yazdığı görünmez; uygulamayı açınca görürsün."
        : "Yeni mesaj, beğeni ve eşleşmeden haberin olsun. Bildirimde isim ve içerik görünmez.")
      if allowed {
        VStack(spacing: 0) {
          toggle("Yeni mesaj", \.messages)
          Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16)
          toggle("Beğeni", \.likes)
          Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16)
          toggle("Eşleşme", \.matches)
        }
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      } else if push.status == .denied {
        Button("Ayarlar'dan bildirimleri aç") { openURL(URL(string: UIApplication.openNotificationSettingsURLString)!) }
          .buttonStyle(.pill(.accent))
      } else {
        Button("Bildirimleri aç") { Task { await push.request() } }.buttonStyle(.pill(.accent))
      }
    }
    .sheetChrome([.height(340)])
    .task { await push.refreshStatus(); prefs = try? await API.pushPrefs() }
  }

  private func toggle(_ title: String, _ key: WritableKeyPath<API.PushPrefs, Bool>) -> some View {
    Button {
      guard var p = prefs else { return }
      p[keyPath: key].toggle()
      prefs = p
      Task {
        do { prefs = try await API.setPushPrefs(p) } catch { app.show(AppError.from(error).errorDescription) }
      }
    } label: {
      HStack {
        Text(title).font(Typo.body(16)).foregroundStyle(Palette.paper)
        Spacer()
        Text(prefs.map { $0[keyPath: key] ? "Açık" : "Kapalı" } ?? "").font(Typo.body(15)).foregroundStyle(Palette.muted)
      }
      .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
    }
    .buttonStyle(.plain).disabled(prefs == nil)
  }
}

// MARK: - Davet (#22)

struct InviteSheet: View {
  @Environment(AppModel.self) private var app
  @State private var copied = false
  @State private var data: API.Referrals?
  private var url: URL? { app.profile.map { AppInfo.invite($0.inviteCode) } }
  private var referrer: Int { data?.rules.referrer ?? app.config.int("referral_reward_referrer") ?? 15 }
  private var referee: Int { data?.rules.referee ?? app.config.int("referral_reward_referee") ?? 10 }
  private var bonus: Int { data?.rules.purchaseBonus ?? app.config.int("referral_purchase_bonus") ?? 5 }
  private var days: Int { data?.rules.purchaseDays ?? app.config.int("referral_purchase_days") ?? 90 }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        SheetTitle(title: "Arkadaşını getir, kredi kazan.",
                   message: "Arkadaşın bağlantınla katılıp ilk karesini paylaşınca sen \(referrer), o \(referee) kredi kazanır. "
                     + "İlk \(days) gününde yaptığı her satın almada sana \(bonus) kredi daha.")
        if let d = data, d.invited > 0 {
          HStack(spacing: 10) {
            stat("\(d.joined)", "katıldı")
            stat("\(d.earned)", "kazandın")
            if d.pending > 0 { stat("+\(d.pending)", "yolda") }
          }
        }
        if let url {
          HStack {
            Text(url.absoluteString.replacingOccurrences(of: "https://", with: "")).font(Typo.body(15)).foregroundStyle(Palette.paper)
              .lineLimit(1).truncationMode(.middle)
            Spacer()
            Button(copied ? "Kopyalandı" : "Kopyala") { UIPasteboard.general.url = url; copied = true }
              .font(Typo.body(15, weight: .semibold)).foregroundStyle(Palette.accent)
          }
          .padding(.horizontal, 16).frame(height: 52)
          .background(Palette.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
          .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.line))
          ShareLink(item: url, message: Text("Unposed'a bağlantımla katıl; ilk kareni paylaşınca \(referee) kredi senin.")) {
            Text("Bağlantıyı paylaş")
          }
          .buttonStyle(.pill(.accent))
          .simultaneousGesture(TapGesture().onEnded { Telemetry.inviteShared() })
        }
        if let people = data?.people, !people.isEmpty {
          VStack(spacing: 0) {
            ForEach(people) { p in
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text(p.name ?? "Bir kullanıcı").font(Typo.body(16)).foregroundStyle(p.name == nil ? Palette.muted : Palette.paper)
                  Text(p.hidden == true ? (p.joined ? "Katıldı" : "Bekliyor") : p.joined ? (p.bonusUntil.map { $0 > .now } == true ? "Satın almaları \(p.bonusUntil!.formatted(.dateTime.day().month(.wide))) tarihine kadar kazandırır"
                                                        : "Katıldı")
                                : "İlk karesini bekliyor")
                    .font(Typo.body(13)).foregroundStyle(Palette.muted)
                }
                Spacer()
              }
              .padding(.horizontal, 16).frame(minHeight: 56)
              .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16) }
            }
          }
          .background(Palette.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        Text(footnote).font(Typo.body(12.5)).foregroundStyle(Palette.muted).tint(Palette.paper)
      }
    }
    .scrollIndicators(.hidden)
    .sheetChrome([.large])
    .task { data = try? await API.myReferrals() }
  }

  /// Dipnot ve sözleşmenin davet programı maddesine (13.13) bağlantı.
  private var footnote: AttributedString {
    let url = URL(string: AppInfo.terms.absoluteString + "#13-kredi-ve-satin-alma-kosullari") ?? AppInfo.terms
    let md = "Krediler davet ettiğin kişinin ilk karesinden sonra hesabına geçer. Satın alma kredisi, iade süresi için "
      + "\(data?.rules.delayHours ?? 48) saat sonra yazılır. [Koşullar](\(url.absoluteString))"
    var a = (try? AttributedString(markdown: md)) ?? AttributedString(md)
    for run in a.runs where run.link != nil { a[run.range].underlineStyle = .single }
    return a
  }

  private func stat(_ value: String, _ label: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(value).font(Typo.display(26)).foregroundStyle(Palette.paper).monospacedDigit()
      Text(label).font(Typo.body(13)).foregroundStyle(Palette.muted)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(14)
    .background(Palette.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

/// Profil'deki davet tanıtım kartı: kural tek cümlede, kazanç varsa altında.
struct InvitePromoCard: View {
  @Environment(AppModel.self) private var app
  let open: () -> Void
  @State private var earned = 0
  var body: some View {
    let referrer = app.config.int("referral_reward_referrer") ?? 15
    let referee = app.config.int("referral_reward_referee") ?? 10
    let bonus = app.config.int("referral_purchase_bonus") ?? 5
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text("+\(referrer)").font(Typo.display(34)).foregroundStyle(Palette.accent).monospacedDigit()
        Text("kredi her arkadaşın için").font(Typo.body(15, weight: .semibold)).foregroundStyle(Palette.paper)
      }
      Text("Arkadaşın \(referee) kredi alır. Onun her satın almasında sana \(bonus) kredi daha.")
        .font(Typo.body(14)).foregroundStyle(Palette.muted)
      if earned > 0 {
        Text("Şimdiye kadar davetlerden \(earned) kredi kazandın.").font(Typo.body(13)).foregroundStyle(Palette.paper)
      }
      Button("Arkadaşını davet et", action: open).buttonStyle(.pill(.accent, height: 46)).padding(.top, 8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(18)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    .task(id: app.revision) { earned = (try? await API.myReferrals())?.earned ?? earned }
  }
}

// MARK: - Engellenenler (#16)

struct BlockedSheet: View {
  @Environment(AppModel.self) private var app
  @State private var list: [BlockedUser]?

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      SheetTitle(title: "Engellenenler", message: "Engellediğin kişiler seni ve kareni görmez, sana yazamaz.")
      if let list, list.isEmpty {
        Text("Kimseyi engellemedin.").font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.top, 8)
      }
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(list ?? []) { u in
            HStack {
              Text(u.displayName).font(Typo.body(16)).foregroundStyle(Palette.paper)
              Spacer()
              Button("Engeli kaldır") { Task { await unblock(u) } }
                .font(Typo.body(14, weight: .semibold)).foregroundStyle(Palette.accent)
            }
            .frame(minHeight: 50)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 1) }
          }
        }
      }
    }
    .sheetChrome([.medium, .large])
    .task { list = try? await API.blocks() }
  }

  private func unblock(_ u: BlockedUser) async {
    do {
      try await API.unblock(u.userId)
      list?.removeAll { $0.id == u.id }
      app.revision += 1
      app.show("\(u.displayName) için engel kaldırıldı.")
    } catch { app.show(AppError.from(error).errorDescription) }
  }
}

// MARK: - Hesap silme (#16)

struct DeleteAccountSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      SheetTitle(title: "Hesabını silmek üzeresin.",
                 message: "Hesabın, karen, eşleşmelerin, sohbetlerin ve fotoğrafların kalıcı olarak silinir. "
                   + "Kalan \(app.state?.balance ?? 0) kredin de silinir, iade edilmez. Geri alınamaz.")
      Text("Hakkında ya da senin yaptığın bir rapor varsa, yasal yükümlülük nedeniyle raporun kimliğinden ayrılmış özeti ve raporlanan içerik belirli bir süre saklanır.")
        .font(Typo.body(13)).foregroundStyle(Palette.muted)
      Button { Task { await delete() } } label: {
        if busy { ProgressView().tint(Palette.ink) } else { Text("Hesabımı kalıcı olarak sil") }
      }
      .buttonStyle(.pill(.danger)).disabled(busy).padding(.top, 6)
      Button("Vazgeç") { dismiss() }.buttonStyle(.pill(.ghost)).disabled(busy)
    }
    .sheetChrome([.height(380)])
  }

  private func delete() async {
    busy = true; defer { busy = false }
    do {
      // Apple ile girilen hesapta Apple belirteci iptal edilir (Apple şartı). Taze yetki kodu için Apple penceresi bir kez açılır;
      // kullanıcı onaylamazsa silme yapılmaz. Sunucudaki iptal başarısız olsa da hesap silinir; sorun sunucu kaydında görünür.
      if SocialAuth.isAppleUser {
        guard let code = try? await SocialAuth.appleAuthorizationCode() else {
          app.show("Hesabını silmek için Apple ile onaylaman gerekiyor.")
          return
        }
        await API.revokeApple(code: code)
      }
      try await API.deleteAccount()
      dismiss()
      await app.signOut()
    } catch { app.show(AppError.from(error).errorDescription) }
  }
}
