import SwiftUI

/// Profil (#16'nın ilk parçası): ad, yaş, gerçek şehir, o anki kare ve kalan süre; davet ve çıkış.
struct ProfileView: View {
  @Environment(AppModel.self) private var app
  @State private var confirmSignOut = false

  var body: some View {
    let p = app.profile
    VStack(spacing: 0) {
      SectionHeader(title: "Profil") {
        CreditChip(balance: app.state?.balance ?? 0, suffix: "kredi") { app.show("Kredi ve ödeme duvarı sonraki adımda.") }
      }
      ScrollView {
        if let photo = app.activePhoto, let p {
          ZStack(alignment: .bottomLeading) {
            RemoteImage(path: photo.path, placeholder: photo.thumbPath)
            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: .black.opacity(0.8), location: 1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
              Text("\(p.displayName), \(p.age)").font(Typo.display(30)).displayTracking(30)
              HStack(spacing: 0) {
                Text("\(p.homeCity?.name ?? "") · ")
                Countdown(until: photo.expiresAt, suffix: " kaldı")
              }
              .font(Typo.body(14)).foregroundStyle(Palette.paper.opacity(0.85))
            }
            .padding(.horizontal, 18).padding(.bottom, 16)
          }
          .aspectRatio(4 / 5, contentMode: .fit)
          .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
          .padding(.horizontal, 18)
        } else if let p {
          EmptyCard(title: "\(p.displayName), \(p.age) · \(p.homeCity?.name ?? "")",
                    message: "Şu an yayında karen yok. Profil fotoğrafın, çektiğin son karedir.") {
            Button("Kare çek") { app.cameraOpen = true }.buttonStyle(.pill(.accent, height: 46))
          }
          .padding(.horizontal, 18)
        }
        list {
          if let code = p?.inviteCode {
            ShareLink(item: URL(string: "https://unposed.omegadijital.com/d/\(code)")!) {
              row("Arkadaşını davet et", detail: app.config.int("referral_reward").map { "ikinize de \($0) kredi" })
            }
          }
        }
        list {
          Button { confirmSignOut = true } label: { row("Çıkış yap") }
        }
        #if DEBUG
        Text("Hata ayıklama derlemesi · yerel sunucu").font(Typo.body(12)).foregroundStyle(Palette.muted).padding(.top, 14)
        #endif
        Color.clear.frame(height: 120)
      }
      .scrollIndicators(.hidden)
    }
    .confirmationDialog("Çıkış yapılsın mı?", isPresented: $confirmSignOut, titleVisibility: .visible) {
      Button("Çıkış yap", role: .destructive) { Task { await app.signOut() } }
    }
  }

  private func list<C: View>(@ViewBuilder _ content: () -> C) -> some View {
    VStack(spacing: 0) { content() }
      .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .padding(.horizontal, 18).padding(.top, 10)
  }

  private func row(_ title: String, detail: String? = nil) -> some View {
    HStack {
      Text(title).font(Typo.body(16)).foregroundStyle(Palette.paper)
      Spacer()
      if let detail { Text(detail).font(Typo.body(15)).foregroundStyle(Palette.muted) }
    }
    .padding(.horizontal, 16).frame(minHeight: 48).contentShape(Rectangle())
  }
}
