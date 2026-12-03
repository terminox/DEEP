import SwiftUI
import UIKit

enum PassportShape {
  static let page = UnevenRoundedRectangle(
    cornerRadii: RectangleCornerRadii(
      topLeading: .passportPageSpine,
      bottomLeading: .passportPageSpine,
      bottomTrailing: .passportPageEdge,
      topTrailing: .passportPageEdge
    ),
    style: .continuous
  )

  /// A left-hand page: the spine is on its trailing edge.
  static let leftPage = UnevenRoundedRectangle(
    cornerRadii: RectangleCornerRadii(
      topLeading: .passportPageEdge,
      bottomLeading: .passportPageEdge,
      bottomTrailing: .passportPageSpine,
      topTrailing: .passportPageSpine
    ),
    style: .continuous
  )

  static func pageShape(_ side: PassportPageSide) -> UnevenRoundedRectangle {
    side == .left ? leftPage : page
  }

  static let cover = UnevenRoundedRectangle(
    cornerRadii: RectangleCornerRadii(
      topLeading: .passportCoverSpine,
      bottomLeading: .passportCoverSpine,
      bottomTrailing: .passportCoverEdge,
      topTrailing: .passportCoverEdge
    ),
    style: .continuous
  )
}

/// Decoration only, so it is hidden from VoiceOver.
struct PassportPaper: View {
  /// The spine shade sits on the spine edge of whichever side the page lies on.
  var side: PassportPageSide = .right

  var body: some View {
    ZStack {
      Color.passportPaper
      LinearGradient(
        colors: [Color.peachCloud.opacity(0.22), Color.passportPaper.opacity(0), Color.blushPowder.opacity(0.12)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
      PassportGuilloche()
        .stroke(Color.lavenderMist.opacity(0.14), lineWidth: 0.6)
        .frame(width: 260, height: 260)
        .offset(x: side == .right ? 50 : -50, y: 110)
      Image(uiImage: PassportTexture.paper)
        .resizable(resizingMode: .tile)
      LinearGradient(
        colors: [Color.deepPlum.opacity(0.09), Color.deepPlum.opacity(0)],
        startPoint: side == .right ? .leading : .trailing,
        endPoint: side == .right ? .trailing : .leading
      )
      .frame(width: 30)
      .frame(maxWidth: .infinity, alignment: side == .right ? .leading : .trailing)
    }
    .accessibilityHidden(true)
  }
}

struct PassportGuilloche: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    let centre = CGPoint(x: rect.midX, y: rect.midY)
    let radius = min(rect.width, rect.height) / 2
    let steps = 480
    for strand in 0..<5 {
      let phase = Double(strand) * .pi / 30
      for step in 0...steps {
        let t = Double(step) / Double(steps) * 2 * .pi
        let r = radius * (0.62 + 0.3 * cos(12 * t + phase) * (0.8 + 0.2 * cos(3 * t)))
        let point = CGPoint(x: centre.x + r * cos(t), y: centre.y + r * sin(t))
        if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
      }
      path.closeSubpath()
    }
    return path
  }
}

/// Small fixed irregularities, so stamps look hand-pressed but land the same
/// way every time.
enum PassportJitter {
  static func angle(_ index: Int) -> Double {
    [-7, 5, -3, 8, -5, 3, -8, 4][abs(index) % 8]
  }

  static func nudge(_ index: Int) -> CGFloat {
    [-3, 4, 2, -4, 3, -2][abs(index) % 6]
  }
}

enum PassportTexture {
  static let paper = grain(
    seed: 7,
    count: 900,
    inks: [UIColor.passportGrainWarm.withAlphaComponent(0.55), UIColor.passportGrainCool.withAlphaComponent(0.08)]
  )

  static let leather = grain(
    seed: 11,
    count: 1600,
    inks: [UIColor.passportGrainLight.withAlphaComponent(0.1), UIColor.passportGrainDark.withAlphaComponent(0.09)]
  )

  private static let wear: [UIImage] = (0..<4).map { wearMask(seed: UInt64(41 + $0 * 17)) }

  static func wearImage(_ index: Int) -> Image {
    Image(uiImage: wear[abs(index) % wear.count])
  }

  private static let tile: CGFloat = 160

  private static func grain(seed: UInt64, count: Int, inks: [UIColor]) -> UIImage {
    var random = PassportRandom(seed: seed)
    let format = UIGraphicsImageRendererFormat.default()
    format.opaque = false
    return UIGraphicsImageRenderer(size: CGSize(width: tile, height: tile), format: format).image { context in
      for dot in 0..<count {
        let radius = CGFloat.random(in: 0.25...0.75, using: &random)
        let x = CGFloat.random(in: 0...tile, using: &random)
        let y = CGFloat.random(in: 0...tile, using: &random)
        inks[dot % inks.count].setFill()
        context.cgContext.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
      }
    }
  }

  private static func wearMask(seed: UInt64) -> UIImage {
    var random = PassportRandom(seed: seed)
    let side: CGFloat = 220
    let format = UIGraphicsImageRendererFormat.default()
    format.opaque = false
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
      let cg = context.cgContext
      UIColor.black.setFill()
      cg.fill(CGRect(x: 0, y: 0, width: side, height: side))

      cg.setBlendMode(.clear)
      for _ in 0..<520 {
        let radius = CGFloat.random(in: 0.35...1.4, using: &random)
        let x = CGFloat.random(in: 0...side, using: &random)
        let y = CGFloat.random(in: 0...side, using: &random)
        cg.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
      }

      cg.setBlendMode(.destinationOut)
      let thin = [UIColor.black.withAlphaComponent(0.42).cgColor, UIColor.black.withAlphaComponent(0).cgColor] as CFArray
      guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: thin, locations: [0, 1]) else { return }
      for _ in 0..<8 {
        let radius = CGFloat.random(in: 12...34, using: &random)
        let centre = CGPoint(
          x: CGFloat.random(in: 0...side, using: &random),
          y: CGFloat.random(in: 0...side, using: &random)
        )
        cg.drawRadialGradient(gradient, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: radius, options: [])
      }
    }
  }
}

/// SplitMix64: a tiny seeded generator, so textures come out identical on
/// every launch.
private struct PassportRandom: RandomNumberGenerator {
  private var state: UInt64

  init(seed: UInt64) { state = seed }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }
}

#Preview("Paper") {
  PassportPaper()
    .clipShape(PassportShape.page)
    .frame(width: 358, height: 508)
    .padding()
    .background(.moonCream)
}
