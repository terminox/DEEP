#if DEBUG
import SwiftUI

// PROTOTYPE, throwaway. Variant C: the cards stay as they are and one Mekha lives
// on the screen, sitting on whichever card is being read. On Home
// the dials choose how: peeking over the card, or sitting on its play button.

struct MekhaPerchSpot: Equatable {
  let id: String
  let pose: MekhaPose
  let mirrored: Bool
  let bounds: Anchor<CGRect>
}

private struct MekhaPerchKey: PreferenceKey {
  static let defaultValue: [MekhaPerchSpot] = []
  static func reduce(value: inout [MekhaPerchSpot], nextValue: () -> [MekhaPerchSpot]) {
    value += nextValue()
  }
}

private struct MekhaPerchModifier: ViewModifier {
  let id: String
  let pose: MekhaPose
  var mirrored: Bool
  /// Clear air above the card, so Mekha never covers the card before it.
  var air: CGFloat

  func body(content: Content) -> some View {
    let isLive = MekhaPrototype.shared.variant == .perch
    content
      .anchorPreference(key: MekhaPerchKey.self, value: .bounds) { bounds in
        isLive ? [MekhaPerchSpot(id: id, pose: pose, mirrored: mirrored, bounds: bounds)] : []
      }
      .padding(.top, isLive ? air : 0)
  }
}

/// The one Mekha. Chooses the card nearest the reading line and drifts there.
private struct MekhaPerchLayer: View {
  let spots: [MekhaPerchSpot]

  private let width: CGFloat = 92
  /// How far the feet rest past the card's edge.
  private let settle: CGFloat = 9

  @State private var greeting = false
  @State private var greetings = 0

  var body: some View {
    GeometryReader { geo in
      let readingLine = readingLine(in: geo)
      if let spot = spots.min(by: { distance($0, geo, readingLine) < distance($1, geo, readingLine) }) {
        let card = geo[spot.bounds]
        switch MekhaPrototype.shared.dials.variant {
        case .c1 where spot.id == Self.home: peeking(spot, over: card)
        case .c2 where spot.id == Self.home: onPlayButton(spot, in: card)
        default:
          mekha(spot, width: width)
            .position(x: card.maxX - 78, y: card.minY + settle - width * 1.05 / 2)
            .animation(.ripple, value: spot.id)
        }
      }
    }
  }

  static let home = "session"

  /// Behind the card: whatever falls below its top edge is cut away.
  private func peeking(_ spot: MekhaPerchSpot, over card: CGRect) -> some View {
    let dials = MekhaPrototype.shared.dials
    let width = CGFloat(dials.perchSize), height = width * 1.05
    let shown = height * dials.perchPeek
    return mekha(spot, width: width)
      .frame(width: width, height: shown, alignment: .top)
      .clipped()
      .contentShape(.rect)
      .position(x: card.maxX - dials.perchInset, y: card.minY - shown / 2)
  }

  private func onPlayButton(_ spot: MekhaPerchSpot, in card: CGRect) -> some View {
    let dials = MekhaPrototype.shared.dials
    let width = CGFloat(dials.perchSize)
    let discTop = card.midY - 27
    return mekha(spot, width: width)
      .position(x: card.maxX - dials.perchInset, y: discTop + 5 - width * 1.05 / 2)
  }

  /// Where the eye is, in content coordinates. It travels down the screen as the
  /// page is read, or the last card of a short page could never be reached.
  private func readingLine(in geo: GeometryProxy) -> CGFloat {
    let viewport = geo.bounds(of: .scrollView)?.height ?? 800
    let scrolled = -geo.frame(in: .scrollView).minY
    let progress = min(1, max(0, scrolled / max(1, geo.size.height - viewport)))
    return scrolled + viewport * (0.36 + 0.5 * progress)
  }

  private func distance(_ spot: MekhaPerchSpot, _ geo: GeometryProxy, _ line: CGFloat) -> CGFloat {
    abs(geo[spot.bounds].minY - line)
  }

  private func mekha(_ spot: MekhaPerchSpot, width: CGFloat) -> some View {
    let dials = MekhaPrototype.shared.dials
    let isHome = spot.id == Self.home
    return Button {
      greetings += 1
    } label: {
      MekhaFigure(
        pose: greeting ? .cheer : (isHome ? dials.pose : spot.pose),
        width: width,
        mirrored: isHome ? dials.mirrored : spot.mirrored,
        motion: dials.motion
      )
        .contentShape(.rect)
    }
    .buttonStyle(.softPress)
    .accessibilityHidden(true)
    .sensoryFeedback(.impact(weight: .light), trigger: greetings)
    .task(id: greetings) {
      guard greetings > 0 else { return }
      greeting = true
      try? await Task.sleep(for: .seconds(2.4))
      guard !Task.isCancelled else { return }
      greeting = false
    }
  }
}

struct MekhaThanksPerch<Motif: View>: View {
  @ViewBuilder let motif: Motif

  var body: some View {
    motif
      .overlay(alignment: .top) {
        MekhaFigure(pose: .cheer, width: 136)
          .alignmentGuide(.top) { $0[.bottom] - 12 }
      }
      .padding(.top, 132)
  }
}

extension View {
  /// Marks a card as somewhere Mekha can sit in variant C.
  func mekhaPerch(_ id: String, pose: MekhaPose, mirrored: Bool = false, air: CGFloat = 62) -> some View {
    modifier(MekhaPerchModifier(id: id, pose: pose, mirrored: mirrored, air: air))
  }

  /// Hosts variant C's one Mekha over a screen's scrolling content.
  func mekhaPerchHost() -> some View {
    overlayPreferenceValue(MekhaPerchKey.self) { MekhaPerchLayer(spots: $0) }
  }
}

#Preview("One Mekha") {
  ScrollView {
    VStack(spacing: .rhythm) {
      DeepSessionEntryCard(session: DeepSessionLibrary.balancingBreath)
        .mekhaPerch("session", pose: .calm)
      GrowthPassportCard()
        .mekhaPerch("passport", pose: .point, mirrored: true)
    }
    .padding(.edge)
    .mekhaPerchHost()
  }
  .background { AtmosphereBackground() }
}
#endif
