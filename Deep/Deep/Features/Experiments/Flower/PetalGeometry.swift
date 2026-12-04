#if EXPERIMENTS
import SwiftUI

// Petal outlines in flower units (the finished flower's reach is about 1, centred
// on the origin). Shared by Mindful Flower's growth and its painter.
// Origin: `PetalSpec` and `petalPaths` in the EEG art prototype (`prototype/eeg-art`).

struct PetalSpec {
  var base = 0.03
  /// Tip radius, in flower units.
  var length: Double
  var halfWidth: Double
  /// Exponent on the width profile: < 0.5 round and full, → 1 pointed.
  var roundness: Double
  /// 0 smooth … 1 ruffled.
  var ruffle: Double
  var waves: Int
  var phase: Double
  var crease = false

  /// The petal's half-width at `u` (0 base … 1 tip), as a share of `halfWidth`.
  static func profile(_ u: Double, roundness: Double) -> Double {
    pow(max(sin(.pi * pow(min(max(u, 0), 1), 1.25)), 0), roundness)
  }

  /// The outline along +x, smoothed, then turned to `angle`, and the fold line
  /// when the petal carries a crease.
  func paths(angle: Double, samples: Int = 88) -> (outline: Path, fold: Path?) {
    var outline: [CGPoint] = []
    outline.reserveCapacity(samples)
    for index in 0..<samples {
      let s = 2 * Double.pi * Double(index) / Double(samples)
      let u = (1 - cos(s)) / 2
      let side: Double = s <= .pi ? 1 : -1
      let width = halfWidth * Self.profile(u, roundness: roundness)
      outline.append(CGPoint(x: base + u * (length - base), y: side * width))
    }

    // Ruffle: push the edge in and out along its normal, strongest at the tip.
    var shaped: [CGPoint] = []
    shaped.reserveCapacity(samples)
    let amplitude = ruffle * (0.012 + 0.016 * length)
    for index in 0..<samples {
      let s = 2 * Double.pi * Double(index) / Double(samples)
      let u = (1 - cos(s)) / 2
      let previous = outline[(index - 1 + samples) % samples]
      let next = outline[(index + 1) % samples]
      let tx = next.x - previous.x
      let ty = next.y - previous.y
      let norm = max(sqrt(tx * tx + ty * ty), 0.000_001)
      var offset = amplitude * eegSmoothstep(0.3, 0.72, u) * (
        sin(Double(waves) * s + phase) + 0.35 * sin(Double(waves * 2 + 1) * s + phase * 1.7)
      )
      if crease, s < .pi {
        offset -= halfWidth * 0.32 * exp(-pow((u - 0.82) / 0.05, 2))
      }
      shaped.append(CGPoint(x: outline[index].x - ty / norm * offset, y: outline[index].y + tx / norm * offset))
    }

    let turn = CGAffineTransform(rotationAngle: angle)
    var path = Path()
    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    path.move(to: mid(shaped[samples - 1], shaped[0]))
    for index in 0..<samples {
      path.addQuadCurve(to: mid(shaped[index], shaped[(index + 1) % samples]), control: shaped[index])
    }
    path.closeSubpath()

    var fold: Path?
    if crease {
      let along = length - base
      let width = halfWidth * Self.profile(0.82, roundness: roundness)
      var line = Path()
      line.move(to: CGPoint(x: base + along * 0.82, y: width * 0.66))
      line.addQuadCurve(
        to: CGPoint(x: base + along * 0.64, y: width * 0.08),
        control: CGPoint(x: base + along * 0.76, y: width * 0.22)
      )
      fold = line.applying(turn)
    }
    return (path.applying(turn), fold)
  }

  /// Grows a petal out of its ring: short and narrow, curled, then unfurled.
  static func unfurl(angle: Double, growth: Double) -> CGAffineTransform {
    let along = 0.3 + 0.7 * growth
    let across = 0.35 + 0.65 * growth
    let curl = (1 - growth) * 0.45
    return CGAffineTransform(rotationAngle: -angle)
      .concatenating(CGAffineTransform(scaleX: along, y: across))
      .concatenating(CGAffineTransform(rotationAngle: angle + curl))
  }
}

extension CGPoint {
  /// A point `radius` from the origin at `angle` radians.
  static func polar(_ radius: Double, _ angle: Double) -> CGPoint {
    CGPoint(x: radius * cos(angle), y: radius * sin(angle))
  }
}

extension Path {
  /// A circle around `center`.
  static func disc(_ center: CGPoint, _ radius: Double) -> Path {
    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
  }
}
#endif
