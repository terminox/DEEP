#if EXPERIMENTS
import SwiftUI

// Watercolor: the sit paints one flower, wet in wet, a ring of brush marks a minute
// (see `WatercolorModel`). A pure picture, a sheet of cold-press paper on a table, no
// captions; it reads a `LiveSit`, so the same view plays a live demo and a real sit on
// a Muse 2.
// - Marks spread and darken while wet, then dry into the sheet.
// - The camera follows the painting's reach, so three rings fill the sheet like ten.
// - Dried rings are cached layers; only the marks still wet repaint each frame.
// When the sit ends the painting rests, fully dry.
// Origin: variant B4 "wet-in-wet" of the EEG art prototype (`prototype/eeg-art`).

struct WatercolorArtView: View {
  let sit: LiveSit

  var body: some View {
    ZStack {
      WatercolorPainter.desk
      // A demo loop hands over a new sit: start a new painting with it.
      WatercolorPainting(sit: sit)
        .id(ObjectIdentifier(sit))
        .aspectRatio(0.88, contentMode: .fit)
        .padding(.horizontal, 14)
    }
    .ignoresSafeArea()
    .accessibilityElement()
    .accessibilityLabel("A watercolour flower painting itself, one ring for every minute of your sit")
  }
}

/// How the painting is framed on the sheet.
private enum Camera {
  /// The smallest reach framed, in flower units, so the first marks are not huge.
  static let minimumReach = 0.2
  /// Room around the flower's planned reach, and the share of the furthest mark that
  /// must stay on the sheet.
  static let petalRoom = 1.1
  static let markRoom = 0.95
  /// Seconds the camera takes to ease most of the way to a new reach.
  static let ease = 0.8
  /// Cached layers are painted at a rung of this ladder and scaled down to the live
  /// reach, so they repaint only when the reach crosses a rung.
  static let rungRatio = 1.08

  static func target(model: WatercolorModel, time: Double) -> Double {
    max(model.flower.outerRadius(at: time) * petalRoom, model.outer * markRoom, minimumReach)
  }
}

/// The ladder rung a reach is painted at.
private struct Rung: Equatable {
  let step: Int
  /// The reach the cached layers are painted for: at most the live reach.
  let reach: Double
  /// The scale that brings a layer painted for `reach` to the live reach.
  let fit: Double

  init(reach live: Double) {
    let step = max(Int(floor(log(live / Camera.minimumReach) / log(Camera.rungRatio))), 0)
    let reach = Camera.minimumReach * pow(Camera.rungRatio, Double(step))
    self.step = step
    self.reach = reach
    fit = reach / live
  }
}

/// Eases the framing towards the painting's reach, so it widens smoothly as marks
/// land further out.
@MainActor
private final class CameraFollow {
  private var reach: Double?
  private var lastWall: Double?

  func reach(following target: Double, at wall: Double) -> Double {
    defer { lastWall = wall }
    guard let reach, let lastWall else {
      reach = target
      return target
    }
    let step = min(max(wall - lastWall, 0), 0.1)
    let next = reach + (target - reach) * (1 - exp(-step / Camera.ease))
    self.reach = next
    return next
  }
}

/// Owns one sit's painting and advances it each display frame.
private struct WatercolorPainting: View {
  let sit: LiveSit
  @State private var model: WatercolorModel
  @State private var camera = CameraFollow()

  init(sit: LiveSit) {
    self.sit = sit
    _model = State(initialValue: WatercolorModel(length: sit.length))
  }

  var body: some View {
    TimelineView(.animation) { timeline in
      let _ = model.catchUp(with: sit)
      let time = sit.sessionTime(at: timeline.date)
      let reach = camera.reach(
        following: Camera.target(model: model, time: time),
        at: timeline.date.timeIntervalSinceReferenceDate
      )
      WatercolorSheet(model: model, time: time, rung: Rung(reach: reach))
    }
  }
}

/// The sheet, built as a stack of layers glazed onto each other, so the live sit
/// repaints only the marks that are still wet.
private struct WatercolorSheet: View {
  let model: WatercolorModel
  let time: Double
  let rung: Rung

  var body: some View {
    let anchor = WatercolorPainter.Frame.anchor
    let shown = model.rings.filter { time >= $0.start + FlowerGrowth.opening }
    ZStack {
      WatercolorGround()
      ForEach(shown, id: \.index) { ring in
        WatercolorRingLayer(ring: ring, time: time, reach: rung.reach, key: .settled(ring, time: time, rung: rung))
          .equatable()
          .scaleEffect(rung.fit, anchor: anchor)
          .blendMode(.multiply)
      }
      if shown.contains(where: { WatercolorPainter.isWet($0, at: time) }) {
        Canvas { context, size in
          let frame = WatercolorPainter.Frame(size: size, reach: rung.reach)
          for ring in shown where WatercolorPainter.isWet(ring, at: time) {
            WatercolorPainter.ring(context, frame: frame, ring: ring, time: time, part: .wet)
          }
        }
        .scaleEffect(rung.fit, anchor: anchor)
        .blendMode(.multiply)
      }
      WatercolorTouchesLayer(
        model: model, time: time, reach: rung.reach,
        key: WatercolorLayerKey(rung: rung.step, laid: model.splatter.count { time >= $0.at })
      )
      .equatable()
      .scaleEffect(rung.fit, anchor: anchor)
      .blendMode(.multiply)
    }
  }
}

/// What a cached layer would paint: it repaints only when this changes.
private nonisolated struct WatercolorLayerKey: Equatable {
  let rung: Int
  var ring = -1
  /// Marks laid so far: grows as the sit goes on.
  let laid: Int
  var down = 0
  var dried = 0

  /// A ring's flood and dried marks at `time`.
  static func settled(_ ring: PaintedRing, time: Double, rung: Rung) -> Self {
    let strokes = ring.layers.joined()
    return WatercolorLayerKey(
      rung: rung.step,
      ring: ring.index,
      laid: ring.laid,
      down: strokes.count { WatercolorPainter.isDown($0, at: time) },
      dried: strokes.count { WatercolorPainter.isDry($0, at: time) }
    )
  }
}

/// The paper, painted once.
private struct WatercolorGround: View {
  var body: some View {
    Canvas { context, size in
      WatercolorPainter.sheet(context, rect: CGRect(origin: .zero, size: size).insetBy(dx: 6, dy: 8))
    }
  }
}

/// One ring's flood and dried marks. `key` changes only when a mark lands, floods or
/// dries, or the framing crosses a rung, so a finished ring is never painted twice.
private struct WatercolorRingLayer: View, Equatable {
  let ring: PaintedRing
  let time: Double
  let reach: Double
  let key: WatercolorLayerKey

  nonisolated static func == (a: Self, b: Self) -> Bool { a.key == b.key }

  var body: some View {
    Canvas { context, size in
      WatercolorPainter.ring(
        context, frame: WatercolorPainter.Frame(size: size, reach: reach),
        ring: ring, time: time, part: .settled
      )
    }
  }
}

/// Splatter and stamens. `key` changes only when a splatter lands.
private struct WatercolorTouchesLayer: View, Equatable {
  let model: WatercolorModel
  let time: Double
  let reach: Double
  let key: WatercolorLayerKey

  nonisolated static func == (a: Self, b: Self) -> Bool { a.key == b.key }

  var body: some View {
    Canvas { context, size in
      WatercolorPainter.touches(
        context, frame: WatercolorPainter.Frame(size: size, reach: reach), model: model, time: time
      )
    }
  }
}

#Preview("Mid-sit, 10 min") {
  WatercolorArtView(sit: .replaying(.regular, length: 600, upTo: 330))
}

#Preview("Finished, 10 min") {
  WatercolorArtView(sit: .replaying(.regular, length: 600))
}

#Preview("Finished, 3 min") {
  WatercolorArtView(sit: .replaying(.regular, length: 180))
}
#endif
