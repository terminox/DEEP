#if EXPERIMENTS
import SwiftUI

// The small flower printed on every lantern's paper, as in the prototype's Yi Peng
// exhibition. Each petal is one slice of the lantern's four seconds, coloured by the
// band mix of that slice: alpha-led petals lean green, theta-led violet, a busy
// (beta-led) slice rose. A busier window grows more petals; a calm one keeps them
// smooth and round, a restless one ruffles them.
// Colours come from `PetalInk` (Flower/PetalInk.swift), printed a touch richer.
// Origin: `petalPaths` in the EEG art prototype (`prototype/eeg-art`).

// MARK: - Petal geometry

/// The flower's petal outlines in its own unit space (outer reach 1, centred on the
/// origin), one per tint, first petal pointing up.
enum LanternFlowerShape {
  static func petals(count: Int, ruffle: Double) -> [Path] {
    let halfWidth = 0.5 * sin(Double.pi / Double(count) * 1.3)
    return (0..<count).map { index in
      petal(
        halfWidth: halfWidth,
        roundness: 0.45 + 0.4 * ruffle,
        ruffle: ruffle,
        phase: Double(index),
        angle: Double(index) * 2 * .pi / Double(count) - .pi / 2
      )
    }
  }

  /// A petal along +x from 0.05 to 1, its edge pushed in and out toward the tip
  /// when ruffled, smoothed, then turned to `angle`.
  private static func petal(halfWidth: Double, roundness: Double, ruffle: Double, phase: Double, angle: Double) -> Path {
    let samples = 40
    let base = 0.05
    let waves = 6.0
    func profile(_ u: Double) -> Double {
      pow(max(sin(.pi * pow(min(max(u, 0), 1), 1.25)), 0), roundness)
    }

    var outline: [CGPoint] = []
    outline.reserveCapacity(samples)
    for index in 0..<samples {
      let s = 2 * Double.pi * Double(index) / Double(samples)
      let u = (1 - cos(s)) / 2
      let side: Double = s <= .pi ? 1 : -1
      outline.append(CGPoint(x: base + u * (1 - base), y: side * halfWidth * profile(u)))
    }

    let amplitude = ruffle * 0.028
    var shaped: [CGPoint] = []
    shaped.reserveCapacity(samples)
    for index in 0..<samples {
      let s = 2 * Double.pi * Double(index) / Double(samples)
      let u = (1 - cos(s)) / 2
      let previous = outline[(index - 1 + samples) % samples]
      let next = outline[(index + 1) % samples]
      let tx = next.x - previous.x
      let ty = next.y - previous.y
      let norm = max(sqrt(tx * tx + ty * ty), 0.000_001)
      let offset = amplitude * eegSmoothstep(0.3, 0.72, u)
        * (sin(waves * s + phase) + 0.35 * sin((waves * 2 + 1) * s + phase * 1.7))
      shaped.append(CGPoint(x: outline[index].x - ty / norm * offset, y: outline[index].y + tx / norm * offset))
    }

    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    var path = Path()
    path.move(to: mid(shaped[samples - 1], shaped[0]))
    for index in 0..<samples {
      path.addQuadCurve(to: mid(shaped[index], shaped[(index + 1) % samples]), control: shaped[index])
    }
    path.closeSubpath()
    return path.applying(CGAffineTransform(rotationAngle: angle))
  }
}

#endif
