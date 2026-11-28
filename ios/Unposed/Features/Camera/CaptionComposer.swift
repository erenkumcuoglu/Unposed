import SwiftUI

/// Kareye duygu ve kısa not (isteğe bağlı). Not kare başına bir kez yazılır, en fazla 140 karakter.
struct CaptionComposer: View {
  @Binding var mood: Mood?
  @Binding var note: String
  var onPhoto = true
  @FocusState private var focused: Bool
  private var blocked: Bool { ContactFilter.containsContact(note) }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(Mood.allCases) { m in
            let on = mood == m
            Button { withAnimation(.easeOut(duration: 0.15)) { mood = on ? nil : m } } label: {
              HStack(spacing: 4) {
                Text(m.emoji).font(.system(size: 18))
                Text(m.label).font(Typo.body(13.5, weight: .medium))
              }
              .padding(.horizontal, 11).frame(height: 36)
              .foregroundStyle(on ? Palette.ink : Palette.paper)
              .background(on ? Palette.paper : Palette.surface.opacity(onPhoto ? 0.85 : 1), in: Capsule())
              .overlay(Capsule().strokeBorder(on ? .clear : Palette.line))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
          }
        }
        .padding(.horizontal, 18)
      }
      .scrollIndicators(.hidden)
      HStack(spacing: 8) {
        TextField("", text: $note, prompt: Text("Şu an aklından ne geçiyor? (isteğe bağlı)").foregroundStyle(Palette.placeholder), axis: .vertical)
          .lineLimit(1...3)
          .font(Typo.body(15)).foregroundStyle(Palette.paper).tint(Palette.accent)
          .focused($focused)
          .submitLabel(.done)
          .onChange(of: note) { _, t in
            if t.contains("\n") { note = t.replacingOccurrences(of: "\n", with: " "); focused = false }
            if note.count > 140 { note = String(note.prefix(140)) }
          }
        Text("\(140 - note.count)").font(Typo.body(12)).monospacedDigit().foregroundStyle(Palette.muted)
      }
      .padding(.horizontal, 14).padding(.vertical, 11)
      .background(Palette.surface.opacity(onPhoto ? 0.85 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(blocked ? Palette.danger : Palette.line))
      .padding(.horizontal, 18)
      if blocked {
        Text(ContactFilter.message).font(Typo.body(12.5, weight: .medium)).foregroundStyle(Palette.danger)
          .padding(.horizontal, 22)
      }
    }
  }
}

/// Profil'den, paylaşılmış kareye sonradan duygu ve not ekleme (bir kez).
struct CaptionSheet: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var mood: Mood?
  @State private var note = ""
  @State private var busy = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Karene bir his ekle.").font(Typo.display(28)).displayTracking(28).foregroundStyle(Palette.paper)
        .padding(.horizontal, 20)
      Text("Kareni açan herkes görür. Bu kare için bir kez yazılır, sonra değiştirilemez.")
        .font(Typo.body(15)).foregroundStyle(Palette.muted).padding(.horizontal, 20)
      CaptionComposer(mood: $mood, note: $note, onPhoto: false).padding(.horizontal, 2)
      Button { Task { await save() } } label: {
        if busy { ProgressView().tint(Palette.accentInk) } else { Text("Ekle") }
      }
      .buttonStyle(.pill(.accent)).padding(.horizontal, 20)
      .disabled(busy || ContactFilter.containsContact(note) || (mood == nil && note.trimmingCharacters(in: .whitespaces).isEmpty))
    }
    .padding(.top, 28)
    .frame(maxHeight: .infinity, alignment: .top)
    .presentationDetents([.height(390)])
    .presentationBackground(Palette.surface)
    .presentationCornerRadius(28)
    .presentationDragIndicator(.visible)
  }

  private func save() async {
    busy = true; defer { busy = false }
    do {
      let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
      app.apply(try await API.setCaption(mood: mood, note: n.isEmpty ? nil : n))
      dismiss()
    } catch { app.show(AppError.from(error).errorDescription) }
  }
}
