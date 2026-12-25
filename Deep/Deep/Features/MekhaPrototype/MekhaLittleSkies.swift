#if DEBUG
import SwiftUI

// PROTOTYPE, throwaway. Variant B: the card is a small sky Mekha is sitting in,
// told the way the DJ Fuku card is.

enum MekhaSkyMood {
  case dawn, dusk, night

  var colors: [Color] {
    switch self {
    case .dawn: [.irisDusk, .lavenderMist, .blushPowder]
    case .dusk: [.irisDusk, .lavenderMist, .peachCloud]
    case .night: [.deepPlum, .irisDusk, .lavenderMist]
    }
  }
}

struct MekhaSky: View {
  var mood: MekhaSkyMood = .dusk
  /// Deepens the leading side, where the words sit.
  var scrimmed = true

  var body: some View {
    GeometryReader { geo in
      let size = geo.size
      ZStack {
        // Diagonal when words sit on it: the warm end stays under Mekha, because
        // plum laid over blush or peach turns brown.
        LinearGradient(
          colors: mood.colors,
          startPoint: scrimmed ? UnitPoint(x: 0.25, y: 0.1) : .top,
          endPoint: scrimmed ? .bottomTrailing : .bottom
        )

        cloud(width: size.width * 0.5, opacity: 0.35)
          .position(x: size.width * 0.96, y: size.height * 0.26)
        cloud(width: size.width * 0.8, opacity: mood == .night ? 0.4 : 0.7)
          .position(x: size.width * 0.84, y: size.height * 0.98)
        if scrimmed {
          LinearGradient(
            colors: [Color.deepPlum.opacity(0.46), Color.deepPlum.opacity(0.32), .clear],
            startPoint: .leading,
            endPoint: UnitPoint(x: 0.8, y: 0.5)
          )
        }
      }
    }
    .accessibilityHidden(true)
  }

  private func cloud(width: CGFloat, opacity: Double) -> some View {
    ZStack {
      Ellipse().frame(width: width, height: width * 0.26)
      Circle().frame(width: width * 0.34).offset(x: -width * 0.14, y: -width * 0.09)
      Circle().frame(width: width * 0.26).offset(x: width * 0.15, y: -width * 0.06)
    }
    .foregroundStyle(Color.moonCream.opacity(opacity))
    .compositingGroup()
    .blur(radius: width * 0.035)
  }
}

/// The card: words and action down the leading side, Mekha large on the trailing.
struct MekhaSkyCard<Action: View>: View {
  let eyebrow: Text
  let title: Text
  let subtitle: Text
  let pose: MekhaPose
  var mood: MekhaSkyMood = .dusk
  var mirrored = false
  @ViewBuilder let action: Action

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: .card, style: .continuous)
    VStack(alignment: .leading, spacing: 5) {
      eyebrow
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.white.opacity(0.85))
      title
        .font(DeepType.displayTitle)
        .foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
      subtitle
        .font(DeepType.caption)
        .foregroundStyle(.white.opacity(0.9))
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 12)
      action
    }
    .padding(20)
    .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in (width - 40) * 0.6 }
    .frame(maxWidth: .infinity, minHeight: 184, alignment: .leading)
    .background(alignment: .bottomTrailing) {
      MekhaSky(mood: mood)
        .overlay(alignment: .bottomTrailing) {
          MekhaFigure(pose: pose, width: 154, mirrored: mirrored)
            .padding(.trailing, 6)
            .padding(.bottom, 12)
        }
    }
    .clipShape(shape)
    .shadow(color: Color.lavenderMist.opacity(0.28), radius: 22, x: 0, y: 12)
  }
}

/// The DJ Fuku card's white disc, wearing today's ring when there is one.
struct MekhaSkyAction: View {
  let symbol: String
  var progress: Double?
  var caption: Text?

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: symbol)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.deepPlum)
        .frame(width: 42, height: 42)
        .background(Circle().fill(.white.opacity(0.88)))
        .padding(progress == nil ? 0 : 5)
        .overlay {
          if let progress {
            Circle().stroke(.white.opacity(0.3), lineWidth: 3)
            Circle()
              .trim(from: 0, to: progress)
              .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
              .rotationEffect(.degrees(-90))
          }
        }
      if let caption {
        caption
          .font(DeepType.caption.weight(.medium))
          .foregroundStyle(.white)
          .monospacedDigit()
      }
    }
  }
}

/// The community ring in its own sky, with Mekha glad beside it.
struct MekhaPoolSky<Ring: View>: View {
  @ViewBuilder let ring: Ring

  var body: some View {
    HStack(spacing: 8) {
      ring
        .padding(10)
        .background(Circle().fill(.white.opacity(0.82)))
      MekhaFigure(pose: .cheer, width: 128)
        .padding(.top, 24)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 16)
    .background { MekhaSky(mood: .dawn, scrimmed: false) }
    .clipShape(RoundedRectangle(cornerRadius: .tile, style: .continuous))
  }
}

/// A cause's banner: its own colours and glyph, with Mekha acting it out.
struct MekhaCauseBanner: View {
  let category: CompassionCategory

  private var pose: MekhaPose {
    switch category.id {
    case "peace": .calm
    case "healthcare": .heart
    case "education": .point
    case "nature": .awe
    default: .cheer
    }
  }

  var body: some View {
    LinearGradient(colors: category.palette.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
      .overlay {
        LinearGradient(colors: [Color.irisDusk.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
      }
      .overlay(alignment: .bottomTrailing) {
        MekhaFigure(pose: pose, width: 112)
          .padding(.trailing, 14)
          .padding(.bottom, 6)
      }
      .overlay(alignment: .topLeading) {
        Image(systemName: category.symbol)
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(.deepPlum)
          .frame(width: 38, height: 38)
          .background(Circle().fill(.white.opacity(0.85)))
          .padding(14)
      }
      .accessibilityHidden(true)
  }
}

struct MekhaThanksSky: View {
  var body: some View {
    MekhaSky(mood: .dawn, scrimmed: false)
      .overlay(alignment: .bottom) {
        MekhaFigure(pose: .cheer, width: 184).padding(.bottom, 14)
      }
      .frame(height: 232)
      .clipShape(RoundedRectangle(cornerRadius: .card, style: .continuous))
      .shadow(color: Color.lavenderMist.opacity(0.28), radius: 22, x: 0, y: 12)
  }
}

#Preview("Little skies") {
  ScrollView {
    VStack(spacing: 24) {
      MekhaSkyCard(
        eyebrow: Text(verbatim: "DEEP SESSION"), title: Text(verbatim: "Balancing breath"),
        subtitle: Text(verbatim: "Slow breathing to settle back into now"), pose: .calm
      ) { MekhaSkyAction(symbol: "play.fill") }
      MekhaCauseBanner(category: CompassionLibrary.nature).frame(width: 224, height: 132)
      MekhaThanksSky()
    }
    .padding(.edge)
  }
  .background { AtmosphereBackground() }
}
#endif
