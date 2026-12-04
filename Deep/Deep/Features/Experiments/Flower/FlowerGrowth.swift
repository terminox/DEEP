#if EXPERIMENTS
import SwiftUI

// Mindful Flower's growth: each minute of the sit opens one ring of petals, centre
// outwards, like tree rings, so the finished flower is a record of the sit. A 3-minute
// sit grows three rings, a 10-minute sit ten.
// - Petal count per ring: the rhythm the minute opened in (its first 8 s), more and
//   narrower petals when beta leads, fewer and broader when theta does.
// - Each petal is one few-second slice of the rest of the minute, so a ring sweeps
//   open like a clock hand.
// - Petal colour: the slice's band mix (`PetalInk`). Length and fullness: relative
//   alpha. Edges: calm makes them smooth and full, low calm ruffles them.
// - Blinks drop pollen; jaw clenches leave a crease.
// A petal is settled once its slice of data is in, so the flower only ever knows the
// past. Watercolor paints the same growth (`WatercolorModel`).
// Origin: `FlowerModel` in the EEG art prototype (`prototype/eeg-art`), there built
// from a whole recording at once.

struct FlowerPetal {
  let angle: Double
  let path: Path
  let fold: Path?
  let tip: Double
  /// Where this petal starts to show (the ring inside it ends), 0…1 of its length.
  let shows: Double
  let ink: PetalInk
  /// Session seconds it starts to unfurl, and for how long.
  let appearsAt: Double
  let growFor: Double
  /// 0 restless … 1 calm.
  let density: Double
}

struct FlowerRing {
  let index: Int
  /// Session seconds the ring's minute begins.
  let start: Double
  let innerTip: Double
  /// How many petals the ring will hold once its minute is over.
  let count: Int
  /// Where its first petal points.
  let rotation: Double
  fileprivate(set) var petals: [FlowerPetal] = []

  /// The ring's reach: the mean of its petals' tips so far.
  var tip: Double {
    guard !petals.isEmpty else { return innerTip }
    return petals.map(\.tip).reduce(0, +) / Double(petals.count)
  }

  var isComplete: Bool { petals.count == count }
}

struct PollenGrain {
  let point: CGPoint
  let radius: Double
  /// Session seconds it lands.
  let at: Double
  let tint: Double
}

struct Stamen {
  let point: CGPoint
  let radius: Double
  let depth: Double
}

/// One sit's flower, grown as the sit happens. Not observed: the art advances it from
/// inside its TimelineView, once per display frame.
@MainActor
final class FlowerGrowth {
  static let ringLength = 60.0
  /// The first seconds of a ring's minute decide how many petals it opens.
  static let opening = 8.0
  static let centreRadius = 0.105
  static let firstTip = 0.135
  /// One flower's hand: the same sit always grows the same flower.
  static let seed: UInt64 = 404

  let length: Double
  let ringCount: Int
  let stamens: [Stamen]
  private(set) var rings: [FlowerRing] = []
  private(set) var pollen: [PollenGrain] = []
  /// The whole sit so far, as one colour: the light the flower sits in.
  private(set) var halo = PetalInk.from(BandPowers(delta: 0.3, theta: 0.22, alpha: 0.25, beta: 0.15, gamma: 0.08))

  /// Each ring's own random stream, so growing in steps gives the same flower as
  /// growing at once.
  private var hands: [SeededRandom] = []
  private var pollenHands: [SeededRandom] = []
  private var lastHaloFrames = 0

  init(length: Double) {
    self.length = length
    ringCount = max(Int((length / Self.ringLength).rounded(.up)), 1)
    stamens = (0..<64).map { index in
      let depth = sqrt((Double(index) + 0.5) / 64)
      return Stamen(
        point: .polar(Self.centreRadius * 0.86 * depth, Double(index) * 2.399_963),
        radius: Self.centreRadius * (0.07 + 0.05 * depth),
        depth: depth
      )
    }
  }

  /// The furthest any petal reaches once fully open.
  var finalOuter: Double {
    rings.flatMap(\.petals).map(\.tip).max() ?? Self.firstTip
  }

  /// The flower's reach at a session time, for the camera: each ring widens it over
  /// its minute.
  func outerRadius(at time: Double) -> Double {
    var outer = Self.firstTip
    for ring in rings {
      let progress = eegSmoothstep(ring.start + 6, ring.start + Self.ringLength + 2, time)
      guard progress > 0 else { break }
      outer = ring.innerTip + (ring.tip - ring.innerTip) * progress
    }
    return outer
  }

  /// Settles every ring and petal the sit's data now covers. Only new data is read.
  func catchUp(with sit: LiveSit) {
    let elapsed = sit.elapsed
    while true {
      if let k = rings.indices.last, !rings[k].isComplete {
        guard settleNextPetal(of: k, sit: sit, elapsed: elapsed) else { break }
      } else {
        guard rings.count < ringCount, openNextRing(sit: sit, elapsed: elapsed) else { break }
      }
    }
    // The halo follows the whole sit, refreshed once a second of data.
    let frames = sit.frames.count
    if frames - lastHaloFrames >= Int(LiveSit.frameRate) || (sit.isFinished && frames != lastHaloFrames),
       let whole = sit.mean(from: 0, to: elapsed) {
      halo = PetalInk.from(whole.powers)
      lastHaloFrames = frames
    }
  }

  // MARK: Growing

  private func openNextRing(sit: LiveSit, elapsed: Double) -> Bool {
    let k = rings.count
    let start = Double(k) * Self.ringLength
    guard elapsed >= start + Self.opening, let opening = sit.mean(from: start, to: start + Self.opening) else {
      return false
    }
    var hand = SeededRandom(seed: Self.seed &+ UInt64(k) &* 7_919)
    let busy = PetalInk.busy(opening.powers)
    let lean = PetalInk.thetaLean(opening.powers)
    let count = min(max(Int(((5 + Double(k) * 1.55) * (0.82 + 0.8 * busy - 0.22 * lean)).rounded()), 5), 30)
    rings.append(FlowerRing(
      index: k,
      start: start,
      innerTip: rings.last?.tip ?? Self.firstTip,
      count: count,
      rotation: Double(k) * 2.399_963 + hand.unit() * 0.6
    ))
    hands.append(hand)
    pollenHands.append(SeededRandom(seed: Self.seed &+ 31 &+ UInt64(k) &* 104_729))
    return true
  }

  private func settleNextPetal(of k: Int, sit: LiveSit, elapsed: Double) -> Bool {
    let ring = rings[k]
    let j = ring.petals.count
    let slot = (Self.ringLength - Self.opening) / Double(ring.count)
    let slotStart = ring.start + Self.opening + Double(j) * slot
    let slotEnd = slotStart + slot
    guard elapsed >= slotEnd,
          let here = sit.mean(from: slotStart - 4, to: slotEnd),
          let soFar = sit.mean(from: ring.start, to: slotEnd) else { return false }

    // Which petal a moment of this minute belongs to: the opening counts as the first.
    func petalIndex(at time: Double) -> Int {
      min(max(Int((time - ring.start - Self.opening) / slot), 0), ring.count - 1)
    }
    let mine = sit.events(from: j == 0 ? ring.start : slotStart, to: slotEnd)
      .filter { petalIndex(at: $0.time) == j }

    var hand = hands[k]
    let spacing = 2 * Double.pi / Double(ring.count)
    let alpha = here.powers.alpha * 0.6 + soFar.powers.alpha * 0.4
    let alphaN = eegSmoothstep(0.13, 0.42, alpha)
    let calm = here.calm * 0.6 + soFar.calm * 0.4
    let ruffle = 1 - eegSmoothstep(0.18, 0.8, calm)

    let tip = ring.innerTip + (0.05 + 0.036 * alphaN) * (0.9 + 0.2 * hand.unit())
    let angle = ring.rotation + Double(j) * spacing + (hand.unit() - 0.5) * 0.22 * spacing
    let roundness = 0.42 + 0.42 * ruffle
    let base = 0.03
    let shows = (ring.innerTip - base) / (tip - base)
    // Wide enough at the ring's edge to overlap its neighbours, so the tips read as
    // layered scallops.
    let halfAngle = spacing / 2 * (1.05 + 0.55 * alphaN)
    let halfWidth = min(
      ring.innerTip * tan(min(halfAngle, 1.1)) / max(PetalSpec.profile(shows, roundness: roundness), 0.2),
      tip * 0.5
    )
    let spec = PetalSpec(
      base: base,
      length: tip,
      halfWidth: halfWidth,
      roundness: roundness,
      ruffle: ruffle,
      waves: 6 + Int(ruffle * 6),
      phase: hand.unit() * 6.28,
      crease: mine.contains { $0.kind == .jawClench }
    )
    hands[k] = hand
    let (path, fold) = spec.paths(angle: angle)
    let petal = FlowerPetal(
      angle: angle,
      path: path,
      fold: fold,
      tip: tip,
      shows: shows,
      ink: PetalInk.from(here.powers).mixed(with: PetalInk.from(soFar.powers), 0.55),
      appearsAt: slotEnd,
      growFor: max(slot * 2.2, 7),
      density: 1 - ruffle
    )
    rings[k].petals.append(petal)

    var pollenHand = pollenHands[k]
    for _ in mine.filter({ $0.kind == .blink }) {
      let grainAngle = petal.angle + (pollenHand.unit() - 0.5) * spacing * 0.7
      let radius = ring.innerTip + (petal.tip - ring.innerTip) * (0.3 + 0.5 * pollenHand.unit())
      pollen.append(PollenGrain(
        point: .polar(radius, grainAngle),
        radius: 0.006 + 0.004 * pollenHand.unit(),
        at: petal.appearsAt + petal.growFor * 0.6,
        tint: pollenHand.unit()
      ))
    }
    pollenHands[k] = pollenHand
    return true
  }
}
#endif
