#if DEBUG
import SwiftUI

// PROTOTYPE, throwaway. Variant B on Home: any backdrop with any framing of Mekha.

struct MekhaHomeCard: View {
  let eyebrow: Text
  let title: Text
  let subtitle: Text
  var dials = MekhaPrototype.shared.dials

  private var wordsTrail: Bool { dials.position == .otherSide }
  private var wordsShare: CGFloat {
    switch dials.position {
    case .closeUp: 0.58
    case .leaning, .otherSide: 0.58
    default: 0.6
    }
  }

  var body: some View {
    let pale = dials.backdrop.isPale
    VStack(alignment: .leading, spacing: 5) {
      eyebrow
        .font(DeepType.micro)
        .tracking(.microTracking)
        .opacity(0.85)
      title
        .font(DeepType.displayTitle)
        .fixedSize(horizontal: false, vertical: true)
      subtitle
        .font(DeepType.caption)
        .opacity(0.9)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 12)
      play(pale: pale)
    }
    .foregroundStyle(pale ? Color.deepPlum : .white)
    .padding(20)
    .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
      (width - 40) * wordsShare
    }
    .frame(maxWidth: .infinity, minHeight: dials.cardHeight, alignment: wordsTrail ? .trailing : .leading)
    .background { MekhaHomeScene(dials: dials) }
    .clipShape(RoundedRectangle(cornerRadius: .card, style: .continuous))
    .shadow(color: Color.lavenderMist.opacity(0.28), radius: 22, x: 0, y: 12)
  }

  private func play(pale: Bool) -> some View {
    Image(systemName: "play.fill")
      .font(.system(size: 15, weight: .semibold))
      .foregroundStyle(pale ? Color.white : .deepPlum)
      .frame(width: 42, height: 42)
      .background {
        if pale {
          Circle().fill(LinearGradient(
            colors: [.irisDusk, .lavenderMist],
            startPoint: .topLeading, endPoint: .bottomTrailing
          ))
        } else {
          Circle().fill(.white.opacity(0.88))
        }
      }
  }
}

/// Back to front: sky, words' scrim, Mekha, then the cloud bank that can hide them.
struct MekhaHomeScene: View {
  let dials: MekhaDials

  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      let trails = dials.position == .otherSide
      let width = CGFloat(dials.framing.size)
      let height = width * 840 / 800
      let centre = CGPoint(
        x: trails ? dials.framing.inset : size.width - dials.framing.inset,
        y: size.height - dials.framing.lift - height / 2
      )
      ZStack {
        MekhaBackdropView(backdrop: dials.backdrop, clouds: dials.clouds, mekhaX: centre.x / max(1, size.width))
        scrim(from: trails ? .trailing : .leading)
        MekhaFigure(
          pose: dials.pose,
          width: width,
          mirrored: dials.mirrored,
          grounded: dials.framing.lift >= 0,
          aura: aura,
          motion: dials.motion
        )
        .rotationEffect(.degrees(dials.framing.tilt), anchor: .bottom)
        .position(centre)
        if dials.position == .clouds {
          MekhaCloudBank(tint: dials.backdrop == .night ? .softLilac : .moonCream)
            .frame(width: size.width * 0.86, height: size.height * 0.46)
            .position(x: size.width * 0.72, y: size.height * 0.96)
        }
      }
    }
    .accessibilityHidden(true)
  }

  private var aura: MekhaAura {
    switch dials.backdrop {
    case .rings: .rings
    case .painted, .morning: .glow
    case .dusk, .night: .none
    }
  }

  private func scrim(from edge: UnitPoint) -> some View {
    let ink = dials.backdrop.isPale ? Color.moonCream : .deepPlum
    return LinearGradient(
      colors: [ink.opacity(dials.scrim), ink.opacity(dials.scrim * 0.9), .clear],
      startPoint: edge,
      endPoint: UnitPoint(x: edge == .leading ? 0.8 : 0.2, y: 0.5)
    )
  }
}

private struct MekhaBackdropView: View {
  let backdrop: MekhaBackdrop
  let clouds: Double
  let mekhaX: CGFloat

  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      switch backdrop {
      case .dusk:
        ZStack {
          LinearGradient(
            colors: [.irisDusk, .lavenderMist, .peachCloud],
            startPoint: UnitPoint(x: 0.25, y: 0.1), endPoint: .bottomTrailing
          )
          MekhaHaze(width: size.width * 0.5, opacity: clouds * 0.5)
            .position(x: size.width * 0.96, y: size.height * 0.26)
          MekhaHaze(width: size.width * 0.8, opacity: clouds)
            .position(x: size.width * 0.84, y: size.height * 0.98)
        }
      case .painted:
        Image("MekhaPaintedSky")
          .resizable()
          .scaledToFill()
          .frame(width: size.width, height: size.height)
          .clipped()
      case .night:
        ZStack {
          LinearGradient(
            colors: [.deepPlum, .irisDusk],
            startPoint: .top, endPoint: UnitPoint(x: 0.6, y: 1.25)
          )
          MekhaNightSky()
          MekhaHaze(width: size.width * 0.7, opacity: clouds * 0.3)
            .position(x: size.width * 0.3, y: size.height * 1.02)
        }
      case .morning:
        ZStack {
          LinearGradient(
            colors: [.moonCream, .softLilac, .blushPowder],
            startPoint: .topLeading, endPoint: .bottomTrailing
          )
          MekhaHaze(width: size.width * 0.6, opacity: clouds)
            .position(x: size.width * 0.2, y: size.height * 1.0)
        }
      case .rings:
        RadialGradient(
          colors: [.lavenderMist, .irisDusk],
          center: UnitPoint(x: mekhaX, y: 0.55), startRadius: 0, endRadius: size.width * 0.75
        )
      }
    }
  }
}

private struct MekhaHaze: View {
  let width: CGFloat
  let opacity: Double

  var body: some View {
    ZStack {
      Ellipse().frame(width: width, height: width * 0.26)
      Circle().frame(width: width * 0.34).offset(x: -width * 0.14, y: -width * 0.09)
      Circle().frame(width: width * 0.26).offset(x: width * 0.15, y: -width * 0.06)
    }
    .foregroundStyle(Color.moonCream)
    .compositingGroup()
    .opacity(opacity)
    .blur(radius: width * 0.035)
  }
}

private struct MekhaNightSky: View {
  private let stars: [(x: CGFloat, y: CGFloat, side: CGFloat, opacity: Double)] = [
    (0.47, 0.12, 2.5, 0.8), (0.56, 0.34, 2, 0.5), (0.62, 0.1, 2, 0.6), (0.4, 0.52, 2, 0.4),
    (0.5, 0.72, 2.5, 0.5), (0.95, 0.46, 2.5, 0.7), (0.92, 0.66, 2, 0.4), (0.33, 0.8, 2, 0.35), (0.76, 0.06, 2, 0.5)
  ]

  var body: some View {
    GeometryReader { geo in
      ForEach(stars.indices, id: \.self) { index in
        let star = stars[index]
        Circle()
          .fill(Color.moonCream.opacity(star.opacity))
          .frame(width: star.side, height: star.side)
          .position(x: geo.size.width * star.x, y: geo.size.height * star.y)
      }
      MekhaCrescent()
        .fill(Color.moonCream, style: FillStyle(eoFill: false))
        .frame(width: 26, height: 26)
        .shadow(color: .moonCream.opacity(0.6), radius: 10)
        .position(x: geo.size.width * 0.92, y: geo.size.height * 0.2)
    }
  }
}

private struct MekhaCrescent: Shape {
  func path(in rect: CGRect) -> Path {
    Path(ellipseIn: rect)
      .subtracting(Path(ellipseIn: rect.offsetBy(dx: -rect.width * 0.32, dy: -rect.height * 0.16)))
  }
}

/// Soft enough to be weather, solid enough that Mekha is clearly behind it.
private struct MekhaCloudBank: View {
  let tint: Color

  var body: some View {
    MekhaCloudShape()
      .fill(LinearGradient(colors: [.moonCream, tint], startPoint: .top, endPoint: .bottom))
      .blur(radius: 2.5)
      .shadow(color: Color.deepPlum.opacity(0.22), radius: 10, y: -3)
  }
}

private struct MekhaCloudShape: Shape {
  func path(in rect: CGRect) -> Path {
    let puffs: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [
      (0.06, 0.78, 0.09), (0.2, 0.58, 0.13), (0.37, 0.5, 0.14), (0.55, 0.42, 0.16), (0.74, 0.5, 0.15), (0.92, 0.4, 0.15)
    ]
    var path = Path(CGRect(x: rect.minX, y: rect.minY + rect.height * 0.76, width: rect.width * 1.1, height: rect.height * 0.5))
    for puff in puffs {
      let radius = rect.width * puff.r
      path = path.union(Path(ellipseIn: CGRect(
        x: rect.minX + rect.width * puff.x - radius,
        y: rect.minY + rect.height * puff.y - radius * 0.7,
        width: radius * 2, height: radius * 2
      )))
    }
    return path
  }
}

#Preview("Home variants") {
  ScrollView {
    VStack(spacing: .rhythm) {
      ForEach([MekhaHomeVariant.b0, .b1, .b2, .b3, .b4, .b5], id: \.self) { variant in
        MekhaHomeCard(
          eyebrow: Text(verbatim: "DEEP SESSION"),
          title: Text(verbatim: "Balancing breath"),
          subtitle: Text(verbatim: "Slow breathing to settle back into now"),
          dials: .recipe(variant)
        )
      }
    }
    .padding(.edge)
  }
  .background { AtmosphereBackground() }
}
#endif
