import SwiftUI

/// Kayıt: ad, doğum tarihi (gün/ay/yıl; tam yaş 18+, d28), cinsiyet, isteğe bağlı davet kodu.
/// Kurallar sunucuda da denetlenir (complete_onboarding). Profilde yalnız yaş görünür.
struct SetupView: View {
  @Environment(AppModel.self) private var model
  @State private var name = ""
  @State private var day = ""
  @State private var month = ""
  @State private var year = ""
  @State private var gender: Gender?
  @State private var showInvite = false
  @State private var invite = ""
  @State private var error = ""
  @State private var busy = false
  @FocusState private var focus: Field?
  enum Field { case name, day, month, year, invite }

  private static var calendar: Calendar {
    var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Istanbul")!; return c
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Text("Üç bilgi, sonra kamera.").font(Typo.display(34)).displayTracking(34).foregroundStyle(Palette.paper)
          Text("Profilin bundan ibaret. Gerisini karen anlatır.").font(Typo.body(15)).foregroundStyle(Palette.muted)
            .padding(.bottom, 8)
          FieldLabel(title: "Adın") {
            UnposedTextField(placeholder: "Zeynep", text: $name).focused($focus, equals: .name)
              .textContentType(.givenName).submitLabel(.next).onSubmit { focus = .day }
              .onChange(of: name) { _, v in
                if v.count > 34 { name = String(v.prefix(34)) }
                error = NameDigits.invalid(name) ? NameDigits.message : ""
              }
          }
          FieldLabel(title: "Doğum tarihin") {
            VStack(alignment: .leading, spacing: 8) {
              HStack(spacing: 10) {
                UnposedTextField(placeholder: "Gün", text: $day, keyboard: .numberPad).focused($focus, equals: .day)
                  .frame(width: 88)
                  .onChange(of: day) { _, v in day = digits(v, 2); if day.count == 2 { focus = .month } }
                UnposedTextField(placeholder: "Ay", text: $month, keyboard: .numberPad).focused($focus, equals: .month)
                  .frame(width: 88)
                  .onChange(of: month) { _, v in month = digits(v, 2); if month.count == 2 { focus = .year } }
                UnposedTextField(placeholder: "Yıl", text: $year, keyboard: .numberPad).focused($focus, equals: .year)
                  .onChange(of: year) { _, v in year = digits(v, 4) }
              }
              .textContentType(.birthdate)
              Text("Profilinde yalnızca yaşın görünür.").font(Typo.body(13)).foregroundStyle(Palette.muted)
            }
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
          Text(error).font(Typo.body(13)).foregroundStyle(Palette.danger).frame(minHeight: 20)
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
    .onChange(of: [day, month, year, invite, gender?.rawValue ?? ""]) { error = "" }
  }

  private func submit() {
    let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !n.isEmpty else { return error = "Adını yaz; profilinde bu görünecek." }
    guard !NameDigits.invalid(n) else { return error = NameDigits.message }
    let cal = Self.calendar
    guard let d = Int(day), let m = Int(month), let y = Int(year), year.count == 4,
          let birth = cal.date(from: DateComponents(year: y, month: m, day: d)),
          cal.component(.day, from: birth) == d, cal.component(.month, from: birth) == m,
          y >= 1920, birth <= .now
    else { return error = "Doğum tarihini gün, ay ve yıl olarak yaz; örneğin 07 03 2001." }
    guard let age = cal.dateComponents([.year], from: birth, to: .now).year, age >= 18 else {
      return error = "Unposed yalnızca 18 yaş ve üzeri içindir."
    }
    guard let g = gender else { return error = "Cinsiyet seçeneklerinden birine dokun." }
    error = ""; busy = true; focus = nil
    Task {
      defer { busy = false }
      do {
        let code = invite.trimmingCharacters(in: .whitespaces)
        let s = try await API.completeOnboarding(name: n, birthDate: String(format: "%04d-%02d-%02d", y, m, d), gender: g, inviteCode: code.isEmpty ? nil : code)
        Telemetry.step(.profile)
        AdMeasurement.shared.registrationCompleted()
        model.apply(s)
      } catch {
        self.error = AppError.from(error).errorDescription ?? ""
      }
    }
  }

  private func digits(_ v: String, _ n: Int) -> String { String(v.filter(\.isNumber).prefix(n)) }
}
