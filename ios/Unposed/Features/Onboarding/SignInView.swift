import SwiftUI
import Supabase

/// Giriş: Apple ve Google (#6), ikisi de Supabase'e kimlik belirteci verir (Core/SocialAuth.swift).
/// Hata ayıklama derlemesinde yerel sunucuya geçici bir geliştirici girişi de vardır; yayın derlemesine girmez (#if DEBUG).
struct SignInView: View {
  @Environment(AppModel.self) private var model
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Logo()
      Spacer()
      Text("Tek dokunuşla içeridesin.").font(Typo.display(38)).displayTracking(38).foregroundStyle(Palette.paper)
        .padding(.bottom, 12)
      Text("Şifre yok, form yok. Hesabın yalnızca seni tanımak için.").font(Typo.body(15)).foregroundStyle(Palette.muted)
        .padding(.bottom, 28)
      Button { run(SocialAuth.signInWithApple) } label: { Label("Apple ile devam et", systemImage: "apple.logo") }
        .buttonStyle(.pill(.paper))
      // Google istemci kimliği girilmemiş derlemede düğme hiç görünmez (Apple 2.1: çalışmayan düğme olmaz).
      if AppInfo.googleClientID != nil {
        Button { run(SocialAuth.signInWithGoogle) } label: { Label("Google ile devam et", systemImage: "g.circle") }
          .buttonStyle(.pill(.ghost)).padding(.top, 12)
      }
      #if DEBUG
      DevSignInButton(busy: $busy).padding(.top, 12)
      #endif
      Text(consent)
        .font(Typo.body(12.5)).foregroundStyle(Palette.muted).tint(Palette.paper).lineSpacing(3).padding(.top, 18)
    }
    .padding(.horizontal, 24).padding(.top, 48).padding(.bottom, 16)
    .disabled(busy)
  }

  /// Sözleşme onayı (App Store 1.2): şartlar, kurallar, gizlilik ve KVKK ayrı ayrı bağlantı.
  private var consent: AttributedString {
    let md = "Devam ederek 18 yaşından büyük olduğunu beyan eder, [Kullanım Şartları](\(AppInfo.terms.absoluteString))'nı ve "
      + "[Topluluk Kuralları](\(AppInfo.community.absoluteString))'nı kabul edersin. "
      + "[Gizlilik Politikası](\(AppInfo.privacy.absoluteString)) ile [KVKK Aydınlatma Metni](\(AppInfo.kvkk.absoluteString))'ni okuduğunu onaylarsın."
    var a = (try? AttributedString(markdown: md)) ?? AttributedString(md)
    for run in a.runs where run.link != nil { a[run.range].underlineStyle = .single }
    return a
  }

  private func run(_ action: @escaping @MainActor () async throws -> Void) {
    busy = true
    Task {
      defer { busy = false }
      do { try await action(); Telemetry.step(.signIn) } catch {
        if let e = error as? SocialAuthError { model.show(e.errorDescription) } else { model.show(AppError.from(error).errorDescription) }
      }
    }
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
        do { try await Backend.client.auth.signInAnonymously(); Telemetry.step(.signIn) } catch { model.show(AppError.from(error).errorDescription) }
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
