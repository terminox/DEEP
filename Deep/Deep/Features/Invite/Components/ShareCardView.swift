import SwiftUI
import UIKit

/// The invitation a member sends: art in a halo, one line, the DEEP mark. It
/// says nothing about the sender, their minutes or their counts.
///
/// It is drawn to be exported (`image(…)`), so it holds still, uses no
/// materials, which `ImageRenderer` can't draw, and takes its plant as an image
/// already loaded.
struct ShareCardView: View {
  /// A portrait 4:5, which chats and feeds show uncropped.
  static let size = CGSize(width: 360, height: 450)
  private static let haloDiameter: CGFloat = 236
  /// Exports at 1080 pixels wide.
  private static let exportScale: CGFloat = 3

  let destination: InviteDestination
  var plant: UIImage? = nil

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      halo
        .frame(width: Self.haloDiameter, height: Self.haloDiameter)
      Spacer(minLength: 0)
      Text(destination.invitation)
        .font(DeepType.invitation)
        .foregroundStyle(.deepPlum)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
        .lineLimit(2)
      Spacer(minLength: 0)
      lockup
    }
    .padding(.vertical, 32)
    .padding(.horizontal, .edge)
    .frame(width: Self.size.width, height: Self.size.height)
    .background { sky }
    .environment(\.colorScheme, .light)
    // A sent card doesn't follow the sender's text size.
    .dynamicTypeSize(.large)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(destination.invitation))
  }

  @ViewBuilder
  private var halo: some View {
    switch destination {
    case .session:
      BreathingOrb(swell: 0.72)
    case .garden:
      if let plant {
        ring {
          Image(uiImage: plant)
            .resizable()
            .scaledToFit()
            // Plant art ships on opaque white. Multiplied, the white is gone.
            .blendMode(.multiply)
            .padding(34)
        }
      } else {
        BreathingOrb(swell: 0.72)
      }
    case .home:
      ring {
        Image("InviteSunrise")
          .resizable()
          .scaledToFill()
          .clipShape(Circle())
          .padding(16)
      }
    }
  }

  /// `BreathingOrb`'s halo and bead, around something other than its orb.
  private func ring(@ViewBuilder content: () -> some View) -> some View {
    ZStack {
      Circle()
        .fill(
          RadialGradient(
            colors: [.white.opacity(0.7), .white.opacity(0)],
            center: .center,
            startRadius: 0,
            endRadius: Self.haloDiameter / 2
          )
        )
      content()
      Circle()
        .strokeBorder(.white.opacity(0.9), lineWidth: 1.5)
        .overlay(alignment: .top) {
          Circle()
            .fill(.white)
            .frame(width: 10, height: 10)
            .offset(y: -4)
        }
    }
  }

  private var lockup: some View {
    HStack(spacing: 8) {
      DeepLogoMark(size: 24, tint: .irisDusk, isGlowing: false)
      PassportWordmark(height: 15)
        .foregroundStyle(.irisDusk)
    }
  }

  private var sky: some View {
    ZStack {
      Color.moonCream
      AtmosphereBackground.sky
      glow(.lavenderMist, at: UnitPoint(x: 0.12, y: 0.06), radius: 230)
      glow(.blushPowder, at: UnitPoint(x: 0.95, y: 0.2), radius: 220)
      glow(.skyWash, at: UnitPoint(x: 0.1, y: 0.98), radius: 210)
    }
  }

  private func glow(_ color: Color, at center: UnitPoint, radius: CGFloat) -> some View {
    RadialGradient(
      colors: [color.opacity(0.55), color.opacity(0)],
      center: center,
      startRadius: 0,
      endRadius: radius
    )
  }

  /// The card as a picture to send. The locale is passed in because a renderer
  /// has no environment of its own.
  @MainActor
  static func image(
    for destination: InviteDestination,
    plant: UIImage? = nil,
    locale: Locale
  ) -> UIImage? {
    let renderer = ImageRenderer(
      content: ShareCardView(destination: destination, plant: plant)
        .environment(\.locale, locale)
    )
    renderer.scale = exportScale
    renderer.isOpaque = true
    return renderer.uiImage
  }
}

extension InviteDestination {
  /// The card's one line, which the web page repeats when the link is opened.
  var invitation: LocalizedStringKey {
    switch self {
    case .session: "Breathe with me"
    case .garden: "Come grow with me"
    case .home: "Come rest with me"
    }
  }

  /// The same line where a plain string is needed, like the share sheet's title.
  var title: String {
    switch self {
    case .session: String(localized: "Breathe with me", bundle: .app, locale: .app)
    case .garden: String(localized: "Come grow with me", bundle: .app, locale: .app)
    case .home: String(localized: "Come rest with me", bundle: .app, locale: .app)
    }
  }
}

#Preview("Invite cards") {
  ScrollView {
    VStack(spacing: .rhythm) {
      ForEach(InviteDestination.allCases) { destination in
        ShareCardView(destination: destination, plant: UIImage(named: "DJFukuHero"))
          .clipShape(RoundedRectangle(cornerRadius: .card, style: .continuous))
      }
    }
    .padding(.edge)
    .frame(maxWidth: .infinity)
  }
  .background { AtmosphereBackground() }
}

#Preview("Invite card — Thai") {
  ShareCardView(destination: .session)
    .environment(\.locale, Locale(identifier: "th"))
}
