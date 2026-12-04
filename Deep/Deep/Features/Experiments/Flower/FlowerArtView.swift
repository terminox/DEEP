#if EXPERIMENTS
import SwiftUI

// Mindful Flower: the sit grows one flower, a ring of petals a minute (see
// `FlowerGrowth`). A pure picture on DEEP's pale atmosphere, no captions; it reads a
// `LiveSit`, so the same view plays a live demo and a real sit on a Muse 2.
// - The camera follows the flower's reach, so three rings fill the screen like ten.
// - An opening petal wears the live reading, then settles into its own colour.
// - The centre swells with the heartbeat (PPG) and opens over the sit.
// When the sit ends the flower rests, whole.
// Origin: variant B "Mine" of the EEG art prototype (`prototype/eeg-art`).

struct FlowerArtView: View {
  let sit: LiveSit

  var body: some View {
    ZStack {
      Color.moonCream
      AtmosphereBackground()
      // A demo loop hands over a new sit: start a new flower with it.
      FlowerBloom(sit: sit)
        .id(ObjectIdentifier(sit))
        .aspectRatio(1, contentMode: .fit)
        .padding(.horizontal, 8)
    }
    .ignoresSafeArea()
    .accessibilityElement()
    .accessibilityLabel("A flower growing one ring of petals for every minute of your sit")
  }
}

/// Owns one sit's flower and advances it each display frame.
private struct FlowerBloom: View {
  let sit: LiveSit
  @State private var growth: FlowerGrowth
  @State private var clock = BeatClock()

  init(sit: LiveSit) {
    self.sit = sit
    _growth = State(initialValue: FlowerGrowth(length: sit.length))
  }

  var body: some View {
    TimelineView(.animation) { timeline in
      let _ = growth.catchUp(with: sit)
      let time = sit.sessionTime(at: timeline.date)
      let live = sit.isFinished ? nil : sit.frame(at: timeline.date)
      let beat = clock.beat(
        at: timeline.date.timeIntervalSinceReferenceDate,
        heartRate: live?.heartRate ?? sit.frames.last?.heartRate ?? 64
      )
      Canvas { context, size in
        FlowerPainter.paint(&context, size: size, growth: growth, time: time, beat: beat, live: live)
      }
    }
  }
}

/// Integrates heart rate into a beat phase, so the centre's pulse follows a changing
/// rate without jumping.
@MainActor
private final class BeatClock {
  private var phase = 0.0
  private var lastWall: Double?

  func beat(at wall: Double, heartRate: Double) -> Double {
    if let lastWall { phase += min(max(wall - lastWall, 0), 0.1) * heartRate / 60 }
    lastWall = wall
    // A soft swell once per beat, not a flash.
    return pow(0.5 + 0.5 * cos(2 * .pi * (phase - floor(phase))), 2.5)
  }
}

// MARK: - Painting

private enum FlowerPainter {
  static func paint(
    _ context: inout GraphicsContext,
    size: CGSize,
    growth: FlowerGrowth,
    time: Double,
    beat: Double,
    live: EEGFrame?
  ) {
    let reach = growth.outerRadius(at: time) * 1.04
    let zoom = min(3.2, 0.86 / max(reach, 0.2))
    let scale = min(size.width, size.height) / 2 * zoom
    // Small dots go through an unscaled context, in points, so they stay round.
    var dots = context
    dots.translateBy(x: size.width / 2, y: size.height / 2)
    var c = dots
    c.scaleBy(x: scale, y: scale)
    let pixel = 1 / scale
    func onScreen(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * scale, y: point.y * scale) }

    // A coloured halo, never white, so the flower sits in light on the pale
    // atmosphere instead of in a grey smudge.
    let haloRadius = 1 / zoom
    c.fill(.disc(.zero, haloRadius), with: .radialGradient(
      Gradient(stops: [
        .init(color: growth.halo.body.opacity(0.42), location: 0),
        .init(color: growth.halo.body.opacity(0.26), location: 0.6),
        .init(color: growth.halo.body.opacity(0), location: 1)
      ]),
      center: .zero, startRadius: 0, endRadius: haloRadius
    ))

    let liveInk = live.map { PetalInk.from($0.relative) }
    let visible = growth.rings.filter { $0.start + FlowerGrowth.opening <= time }
    for ring in visible.reversed() {
      // This ring's soft shadow onto the ring behind it.
      if ring.index < (visible.last?.index ?? 0) {
        let outer = ring.tip + 0.05
        c.fill(.disc(.zero, outer), with: .radialGradient(
          Gradient(stops: [
            .init(color: Color.deepPlum.opacity(0), location: (ring.tip - 0.06) / outer),
            .init(color: Color.deepPlum.opacity(0.11), location: ring.tip / outer),
            .init(color: Color.deepPlum.opacity(0), location: 1)
          ]),
          center: .zero, startRadius: 0, endRadius: outer
        ))
      }
      for petal in ring.petals where petal.appearsAt <= time {
        let opened = eegSmoothstep(petal.appearsAt, petal.appearsAt + petal.growFor, time)
        var ink = petal.ink
        var path = petal.path
        var fold = petal.fold
        var tipReach = petal.tip
        var layer = c
        if opened < 1 {
          let transform = PetalSpec.unfurl(angle: petal.angle, growth: opened)
          path = path.applying(transform)
          fold = fold?.applying(transform)
          tipReach *= 0.3 + 0.7 * opened
          layer.opacity = min(1, opened * 3)
          // The opening petal wears the live reading, settling into its own.
          if let liveInk { ink = liveInk.mixed(with: ink, opened) }
        }
        paintPetal(&layer, path: path, fold: fold, ink: ink, angle: petal.angle, tip: tipReach, shows: petal.shows, pixel: pixel)
      }
    }

    for grain in growth.pollen where grain.at <= time {
      let pop = eegSmoothstep(grain.at, grain.at + 3, time)
      let radius = grain.radius * 260 * (0.4 + 0.6 * pop)
      let point = onScreen(grain.point)
      let gold = EEGBand.gamma.tint.mix(with: .peachCloud, by: 0.15 + 0.35 * grain.tint)
      dots.fill(.disc(point, radius * 2), with: .color(gold.opacity(0.25 * pop)))
      dots.fill(.disc(point, radius), with: .color(gold.mix(with: .duskRose, by: 0.18).opacity(pop)))
      dots.fill(
        .disc(CGPoint(x: point.x - radius * 0.3, y: point.y - radius * 0.3), radius * 0.4),
        with: .color(Color.moonCream.opacity(0.85 * pop))
      )
    }

    // The centre starts as a small bud and opens over the first half of the sit.
    let centre = 0.62 + 0.38 * eegSmoothstep(0, growth.length / 2, time)
    paintCentre(&c, dots: &dots, scale: scale, growth: growth, beat: beat, size: centre)
  }

  static func paintPetal(
    _ c: inout GraphicsContext,
    path: Path,
    fold: Path?,
    ink: PetalInk,
    angle: Double,
    tip: Double,
    shows: Double,
    pixel: Double
  ) {
    let shownFrom = min(max(shows, 0.05), 0.95)
    let gradient = Gradient(stops: [
      .init(color: ink.deep, location: max(shownFrom - 0.18, 0)),
      .init(color: ink.body, location: shownFrom + (1 - shownFrom) * 0.3),
      .init(color: ink.light, location: 1)
    ])
    c.fill(path, with: .linearGradient(gradient, startPoint: .zero, endPoint: .polar(tip, angle)))
    c.stroke(path, with: .color(.white.opacity(0.6)), lineWidth: 1.1 * pixel)
    if let fold {
      c.stroke(fold, with: .color(ink.deep.opacity(0.6)), style: StrokeStyle(lineWidth: 1.3 * pixel, lineCap: .round))
    }
  }

  static func paintCentre(
    _ c: inout GraphicsContext,
    dots: inout GraphicsContext,
    scale: Double,
    growth: FlowerGrowth,
    beat: Double,
    size: Double
  ) {
    let radius = FlowerGrowth.centreRadius * size
    let gold = EEGBand.gamma.tint
    let glow = radius * (2.0 + 0.45 * beat)
    c.fill(.disc(.zero, glow), with: .radialGradient(
      Gradient(stops: [
        .init(color: gold.mix(with: .peachCloud, by: 0.3).opacity(0.55 + 0.25 * beat), location: 0),
        .init(color: Color.peachCloud.opacity(0.35 + 0.15 * beat), location: 0.5),
        .init(color: Color.blushPowder.opacity(0), location: 1)
      ]),
      center: .zero, startRadius: 0, endRadius: glow
    ))
    c.fill(.disc(.zero, radius), with: .radialGradient(
      Gradient(colors: [
        gold.mix(with: .moonCream, by: 0.55),
        gold.mix(with: .peachCloud, by: 0.2),
        gold.mix(with: .duskRose, by: 0.28)
      ]),
      center: .zero, startRadius: 0, endRadius: radius
    ))
    let swell = (1 + 0.05 * beat) * size * scale
    for stamen in growth.stamens {
      let point = CGPoint(x: stamen.point.x * swell, y: stamen.point.y * swell)
      let dot = stamen.radius * swell
      let tone = gold.mix(with: .duskRose, by: 0.15 + 0.4 * stamen.depth)
      dots.fill(.disc(point, dot), with: .color(tone))
      dots.fill(
        .disc(CGPoint(x: point.x - dot * 0.3, y: point.y - dot * 0.3), dot * 0.45),
        with: .color(Color.moonCream.opacity(0.7))
      )
    }
  }
}

#Preview("Mid-sit, 10 min") {
  FlowerArtView(sit: .replaying(.regular, length: 600, upTo: 330))
}

#Preview("Finished, 10 min") {
  FlowerArtView(sit: .replaying(.regular, length: 600))
}

#Preview("Finished, 3 min") {
  FlowerArtView(sit: .replaying(.regular, length: 180))
}
#endif
