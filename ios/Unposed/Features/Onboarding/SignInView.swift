import SwiftUI
import Supabase

/// Giriş: Apple ve Google (#6). Apple kuruluş hesabı ve Google kimlik bilgileri gelene kadar bu ikisi çalışmaz;
/// hata ayıklama derlemesinde yerel sunucuya geçici bir geliştirici girişi vardır. Yayın derlemesine girmez (#if DEBUG).
struct SignInView: View {
  @Environment(AppModel.self) private var model
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Wordmark()
      Spacer()
      Text("Tek dokunuşla içeridesin.").font(Typo.display(38)).displayTracking(38).foregroundStyle(Palette.paper)
        .padding(.bottom, 12)
      Text("Şifre yok, form yok. Hesabın yalnızca seni tanımak için.").font(Typo.body(15)).foregroundStyle(Palette.muted)
        .padding(.bottom, 28)
      Button { pending("Apple") } label: { Label("Apple ile devam et", systemImage: "apple.logo") }
        .buttonStyle(.pill(.paper))
      Button { pending("Google") } label: { Label("Google ile devam et", systemImage: "g.circle") }
        .buttonStyle(.pill(.ghost)).padding(.top, 12)
      #if DEBUG
      DevSignInButton(busy: $busy).padding(.top, 12)
      #endif
      Text("Devam ederek 18 yaşından büyük olduğunu beyan eder, \(Text("Kullanım Şartları").underline())'nı ve \(Text("Topluluk Kuralları").underline())'nı kabul edersin.")
        .font(Typo.body(12.5)).foregroundStyle(Palette.muted).lineSpacing(3).padding(.top, 18)
    }
    .padding(.horizontal, 24).padding(.top, 48).padding(.bottom, 16)
    .disabled(busy)
  }

  private func pending(_ provider: String) {
    model.show("\(provider) ile giriş henüz bağlanmadı.")
  }
}

#if DEBUG
/// GEÇİCİ geliştirici girişi: yerel Supabase'te anonim oturum açar (supabase/config.toml'da yalnızca yerelde açık).
/// Apple ve Google girişi bağlanınca kaldırılır. Yayın derlemesinde derlenmez.
private struct DevSignInButton: View {
  @Environment(AppModel.self) private var model
  @Binding var busy: Bool
  var body: some View {
    Button {
      busy = true
      Task {
        defer { busy = false }
        do { try await Backend.client.auth.signInAnonymously() } catch { model.show(AppError.from(error).localizedDescription) }
      }
    } label: {
      VStack(spacing: 2) {
        Text("Geliştirici girişi").font(Typo.body(15, weight: .semibold))
        Text("Yalnızca hata ayıklama derlemesi · yerel sunucu").font(Typo.body(11.5)).foregroundStyle(Palette.muted)
      }
      .frame(maxWidth: .infinity, minHeight: 56)
      .foregroundStyle(Palette.paper)
      .overlay(Capsule().strokeBorder(Palette.accent, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }
    .buttonStyle(.plain)
  }
}
#endif
