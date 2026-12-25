#if DEBUG
import SwiftUI

// PROTOTYPE, throwaway.

enum MekhaPose: String, CaseIterable, Identifiable, Codable {
  case calm, heart, point, cheer, awe, sleep

  var id: Self { self }

  var body: String { "Mekha\(rawValue.capitalized)Body" }
  var sprout: String { "Mekha\(rawValue.capitalized)Sprout" }

  /// Where the sprout's stem meets the head, so it sways from its root.
  var stem: UnitPoint {
    switch self {
    case .calm: UnitPoint(x: 0.592, y: 0.238)
    case .heart: UnitPoint(x: 0.594, y: 0.233)
    case .point: UnitPoint(x: 0.604, y: 0.233)
    case .cheer: UnitPoint(x: 0.595, y: 0.237)
    case .awe: UnitPoint(x: 0.590, y: 0.233)
    case .sleep: UnitPoint(x: 0.522, y: 0.344)
    }
  }
}

/// Light behind Mekha that breathes on the same clock.
enum MekhaAura {
  case none, glow, rings
}

/// Mekha, breathing. Every pose shares one 800x840 canvas with the feet on the
/// same line, so poses swap without a jump.
struct MekhaFigure: View {
  let pose: MekhaPose
  var width: CGFloat = 120
  /// Faces Mekha the other way, so a pointing hand can point at the text.
  var mirrored = false
  var grounded = true
  var aura = MekhaAura.none
  var motion = MekhaMotion()

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var inhaled = false
  @State private var swayed = false

  private static let aspect: CGFloat = 800 / 840
  private var height: CGFloat { width / Self.aspect }
  private var isStill: Bool { reduceMotion || !motion.isOn }

  var body: some View {
    ZStack {
      auraLayer

      if grounded {
        Ellipse()
          .fill(Color.deepPlum.opacity(0.26))
          .frame(width: width * 0.66, height: width * 0.09)
          .blur(radius: width * 0.03)
          .offset(y: height * 0.485)
      }

      figure
        .id(pose)
        .transition(.opacity)
    }
    .frame(width: width, height: height)
    .animation(.exhale, value: pose)
    .accessibilityHidden(true)
    .task(id: isStill) { await breathe() }
    .task(id: isStill) { await sway() }
  }

  private var figure: some View {
    ZStack {
      Image(pose.sprout)
        .resizable()
        .rotationEffect(.degrees(swayed ? motion.sway : -motion.sway), anchor: pose.stem)
      Image(pose.body)
        .resizable()
      if pose == .cheer { stars }
    }
    .frame(width: width, height: height)
    .scaleEffect(
      x: inhaled ? 1 + motion.breath * 0.35 : 1,
      y: inhaled ? 1 + motion.breath : 1,
      anchor: .bottom
    )
    .scaleEffect(x: mirrored ? -1 : 1)
    .shadow(color: Color.deepPlum.opacity(0.16), radius: width * 0.05, y: width * 0.03)
  }

  @ViewBuilder
  private var auraLayer: some View {
    switch aura {
    case .none:
      EmptyView()
    case .glow:
      Circle()
        .fill(RadialGradient(
          colors: [Color.lavenderMist.opacity(0.75), Color.lavenderMist.opacity(0)],
          center: .center, startRadius: width * 0.3, endRadius: width * 0.72
        ))
        .frame(width: width * 1.44, height: width * 1.44)
        .scaleEffect(inhaled ? 1.05 : 0.97)
    case .rings:
      ForEach(0..<4) { ring in
        Circle()
          .fill(Color.moonCream.opacity(0.2 / Double(ring + 1)))
          .frame(width: width * (1.05 + 0.36 * CGFloat(ring)), height: width * (1.05 + 0.36 * CGFloat(ring)))
          .scaleEffect(inhaled ? 1.08 + 0.04 * CGFloat(ring) : 0.94)
      }
      .offset(y: height * 0.08)
    }
  }

  private var stars: some View {
    ZStack(alignment: .topLeading) {
      star("MekhaStar1", x: 156, y: 68, side: 124, drift: -14)
      star("MekhaStar2", x: 66, y: 198, side: 74, drift: 10)
      star("MekhaStar3", x: 628, y: 134, side: 100, drift: -18)
    }
    .frame(width: width, height: height, alignment: .topLeading)
  }

  private func star(_ name: String, x: CGFloat, y: CGFloat, side: CGFloat, drift: CGFloat) -> some View {
    let unit = width / 800
    return Image(name)
      .resizable()
      .scaledToFit()
      .frame(width: side * unit, height: side * unit)
      .rotationEffect(.degrees(swayed ? 7 : -5))
      .offset(x: x * unit, y: (y + (swayed ? drift : 0)) * unit)
  }

  private func breathe() async {
    guard !isStill else { inhaled = false; return }
    while !Task.isCancelled {
      withAnimation(.breath(over: 4)) { inhaled = true }
      try? await Task.sleep(for: .seconds(4))
      guard !Task.isCancelled else { return }
      withAnimation(.breath(over: 6)) { inhaled = false }
      try? await Task.sleep(for: .seconds(6))
    }
  }

  private func sway() async {
    guard !isStill else { swayed = false; return }
    while !Task.isCancelled {
      withAnimation(.breath(over: 3.4)) { swayed.toggle() }
      try? await Task.sleep(for: .seconds(3.4))
    }
  }
}

#Preview("Mekha poses") {
  LazyVGrid(columns: [GridItem(), GridItem(), GridItem()], spacing: 24) {
    ForEach(MekhaPose.allCases) { MekhaFigure(pose: $0, width: 108) }
  }
  .padding()
  .background(.softLilac)
}
#endif
