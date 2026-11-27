// Tohum kareleri üretir: gerçek fotoğraf değil, açıkça "ÖRNEK KARE" yazan soyut görseller.
// Kullanım: swift make-seed-images.swift <çıktı klasörü>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "seed-media")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let names = ["Zeynep","Mert","Elif Naz","Abdurrahman Gazi Yıldırımoğlu","Deniz","Can","Selin","Baran","İpek","Onur","Ada","Kerem","Nehir"]

func render(_ i: Int, _ w: Int, _ h: Int) -> Data {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                             hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  let s = CGFloat(w) / 1080
  let hue = CGFloat((i * 37) % 360) / 360
  let c1 = NSColor(hue: hue, saturation: 0.55, brightness: 0.55, alpha: 1)
  let c2 = NSColor(hue: fmod(hue + 0.08, 1), saturation: 0.7, brightness: 0.18, alpha: 1)
  let grad = NSGradient(starting: c1, ending: c2)!
  grad.draw(in: NSRect(x: 0, y: 0, width: w, height: h), angle: -70)
  // Soyut şekiller (deterministik)
  for k in 0..<5 {
    let r = CGFloat(180 + ((i * 53 + k * 97) % 260)) * s
    let x = CGFloat((i * 131 + k * 211) % 1080) * s
    let y = CGFloat((i * 71 + k * 173) % 1440) * s
    NSColor(hue: fmod(hue + CGFloat(k) * 0.05, 1), saturation: 0.5, brightness: 0.9, alpha: 0.16).setFill()
    NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: r * 2, height: r * 2)).fill()
  }
  let label = "ÖRNEK KARE" as NSString
  let font = NSFont.systemFont(ofSize: 64 * s, weight: .heavy)
  let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white.withAlphaComponent(0.85)]
  let size = label.size(withAttributes: attrs)
  label.draw(at: NSPoint(x: (CGFloat(w) - size.width) / 2, y: CGFloat(h) * 0.55), withAttributes: attrs)
  let sub = "tohum verisi · \(names[i - 1])" as NSString
  let attrs2: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 34 * s, weight: .medium),
                                               .foregroundColor: NSColor.white.withAlphaComponent(0.7)]
  let size2 = sub.size(withAttributes: attrs2)
  sub.draw(at: NSPoint(x: (CGFloat(w) - size2.width) / 2, y: CGFloat(h) * 0.55 - 56 * s), withAttributes: attrs2)
  NSGraphicsContext.restoreGraphicsState()
  return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.7])!
}

for i in 1...names.count {
  let base = String(format: "%02d", i)
  try! render(i, 1080, 1440).write(to: out.appendingPathComponent("\(base).jpg"))
  try! render(i, 360, 480).write(to: out.appendingPathComponent("\(base)_t.jpg"))
}
print("\(names.count * 2) görsel → \(out.path)")
