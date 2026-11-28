import SwiftUI

/// Kayıt: ad, doğum yılı (18+), cinsiyet, isteğe bağlı davet kodu. Kurallar sunucuda da denetlenir (complete_onboarding).
struct SetupView: View {
  @Environment(AppModel.self) private var model
  @State private var name = ""
  @State private var year = ""
  @State private var gender: Gender?
  @State private var showInvite = false
  @State private var invite = ""
  @State private var error = ""
  @State private var busy = false
  @FocusState private var focus: Field?
  enum Field { case name, year, invite }

  private var thisYear: Int { Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "Europe/Istanbul")!, from: .now).year! }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Text("Üç bilgi, sonra kamera.").font(Typo.display(34)).displayTracking(34).foregroundStyle(Palette.paper)
          Text("Profilin bundan ibaret. Gerisini karen anlatır.").font(Typo.body(15)).foregroundStyle(Palette.muted)
            .padding(.bottom, 8)
          FieldLabel(title: "Adın") {
            UnposedTextField(placeholder: "Zeynep", text: $name).focused($focus, equals: .name)
              .textContentType(.givenName).submitLabel(.next).onSubmit { focus = .year }
              .onChange(of: name) { _, v in if v.count > 34 { name = String(v.prefix(34)) } }
          }
          FieldLabel(title: "Doğum yılın") {
            UnposedTextField(placeholder: "2001", text: $year, keyboard: .numberPad).focused($focus, equals: .year)
              .onChange(of: year) { _, v in year = String(v.filter(\.isNumber).prefix(4)) }
          }
          FieldLabel(title: "Cinsiyetin") {
            Segmented(options: Gender.allCases, selection: $gender) { $0.label }
          }
          if showInvite {
            FieldLabel(title: "Davet kodu") {
              UnposedTextField(placeholder: "7K2M", text: $invite, capitalization: .characters).focused($focus, equals: .invite)
                .onChange(of: invite) { _, v in invite = String(v.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(8)) }
            }
          } else {
            Button("Davet kodun var mı?") { showInvite = true; focus = .invite }
              .font(Typo.body(14)).underline().foregroundStyle(Palette.muted).frame(minHeight: 44)
          }
          Text(error).font(Typo.body(13)).foregroundStyle(Color(hex: 0xFFB4A3)).frame(minHeight: 20)
            .accessibilityAddTraits(.isStaticText)
        }
        .padding(.top, 48)
      }
      .scrollDismissesKeyboard(.interactively)
      Button { submit() } label: {
        if busy { ProgressView().tint(Palette.accentInk) } else { Text("Kameraya geç") }
      }
      .buttonStyle(.pill(.accent)).disabled(busy)
    }
    .padding(.horizontal, 24).padding(.bottom, 16)
    .onChange(of: [name, year, invite, gender?.rawValue ?? ""]) { error = "" }
  }

  private func submit() {
    let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !n.isEmpty else { return error = "Adını yaz; profilinde bu görünecek." }
    guard let y = Int(year), y > 1920, y <= thisYear else { return error = "Doğum yılını dört haneli yaz, örneğin 2001." }
    guard thisYear - y >= 18 else { return error = "Unposed yalnızca 18 yaş ve üzeri içindir." }
    guard let g = gender else { return error = "Cinsiyet seçeneklerinden birine dokun." }
    error = ""; busy = true; focus = nil
    Task {
      defer { busy = false }
      do {
        let code = invite.trimmingCharacters(in: .whitespaces)
        model.apply(try await API.completeOnboarding(name: n, birthYear: y, gender: g, inviteCode: code.isEmpty ? nil : code))
      } catch {
        self.error = AppError.from(error).errorDescription ?? ""
      }
    }
  }
}
