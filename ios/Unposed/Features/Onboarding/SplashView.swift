import SwiftUI

/// Üç sayfalı splash: polaroid kolajı (INT-20261126-10 iskeleti). Metinler prototipten.
struct SplashView: View {
  @Environment(AppModel.self) private var model
  @State private var page = 0

  private let pages: [(title: String, body: String, cta: String)] = [
    ("Poz yok.\nŞimdi var.", "Galeri kapalı, filtre yok. Yalnızca şu an çektiğin kare paylaşılır.", "Devam"),
    ("Tek kare,\n24 saat.", "Karen bir gün yayında kalır, sonra kaybolur. Yarın yeni bir an.", "Devam"),
    ("Beğen, eşleş,\nkonuş.", "Karşılıklı beğeni sohbeti açar. Yazıştıkça sohbet açık kalır.", "Başla"),
  ]

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack { Spacer(); Button("Geç") { Telemetry.step(.intro); model.phase = .signIn }.font(Typo.body(15, weight: .medium)).foregroundStyle(Palette.muted).padding(12) }
      Collage(page: page).frame(maxHeight: .infinity)
      VStack(alignment: .leading, spacing: 0) {
        Text(pages[page].title).font(Typo.display(44)).displayTracking(44).lineSpacing(-4)
          .foregroundStyle(Palette.paper).contentTransition(.opacity)
        Text(pages[page].body).font(Typo.body(15)).foregroundStyle(Palette.muted)
          .frame(minHeight: 44, alignment: .topLeading).padding(.top, 12).padding(.bottom, 22)
        HStack(spacing: 6) {
          ForEach(0..<3) { i in
            Capsule().fill(i == page ? Palette.paper : Palette.line).frame(width: i == page ? 32 : 16, height: 4)
          }
        }
        .padding(.bottom, 18)
        Button(pages[page].cta) {
          if page < 2 { withAnimation(Motion.ease) { page += 1 } } else { Telemetry.step(.intro); model.phase = .signIn }
        }
        .buttonStyle(.pill(.accent))
      }
    }
    .padding(.horizontal, 24).padding(.bottom, 16)
    .gesture(DragGesture(minimumDistance: 30).onEnded { v in
      withAnimation(Motion.ease) {
        if v.translation.width < 0, page < 2 { page += 1 } else if v.translation.width > 0, page > 0 { page -= 1 }
      }
    })
  }
}

private struct Collage: View {
  let page: Int
  var body: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height
      ZStack(alignment: .topLeading) {
        Polaroid(caption: "3 dk önce", hue: 0.03, image: "SplashSea")
          .frame(width: w * 0.48)
          .modifier(Place(x: w * 0.50, y: h * 0.20, rot: 6, state: pageB))
        Polaroid(caption: "az önce", hue: 0.58, image: "SplashBoat")
          .frame(width: w * 0.44)
          .modifier(Place(x: w * 0.22, y: h * 0.46, rot: -2, state: pageC))
        Polaroid(caption: "şimdi · Kadıköy", hue: 0.09, image: "SplashNow")
          .frame(width: w * 0.54)
          .modifier(Place(x: w * 0.04, y: h * 0.08, rot: -7, state: pageA))
          .zIndex(page == 1 ? 2 : 0)
        Image(systemName: "heart.fill").font(.system(size: 26)).foregroundStyle(Palette.accentInk)
          .frame(width: 64, height: 64).background(Palette.accent, in: Circle())
          .position(x: w / 2, y: h * 0.38 + 32)
          .scaleEffect(page == 2 ? 1 : 0.001)
          .animation(Motion.ease.delay(0.2), value: page)
          .zIndex(3)
      }
      .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.9), value: page)
    }
    .accessibilityHidden(true)
  }

  // CSS'teki sayfa dönüşümleri: (dx oranı, dy oranı, ek dönüş, ölçek, opaklık)
  private var pageA: Place.State {
    switch page { case 1: .init(dx: 0.18, dy: 0.16, rot: 10, scale: 1.12); case 2: .init(dx: -0.04, dy: 0.10, rot: -3); default: .init() }
  }
  private var pageB: Place.State {
    switch page { case 1: .init(dx: 0.30, dy: -0.10, rot: 8, opacity: 0.35); case 2: .init(dx: -0.08, dy: 0.04, rot: 3); default: .init() }
  }
  private var pageC: Place.State {
    switch page { case 1: .init(dx: -0.40, dy: 0.30, rot: -12, opacity: 0.35); case 2: .init(dy: 0.30, opacity: 0); default: .init() }
  }
}

private struct Place: ViewModifier {
  struct State { var dx = 0.0, dy = 0.0, rot = 0.0, scale = 1.0, opacity = 1.0 }
  let x: CGFloat, y: CGFloat, rot: Double
  let state: State
  func body(content: Content) -> some View {
    content
      .scaleEffect(state.scale)
      .rotationEffect(.degrees(rot + state.rot))
      .offset(x: x, y: y)
      .modifier(RelativeOffset(dx: state.dx, dy: state.dy))
      .opacity(state.opacity)
  }
}

private struct RelativeOffset: ViewModifier {
  let dx: Double, dy: Double
  func body(content: Content) -> some View {
    content.visualEffect { c, proxy in c.offset(x: proxy.size.width * dx, y: proxy.size.height * dy) }
  }
}

/// Polaroid çerçevesi. Görseller Unsplash lisanslı örnek fotoğraflar (Resources/IMAGE_CREDITS.md); kullanıcı fotoğrafı değil.
struct Polaroid: View {
  let caption: String
  let hue: Double
  var image: String? = nil
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.62), Color(hue: hue + 0.05, saturation: 0.7, brightness: 0.2)],
                     startPoint: .topLeading, endPoint: .bottomTrailing)
        .aspectRatio(4 / 5, contentMode: .fit)
        .overlay { if let image { Image(image).resizable().scaledToFill() } }
        .clipShape(RoundedRectangle(cornerRadius: 2))
      Text(caption).font(Typo.body(11, weight: .medium)).foregroundStyle(Color(hex: 0x5C5248))
        .padding(.top, 6).padding(.bottom, 8).padding(.leading, 2)
    }
    .padding([.horizontal, .top], 8)
    .background(Palette.paper, in: RoundedRectangle(cornerRadius: 4))
    .shadow(color: .black.opacity(0.7), radius: 15, y: 18)
  }
}
