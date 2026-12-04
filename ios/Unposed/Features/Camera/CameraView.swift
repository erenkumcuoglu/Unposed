import AVFoundation
import SwiftUI

/// Kamera: çek → cihazda kontrol → Yeniden çek / Paylaş. Galeri kapalı.
/// Sohbetten açılınca kare akışa değil sohbete gider (chatSend).
struct CameraView: View {
  @Environment(AppModel.self) private var model
  var chatSend: ((FramePipeline.Output) async throws -> Void)? = nil
  @Environment(\.dismiss) private var dismiss
  @State private var camera = CameraController()
  @State private var access: Bool?
  @State private var shot: FramePipeline.Output?
  @State private var flash = false
  @State private var busy = false
  @State private var rejection: String?
  @State private var sampleSeed = Int.random(in: 0..<1000)
  @State private var mood: Mood?
  @State private var caption = ""

  private var useSample: Bool {
    #if targetEnvironment(simulator)
    return !CameraController.hasCamera
    #else
    return false
    #endif
  }

  var body: some View {
    ZStack {
      Palette.ink.ignoresSafeArea()
      Color.clear.overlay { preview }.clipped().ignoresSafeArea()
      Color.white.opacity(flash ? 0.9 : 0).ignoresSafeArea().allowsHitTesting(false)
      VStack(spacing: 0) {
        HStack {
          RoundIconButton(systemName: "xmark", label: "Kapat") { dismiss() }
          Spacer()
          Text("Galeri kapalı").font(Typo.body(13.5, weight: .medium))
            .padding(.horizontal, 13).frame(height: 36)
            .background(Palette.surface, in: Capsule()).overlay(Capsule().strokeBorder(Palette.line))
        }
        .padding(.horizontal, 16).padding(.top, 8)
        if useSample {
          Text("Simülatör: kamera yok, örnek kare kullanılıyor")
            .font(Typo.body(12, weight: .semibold)).foregroundStyle(Palette.accentInk)
            .padding(.horizontal, 10).padding(.vertical, 5).background(Palette.accent, in: Capsule()).padding(.top, 10)
        }
        Spacer()
        if let rejection {
          checkBanner(rejection, ok: false)
        } else if shot != nil {
          checkBanner("Cihazında kontrol edildi, kare uygun.", ok: true)
          if chatSend == nil { CaptionComposer(mood: $mood, note: $caption).padding(.bottom, 12) }
        }
        controls.padding(.horizontal, 18).padding(.bottom, 20)
      }
    }
    .statusBarHidden()
    .toastHost()
    .paywallHost()
    .task {
      guard !useSample else { access = true; return }
      access = await CameraController.requestAccess()
      if access == true { camera.start() }
    }
    .onDisappear { camera.stop() }
  }

  @ViewBuilder private var preview: some View {
    if let shot {
      Image(uiImage: shot.preview).resizable().scaledToFill()
    } else if useSample {
      #if targetEnvironment(simulator)
      Image(uiImage: SimulatorSampleFrame.make(seed: sampleSeed)).resizable().scaledToFill()
      #endif
    } else if access == false {
      VStack(spacing: 14) {
        Text("Kameraya erişim kapalı.").font(Typo.display(24)).foregroundStyle(Palette.paper)
        Text("Kare paylaşmak için Ayarlar'dan kamerayı aç.").font(Typo.body(15)).foregroundStyle(Palette.muted)
        Button("Ayarlar'ı aç") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
          .buttonStyle(.pill(.ghost, height: 46)).frame(width: 200)
      }
      .padding(24)
    } else {
      CameraPreview(session: camera.session)
    }
  }

  private var note: String {
    if chatSend != nil { return "Sohbete yalnızca şimdi çektiğin kare gider." }
    return model.activePhoto != nil ? "Yeni kare, şu anki karenin yerini alır." : "Bu kare 24 saat profil fotoğrafın olur ve akışa düşer."
  }

  @ViewBuilder private var controls: some View {
    if shot == nil {
      VStack(spacing: 14) {
        ZStack {
          Button { Task { await take() } } label: {
            Circle().fill(Palette.paper).padding(9)
              .overlay(Circle().strokeBorder(Palette.paper, lineWidth: 4))
              .frame(width: 78, height: 78)
          }
          .buttonStyle(ShrinkStyle()).accessibilityLabel("Çek").disabled(access != true || busy)
          if !useSample && access == true {
            HStack { Spacer(); RoundIconButton(systemName: "arrow.triangle.2.circlepath.camera", label: "Kamerayı çevir") { camera.flip() } }
          }
        }
        Text(note).font(Typo.body(13)).foregroundStyle(Palette.paper.opacity(0.9)).multilineTextAlignment(.center)
          .shadow(color: .black, radius: 6, y: 1)
      }
    } else {
      HStack(spacing: 10) {
        Button("Yeniden çek") { retake() }.buttonStyle(.pill(.ghost)).disabled(busy)
        Button { Task { await publish() } } label: {
          if busy { ProgressView().tint(Palette.accentInk) } else { Text(chatSend == nil ? "Paylaş" : "Gönder") }
        }
        .buttonStyle(.pill(.accent)).disabled(busy)
      }
    }
  }

  private func checkBanner(_ text: String, ok: Bool) -> some View {
    HStack(spacing: 8) {
      Image(systemName: ok ? "checkmark" : "exclamationmark.triangle").font(.system(size: 15, weight: .semibold))
        .foregroundStyle(ok ? Palette.ok : Palette.danger)
      Text(text).font(Typo.body(13))
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14).padding(.vertical, 10)
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .environment(\.colorScheme, .dark)
    .padding(.horizontal, 18).padding(.bottom, 14)
  }

  private func take() async {
    busy = true; defer { busy = false }
    withAnimation(.easeOut(duration: 0.05)) { flash = true }
    withAnimation(.easeOut(duration: 0.5).delay(0.05)) { flash = false }
    let image: UIImage
    do {
      #if targetEnvironment(simulator)
      if useSample { image = SimulatorSampleFrame.make(seed: sampleSeed) } else { image = try await camera.capture() }
      #else
      image = try await camera.capture()
      #endif
    } catch {
      rejection = "Kare çekilemedi. Yeniden dene."; return
    }
    do {
      shot = try FramePipeline.process(image)
      rejection = nil
    } catch {
      rejection = "Kare çok karanlık ya da boş. Yeniden çek."
      shot = nil
    }
  }

  private func retake() {
    shot = nil; rejection = nil; mood = nil; caption = ""; sampleSeed = Int.random(in: 0..<1000)
  }

  private func publish() async {
    guard let shot, let me = model.profile?.id else { return }
    if chatSend == nil, ContactFilter.containsContact(caption) {
      model.show(ContactFilter.message); return
    }
    busy = true; defer { busy = false }
    if let chatSend {
      do { try await chatSend(shot); dismiss() } catch {}
      return
    }
    let id = UUID()
    do {
      try await API.uploadPhoto(id: id, user: me, full: shot.full, thumb: shot.thumb)
      let before = model.state?.balance ?? 0
      var state = try await API.createPhoto(id: id, clientCheck: shot.check)
      Telemetry.photoPosted()
      AdMeasurement.shared.photoPosted()
      Task { await Push.shared.askIfNeeded() } // izin ilk kareden sonra sorulur (k18)
      let n = caption.trimmingCharacters(in: .whitespacesAndNewlines)
      if mood != nil || !n.isEmpty {
        // Not yazılamazsa kare yine yayında kalır; kullanıcı Profil'den ekleyebilir.
        if let s = try? await API.setCaption(mood: mood, note: n.isEmpty ? nil : n) { state = s }
      }
      if let p = state.activePhoto {
        MediaStore.shared.store(shot.preview, for: p.path)
        if let thumb = UIImage(data: shot.thumb) { MediaStore.shared.store(thumb, for: p.thumbPath) }
      }
      model.apply(state)
      dismiss()
      let reward = state.balance - before
      model.show(reward > 0 ? "Karen yayında. Davet ödülü: \(reward) kredi hesabında." : "Karen yayında. 24 saat boyunca akışta.")
    } catch {
      model.show(AppError.from(error).errorDescription)
    }
  }
}

private struct CameraPreview: UIViewRepresentable {
  let session: AVCaptureSession
  func makeUIView(context: Context) -> PreviewView {
    let v = PreviewView()
    v.previewLayer.session = session
    v.previewLayer.videoGravity = .resizeAspectFill
    return v
  }
  func updateUIView(_ uiView: PreviewView, context: Context) {}
  final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
  }
}
