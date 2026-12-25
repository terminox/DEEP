import SwiftUI
import UIKit

/// The invitation a member sends: art, one line, the DEEP mark. It says nothing
/// about the sender, their minutes or their counts.
///
/// A garden fills its card with the plant's scene, melting into the sky at the
/// foot as `StretchyHero` does at the top of Mind Garden. The others hold their
/// art in a halo.
///
/// It is drawn to be exported (`image(…)`), so it holds still, uses no
/// materials, which `ImageRenderer` can't draw, and takes its scene as an image
/// already loaded.
struct ShareCardView: View {
  private static let haloDiameter: CGFloat = 236
  private static let wordmarkHeight: CGFloat = 42
  /// Exports at 1080 pixels wide.
  private static let exportScale: CGFloat = 3

  let destination: InviteDestination
  /// The garden's plant in its 9:16 scene. Without one the garden breathes.
  var scene: UIImage? = nil

  private var size: CGSize { destination.cardSize }

  var body: some View {
    VStack(spacing: 0) {
      Spacer(minLength: 0)
      if scene == nil {
        halo
          .frame(width: Self.haloDiameter, height: Self.haloDiameter)
        Spacer(minLength: 0)
      }
      // The art does the inviting, so the line is quiet and the mark signs.
      Text(destination.invitation)
        .font(DeepType.invitation)
        .foregroundStyle(.deepPlum)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
        .lineLimit(2)
        .padding(.bottom, 14)
      lockup
    }
    .padding(.vertical, 28)
    .padding(.horizontal, .edge)
    .frame(width: size.width, height: size.height)
    .background {
      if let scene { landscape(scene) }
    }
    .background { sky }
    .environment(\.colorScheme, .light)
    // A sent card doesn't follow the sender's text size.
    .dynamicTypeSize(.large)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(destination.invitation))
  }

  private func landscape(_ scene: UIImage) -> some View {
    Image(uiImage: scene)
      .resizable()
      .scaledToFill()
      // Every scene seats its plant just below the middle, on open ground. Most
      // of the crop comes off the sky, which keeps the tallest crown whole and
      // the largest plant's feet above the words.
      .alignmentGuide(.top) { ($0.height - size.height) * 0.77 }
      .frame(width: size.width, height: size.height, alignment: .top)
      .clipped()
      .mask {
        LinearGradient(
          stops: [
            .init(color: .black, location: 0.68),
            .init(color: .black.opacity(0.5), location: 0.75),
            .init(color: .black.opacity(0.1), location: 0.8),
            .init(color: .clear, location: 0.86)
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      }
  }

  @ViewBuilder
  private var halo: some View {
    switch destination {
    case .session, .garden:
      BreathingOrb(swell: 0.72)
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
    HStack(spacing: 13) {
      DeepLogoMark(size: 38, tint: .irisDusk, isGlowing: false)
      PassportWordmark(height: Self.wordmarkHeight)
        .foregroundStyle(.irisDusk)
        // The artwork is padded at both sides, which would set the word adrift
        // from the mark and the pair off centre.
        .padding(.horizontal, -0.79 * Self.wordmarkHeight)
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
    scene: UIImage? = nil,
    locale: Locale
  ) -> UIImage? {
    let renderer = ImageRenderer(
      content: ShareCardView(destination: destination, scene: scene)
        .environment(\.locale, locale)
    )
    renderer.scale = exportScale
    renderer.isOpaque = true
    return renderer.uiImage
  }
}

extension InviteDestination {
  /// Chats show both shapes uncropped. The garden is taller, so a whole plant
  /// and its sky fit above the words.
  var cardSize: CGSize {
    switch self {
    case .session, .home: CGSize(width: 360, height: 450)
    case .garden: CGSize(width: 360, height: 540)
    }
  }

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
        ShareCardView(
          destination: destination,
          scene: destination == .garden ? UIImage(named: "DJFukuHero") : nil
        )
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
