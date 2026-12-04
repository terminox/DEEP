#if EXPERIMENTS
import SwiftUI

// Watercolor's brush: lays the marks of a `WatercolorModel` down as plain soft shapes;
// `watercolorPaint` (WatercolorPaint.metal) is what turns them into paint, wet in wet
// on cold-press paper.
// Origin: `PaintedFlowerPainter` and the `.wetInWet` `PaintStyle` of the EEG art
// prototype (`prototype/eeg-art`).

// MARK: - Palette (experiment-local source of truth)

private struct WatercolorColorToken {
  let red: Double
  let green: Double
  let blue: Double
  var color: Color { Color(red: red, green: green, blue: blue) }
}

/// The painter's table, paper and tubes. The DEEP palette has no paper or pigment.
private enum WatercolorPalette {
  /// The table the sheet lies on, lit from above.
  static let deskLight = WatercolorColorToken(red: 0.90, green: 0.87, blue: 0.83)
  static let deskShade = WatercolorColorToken(red: 0.84, green: 0.80, blue: 0.76)
  /// Cold-press cotton paper.
  static let coldPress = WatercolorColorToken(red: 0.985, green: 0.972, blue: 0.945)
  /// Raw sienna: the heart, and the earth every tube is warmed with.
  static let rawSienna = WatercolorColorToken(red: 0.72, green: 0.47, blue: 0.22)
}

private extension ShapeStyle where Self == Color {
  static var deskLight: Color { WatercolorPalette.deskLight.color }
  static var deskShade: Color { WatercolorPalette.deskShade.color }
  static var coldPress: Color { WatercolorPalette.coldPress.color }
  static var rawSienna: Color { WatercolorPalette.rawSienna.color }
}

// MARK: - The brush

/// How one ring's brush marks turn into paint (the knobs of `watercolorPaint`).
private struct PaintLook {
  /// 0 crisp … 1 flooded: how far the edge feathers and wanders.
  var wet: Double
  /// 0 full … 1 starved: how much the mark breaks up on the paper.
  var dry: Double
  /// Pigment gathered at the drying edge.
  var pool: Double
  /// Pigment settling into the paper's grain.
  var grain: Double
  /// Where the brush lands: 0 dark at the base, 1 dark at the tip.
  var grade: Double
  /// Visible bristle lines.
  var streak: Double
  /// Backruns.
  var bloom: Double
  /// Overall pigment strength.
  var load: Double
  /// How far the hand wobbles the edge.
  var warp: Double
  /// How gradually the stroke lifts off at its base.
  var lift: Double
  /// Softness of the mark before it becomes paint, in points at unit scale.
  var blur: Double

  /// The brush for a minute of the sit. A calm minute paints with a full, wet brush;
  /// a restless one runs dry and breaks.
  init(calm: Double) {
    wet = 0.5 + 0.4 * calm
    dry = 0.3 * (1 - calm)
    pool = 0.6
    grain = 0.6
    grade = 0.3
    streak = 0.1
    bloom = 0.85
    load = 0.78
    warp = 1
    lift = 0.5
    blur = 4.5
  }
}

/// Wet-in-wet's hand.
private enum Brush {
  /// A tube pigment for a band-power hue, warmed with sienna.
  static let saturation = 0.62
  static let brightness = 0.7
  static let warmth = 0.1
  /// The flooded pass under a ring's marks, where neighbours run into each other.
  static let underwashLoad = 0.42
  static let underwashBlur = 10.0
  /// Share of a mark's time spent laying it down; the rest it spends drying.
  static let laying = 0.34
  /// The paper's surface seed, so the sheet is the same sheet every time.
  static let paperSeed = 40.0
  /// The deckled edge's tear.
  static let deckleSeed: UInt64 = 5_521

  /// A tube pigment for a band-power hue, let down with water.
  static func pigment(hue: Double, dilution: Double) -> Color {
    Color(hue: hue, saturation: saturation, brightness: brightness)
      .mix(with: .rawSienna, by: warmth)
      .mix(with: .coldPress, by: dilution)
  }
}

enum WatercolorPainter {
  // MARK: The sheet

  /// The table the sheet lies on.
  static let desk = LinearGradient(colors: [.deskLight, .deskShade], startPoint: .top, endPoint: .bottom)

  /// A sheet of cold-press paper with a deckled edge, lit so its surface shows.
  static func sheet(_ context: GraphicsContext, rect: CGRect) {
    let path = deckle(rect)
    var shadow = context
    shadow.addFilter(.shadow(color: .black.opacity(0.2), radius: 9, x: 0, y: 5))
    shadow.fill(path, with: .color(.coldPress))
    var paper = context
    paper.addFilter(.colorShader(ShaderLibrary.watercolorPaper(.float(Brush.paperSeed))))
    paper.fill(path, with: .color(.coldPress))
  }

  private static func deckle(_ rect: CGRect) -> Path {
    var random = SeededRandom(seed: Brush.deckleSeed)
    var points: [CGPoint] = []
    let step = 5.0
    func edge(from: CGPoint, to: CGPoint, normal: CGPoint) {
      let length = hypot(to.x - from.x, to.y - from.y)
      let count = max(Int(length / step), 1)
      for index in 0..<count {
        let along = Double(index) / Double(count)
        let tear = pow(random.unit(), 2.2) * 2.4
        points.append(CGPoint(
          x: from.x + (to.x - from.x) * along + normal.x * tear,
          y: from.y + (to.y - from.y) * along + normal.y * tear
        ))
      }
    }
    edge(from: CGPoint(x: rect.minX, y: rect.minY), to: CGPoint(x: rect.maxX, y: rect.minY), normal: CGPoint(x: 0, y: 1))
    edge(from: CGPoint(x: rect.maxX, y: rect.minY), to: CGPoint(x: rect.maxX, y: rect.maxY), normal: CGPoint(x: -1, y: 0))
    edge(from: CGPoint(x: rect.maxX, y: rect.maxY), to: CGPoint(x: rect.minX, y: rect.maxY), normal: CGPoint(x: 0, y: -1))
    edge(from: CGPoint(x: rect.minX, y: rect.maxY), to: CGPoint(x: rect.minX, y: rect.minY), normal: CGPoint(x: 1, y: 0))
    var path = Path()
    path.addLines(points)
    path.closeSubpath()
    return path
  }

  // MARK: The flower

  /// Where the flower sits on the sheet, sized to a reach in flower units.
  struct Frame {
    /// The flower's centre, as a share of the sheet.
    static let anchor = UnitPoint(x: 0.5, y: 0.48)
    /// How much of the sheet's width the reach spans from the centre.
    static let span = 0.41

    let place: CGAffineTransform
    let scale: Double
    /// Marks are sized in points; `unit` keeps blur and wobble in proportion.
    var unit: Double { scale / 150 }

    init(size: CGSize, reach: Double) {
      scale = size.width * Self.span / reach
      place = CGAffineTransform(translationX: size.width * Self.anchor.x, y: size.height * Self.anchor.y)
        .scaledBy(x: scale, y: scale)
    }
  }

  /// Which marks of a ring to paint. Split so the live sit repaints only what is
  /// still moving.
  enum Part {
    /// Marks that have dried, and the flooded wash under them.
    case settled
    /// Marks the brush is laying down right now.
    case wet
  }

  /// Whether a mark is down far enough to flood into its neighbours.
  static func isDown(_ stroke: PaintStroke, at time: Double) -> Bool {
    time >= stroke.appearsAt + stroke.growFor * Brush.laying
  }

  static func isDry(_ stroke: PaintStroke, at time: Double) -> Bool {
    time >= stroke.appearsAt + stroke.growFor
  }

  /// Whether a ring has marks still to come or still wet.
  static func isWet(_ ring: PaintedRing, at time: Double) -> Bool {
    !ring.isComplete || ring.layers.joined().contains { !isDry($0, at: time) }
  }

  static func ring(
    _ context: GraphicsContext, frame: Frame, ring: PaintedRing, time: Double, part: Part
  ) {
    let place = frame.place
    let unit = frame.unit
    let look = PaintLook(calm: ring.calm)
    let ringCentre = ring.centre.applying(place)
    func shader(_ look: PaintLook, seed: Double) -> Shader {
      ShaderLibrary.watercolorPaint(
        .float2(ringCentre),
        .float(ring.innerRadius * frame.scale),
        .float(ring.outerRadius * frame.scale),
        .float4(look.wet, look.dry, look.pool, look.grain),
        .float4(seed, look.grade, look.streak, look.bloom),
        .float3(look.load, look.warp * unit, look.lift)
      )
    }
    func colour(_ stroke: PaintStroke) -> Color { Brush.pigment(hue: stroke.hue, dilution: stroke.dilution) }

    if case .settled = part {
      // Everything already down in this ring, flooded together.
      let down = ring.layers.joined().filter { isDown($0, at: time) }
      if !down.isEmpty {
        var flood = look
        flood.wet = 1
        flood.pool = 0
        flood.dry = 0
        flood.streak = 0
        flood.lift = 1
        flood.load = Brush.underwashLoad
        let seed = Double(ring.index) * 3.3 + 50
        marks(context, shader: shader(flood, seed: seed), blur: Brush.underwashBlur * unit, unit: unit) { soft in
          for stroke in down { soft.fill(stroke.path.applying(place), with: .color(colour(stroke))) }
        }
      }
    }

    for (index, layer) in ring.layers.enumerated() {
      let seed = Double(ring.index * 7 + index) * 1.37
      switch part {
      case .settled:
        let dried = layer.filter { isDry($0, at: time) }
        guard !dried.isEmpty else { continue }
        marks(context, shader: shader(look, seed: seed), blur: look.blur * unit, unit: unit) { soft in
          for stroke in dried { soft.fill(stroke.path.applying(place), with: .color(colour(stroke))) }
        }

      case .wet:
        // Marks still going down each get their own layer, so each can be wetter,
        // darker or fainter than its neighbours.
        for stroke in layer where time >= stroke.appearsAt && !isDry(stroke, at: time) {
          let progress = (time - stroke.appearsAt) / stroke.growFor
          // A third of the time laying the mark, the rest watching it dry: wet paint
          // is darker and still spreading.
          let reveal = eegSmoothstep(0, Brush.laying, progress)
          let wetness = 1 - eegSmoothstep(Brush.laying, 1, progress)
          var wetLook = look
          wetLook.wet = min(look.wet + 0.3 * wetness, 1)
          wetLook.load *= 1 + 0.28 * wetness
          wetLook.pool *= 1 - 0.7 * wetness
          marks(context, shader: shader(wetLook, seed: seed), blur: look.blur * unit, unit: unit) { soft in
            if reveal < 1 {
              soft.clip(to: swept(from: stroke, reveal: reveal, grade: look.grade).applying(place))
            }
            soft.fill(stroke.path.applying(place), with: .color(colour(stroke)))
          }
        }
      }
    }
  }

  /// The small touches: splatter flicked off the brush, and the heart's stamens.
  static func touches(
    _ context: GraphicsContext, frame: Frame, model: WatercolorModel, time: Double
  ) {
    dots(context, model.splatter.filter { time >= $0.at }, frame: frame, seed: 71)
    dots(context, model.stamens, frame: frame, seed: 23)
  }

  /// The part of a mark the brush has covered so far: a half-plane that sweeps from
  /// where the brush lands to where it lifts.
  private static func swept(from stroke: PaintStroke, reveal: Double, grade: Double) -> Path {
    let from = grade > 0.5 ? stroke.tip : stroke.base
    let to = grade > 0.5 ? stroke.base : stroke.tip
    let length = max(hypot(to.x - from.x, to.y - from.y), 0.0001)
    let direction = CGPoint(x: (to.x - from.x) / length, y: (to.y - from.y) / length)
    let normal = CGPoint(x: -direction.y, y: direction.x)
    let back = CGPoint(x: from.x - direction.x * 2, y: from.y - direction.y * 2)
    let reach = length * (reveal * 1.25 - 0.1)
    let front = CGPoint(x: from.x + direction.x * reach, y: from.y + direction.y * reach)
    var path = Path()
    path.addLines([
      CGPoint(x: back.x + normal.x * 3, y: back.y + normal.y * 3),
      CGPoint(x: front.x + normal.x * 3, y: front.y + normal.y * 3),
      CGPoint(x: front.x - normal.x * 3, y: front.y - normal.y * 3),
      CGPoint(x: back.x - normal.x * 3, y: back.y - normal.y * 3)
    ])
    path.closeSubpath()
    return path
  }

  /// Small round touches of the brush tip, in raw sienna.
  private static func dots(_ context: GraphicsContext, _ dots: [PaintDot], frame: Frame, seed: Double) {
    guard !dots.isEmpty else { return }
    let unit = frame.unit
    let shader = ShaderLibrary.watercolorPaint(
      .float2(CGPoint.zero), .float(-10_000), .float(1),
      .float4(0.12, 0.1, 0.9, 0.35),
      .float4(seed, 1, 0.1, 0.2),
      .float3(0.92, 0.35 * unit, 0)
    )
    marks(context, shader: shader, blur: 0.9 * unit, unit: unit) { soft in
      for dot in dots {
        let point = dot.point.applying(frame.place)
        let radius = dot.radius * frame.scale
        soft.fill(
          Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
          with: .color(.rawSienna)
        )
      }
    }
  }

  /// Draws soft shapes, then turns them into paint glazed onto the sheet.
  private static func marks(
    _ context: GraphicsContext, shader: Shader, blur: Double, unit: Double,
    draw: (inout GraphicsContext) -> Void
  ) {
    // The shader wobbles the edge by up to ~7 units; leave it room to sample.
    let reach = max(18, 8 * unit)
    var glaze = context
    glaze.blendMode = .multiply
    glaze.drawLayer { paint in
      paint.addFilter(.layerShader(shader, maxSampleOffset: CGSize(width: reach, height: reach)))
      paint.drawLayer { soft in
        soft.addFilter(.blur(radius: blur))
        draw(&soft)
      }
    }
  }
}
#endif
