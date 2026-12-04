#if EXPERIMENTS
import SwiftUI

// Watercolor's brush marks: Mindful Flower's growth (`FlowerGrowth`) re-drawn by a
// painter's hand. The sit still decides the rings, colours and timing; a seeded hand
// decides everything a ruler would not: where each mark lands, how wide and long it
// came out, how true the ring is. Marks are laid down in order as the petals they
// stand for settle, so the painting only ever knows the past.
// Origin: `PaintedFlowerModel` (wet-in-wet hand) in the EEG art prototype
// (`prototype/eeg-art`), there built from a whole recording at once.

/// One brush mark: a petal-shaped dab, in flower units (the flower's reach ≈ 1).
struct PaintStroke {
  let path: Path
  let hue: Double
  /// How much water is in the brush: 0 full strength … 1 barely tinted.
  let dilution: Double
  /// Where the brush landed (the tip) and where it lifted (the base).
  let tip: CGPoint
  let base: CGPoint
  /// Session seconds it starts to spread, and for how long.
  let appearsAt: Double
  let growFor: Double
}

/// A minute of the sit: one ring of marks painted with one brush.
struct PaintedRing {
  let index: Int
  /// Session seconds the ring's minute begins.
  let start: Double
  let centre: CGPoint
  let innerRadius: Double
  /// How many marks the ring will hold (some are left unpainted).
  let strokeCount: Int
  fileprivate(set) var outerRadius: Double = 0
  /// 0 restless … 1 calm, over the marks laid so far.
  fileprivate(set) var calm: Double = 0
  /// Marks laid so far, counting the ones left unpainted.
  fileprivate(set) var laid = 0
  /// Alternate marks, so neighbours in one layer never touch and each keeps its
  /// own edge. The third holds the last mark of an odd ring.
  fileprivate var alternating: [[PaintStroke]] = [[], [], []]

  var layers: [[PaintStroke]] { alternating.filter { !$0.isEmpty } }
  var isComplete: Bool { laid == strokeCount }
}

struct PaintDot {
  let point: CGPoint
  let radius: Double
  /// Session seconds it lands.
  let at: Double
}

/// One sit's painting, laid down as the sit happens. Not observed: the art advances
/// it from inside its TimelineView.
@MainActor
final class WatercolorModel {
  /// Wet-in-wet's hand.
  private enum Hand {
    /// Share of the flower's petals that get a mark: fewer, larger marks read as
    /// brushwork.
    static let strokeShare = 0.62
    /// How far a mark reaches back under the ring inside it, in ring bands.
    static let reach = 1.5
    /// Chance a mark is left unpainted, so the paper speaks there.
    static let restraint = 0.08
    /// Water in the brush for one mark.
    static func dilution(chance: Double) -> Double { 0.18 * chance }
    static let seed: UInt64 = 9_173
  }

  let flower: FlowerGrowth
  let stamens: [PaintDot]
  let heartRadius = FlowerGrowth.centreRadius
  private(set) var rings: [PaintedRing] = []
  /// Blinks, flicked off the brush.
  private(set) var splatter: [PaintDot] = []
  /// The furthest any mark reaches.
  private(set) var outer = 0.0

  private var hands: [SeededRandom] = []
  private var turns: [Double] = []
  private var splatterHand = SeededRandom(seed: Hand.seed &+ 77)
  private var grainsSplattered = 0

  init(length: Double) {
    flower = FlowerGrowth(length: length)
    var hand = SeededRandom(seed: Hand.seed &+ 3)
    let heart = FlowerGrowth.centreRadius
    stamens = flower.stamens.enumerated().compactMap { index, stamen in
      // A painter dots in a few dozen stamens, not a perfect phyllotaxis.
      guard index % 2 == 0 || hand.unit() < 0.3 else { return nil }
      return PaintDot(
        point: CGPoint(
          x: stamen.point.x * 0.95 + (hand.unit() - 0.5) * heart * 0.22,
          y: stamen.point.y * 0.95 + (hand.unit() - 0.5) * heart * 0.22
        ),
        radius: stamen.radius * (0.7 + 0.9 * hand.unit()),
        at: 0
      )
    }
  }

  var length: Double { flower.length }

  /// Lays every mark whose petal has settled since the last call.
  func catchUp(with sit: LiveSit) {
    flower.catchUp(with: sit)
    for (k, source) in flower.rings.enumerated() {
      if k == rings.count { open(source) }
      guard k < rings.count, !rings[k].isComplete else { continue }
      while !rings[k].isComplete {
        let petalIndex = min(rings[k].laid * source.count / rings[k].strokeCount, source.count - 1)
        guard petalIndex < source.petals.count else { break }
        lay(in: k, petal: source.petals[petalIndex])
      }
    }
    while grainsSplattered < flower.pollen.count {
      splatter(flower.pollen[grainsSplattered])
      grainsSplattered += 1
    }
  }

  // MARK: Painting

  private func open(_ source: FlowerRing) {
    var hand = SeededRandom(seed: Hand.seed &+ UInt64(source.index) &* 6_151)
    let count = max(4, Int((Double(source.count) * Hand.strokeShare).rounded()))
    let spacing = 2 * Double.pi / Double(count)
    turns.append(source.rotation + hand.unit() * spacing)
    // The hand drifts off true, and no ring is a perfect circle.
    let previous = rings.last?.centre ?? .zero
    let centre = CGPoint(
      x: previous.x + (hand.unit() - 0.5) * 0.016,
      y: previous.y + (hand.unit() - 0.5) * 0.016
    )
    // The band this ring's marks reach back across: the ring inside it, or a typical
    // first ring.
    let band = rings.isEmpty ? 0.068 : max(source.innerTip - (flower.rings[source.index - 1].innerTip), 0.03)
    rings.append(PaintedRing(
      index: source.index,
      start: source.start,
      centre: centre,
      innerRadius: max(source.innerTip - band * Hand.reach, 0.035),
      strokeCount: count
    ))
    hands.append(hand)
  }

  private func lay(in k: Int, petal: FlowerPetal) {
    var ring = rings[k]
    var hand = hands[k]
    let j = ring.laid
    ring.laid += 1
    defer {
      rings[k] = ring
      hands[k] = hand
    }
    // Some marks are simply never made.
    if hand.unit() < Hand.restraint { return }

    let spacing = 2 * Double.pi / Double(ring.strokeCount)
    let angle = turns[k] + Double(j) * spacing + (hand.unit() - 0.5) * 0.5 * spacing
    let wobble = Double(ring.index) * 1.7
    let roundness = 1 + 0.05 * sin(angle * 2 + wobble) + 0.035 * sin(angle * 3 + wobble * 2.3)
    let length = petal.tip * roundness * (0.92 + 0.2 * hand.unit())
    let halfWidth = spacing / 2 * (0.72 + 0.62 * hand.unit())
    let skew = (hand.unit() - 0.5) * 0.7
    let centre = ring.centre
    let inner = ring.innerRadius
    let path = Self.dab(
      centre: centre, angle: angle, inner: inner, length: length,
      halfWidth: halfWidth, skew: skew, hand: &hand
    )
    let stroke = PaintStroke(
      path: path,
      hue: petal.ink.hue,
      dilution: Hand.dilution(chance: hand.unit()),
      tip: CGPoint(x: centre.x + length * cos(angle), y: centre.y + length * sin(angle)),
      base: CGPoint(x: centre.x + inner * cos(angle), y: centre.y + inner * sin(angle)),
      appearsAt: petal.appearsAt,
      growFor: petal.growFor
    )
    // An odd count would put the first and last marks, neighbours, in one layer.
    let layer = ring.strokeCount % 2 == 1 && j == ring.strokeCount - 1 ? 2 : j % 2
    let painted = ring.alternating.reduce(0) { $0 + $1.count }
    ring.calm = (ring.calm * Double(painted) + petal.density) / Double(painted + 1)
    ring.alternating[layer].append(stroke)
    ring.outerRadius = max(ring.outerRadius, length)
    outer = max(outer, length)
  }

  private func splatter(_ grain: PollenGrain) {
    // Each blink flicks a small cluster off the brush, thrown outwards.
    let throwAngle = atan2(grain.point.y, grain.point.x) + (splatterHand.unit() - 0.5) * 0.9
    let distance = hypot(grain.point.x, grain.point.y) * (1.0 + 0.5 * splatterHand.unit())
    let landing = CGPoint(x: distance * cos(throwAngle), y: distance * sin(throwAngle))
    for _ in 0..<(1 + Int(splatterHand.unit() * 3)) {
      splatter.append(PaintDot(
        point: CGPoint(
          x: landing.x + (splatterHand.unit() - 0.5) * 0.09,
          y: landing.y + (splatterHand.unit() - 0.5) * 0.09
        ),
        radius: 0.003 + 0.011 * pow(splatterHand.unit(), 3),
        at: grain.at
      ))
    }
  }

  /// A petal-shaped dab: a rounded outer edge, tapering towards the centre, never
  /// quite symmetric.
  private static func dab(
    centre: CGPoint, angle: Double, inner: Double, length: Double,
    halfWidth: Double, skew: Double, hand: inout SeededRandom
  ) -> Path {
    let samples = 22
    var points: [CGPoint] = []
    let notch = hand.unit() < 0.22 ? 0.06 + 0.07 * hand.unit() : 0
    let bulge = 0.16 + 0.16 * hand.unit()
    let phase = hand.unit() * 6.28
    for index in 0...samples {
      let across = Double(index) / Double(samples) * 2 - 1
      let lean = across + skew * (1 - across * across) * 0.5
      var radius = length * (1 - bulge * pow(abs(across), 2.4))
      radius -= length * notch * exp(-pow((across - skew * 0.4) / 0.16, 2))
      radius += length * 0.014 * sin(across * 7 + phase)
      let theta = angle + halfWidth * lean
      points.append(CGPoint(x: centre.x + radius * cos(theta), y: centre.y + radius * sin(theta)))
    }
    for index in 0...6 {
      let across = 1 - Double(index) / 6 * 2
      let theta = angle + halfWidth * 0.34 * across
      points.append(CGPoint(x: centre.x + inner * cos(theta), y: centre.y + inner * sin(theta)))
    }
    var path = Path()
    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    let count = points.count
    path.move(to: mid(points[count - 1], points[0]))
    for index in 0..<count {
      path.addQuadCurve(to: mid(points[index], points[(index + 1) % count]), control: points[index])
    }
    path.closeSubpath()
    return path
  }
}
#endif
