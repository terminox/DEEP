#if EXPERIMENTS
import SwiftUI

// The α / θ / β → petal colour rule every flower uses (Mindful Flower, Watercolor
// and the flower printed on each lantern): alpha-led moments lean green, theta-led
// violet, and a busy (beta-led) mind pulls toward rose. Pastel.
// Origin: `PetalInk` in the EEG art prototype (`prototype/eeg-art`).

/// One petal's light as plain numbers, so a lantern stays a value.
nonisolated struct PetalTint: Equatable, Sendable {
  let red: Double
  let green: Double
  let blue: Double
}

/// One petal's colour family: deep at the hidden base, the body where the petal
/// shows, a pale tip.
nonisolated struct PetalInk: Equatable, Sendable {
  var hue: Double
  var saturation: Double
  var brightness: Double

  var body: Color { Color(hue: hue, saturation: saturation, brightness: brightness) }
  var deep: Color { Color(hue: hue, saturation: min(saturation + 0.16, 1), brightness: brightness - 0.13) }
  var light: Color { Color(hue: hue, saturation: saturation * 0.35, brightness: min(brightness + 0.03, 1)) }

  /// 0 alpha-led … 1 theta-led.
  static func thetaLean(_ powers: BandPowers) -> Double {
    eegSmoothstep(0.28, 0.56, powers.theta / max(powers.alpha + powers.theta, 0.001))
  }

  /// 0 quiet … 1 beta-led (a busy mind).
  static func busy(_ powers: BandPowers) -> Double {
    eegSmoothstep(0.10, 0.46, powers.beta / max(powers.alpha + powers.theta + powers.beta, 0.001))
  }

  static func from(_ powers: BandPowers) -> PetalInk {
    let busy = busy(powers)
    var hue = Self.lerpHue(EEGBand.alpha.hue, EEGBand.theta.hue, thetaLean(powers))
    hue = Self.lerpHue(hue, EEGBand.beta.hue, busy * 0.8)
    return PetalInk(hue: hue, saturation: 0.27 + 0.05 * (1 - busy), brightness: 0.96)
  }

  func mixed(with other: PetalInk, _ amount: Double) -> PetalInk {
    PetalInk(
      hue: Self.lerpHue(hue, other.hue, amount),
      saturation: saturation + (other.saturation - saturation) * amount,
      brightness: brightness + (other.brightness - brightness) * amount
    )
  }

  /// A touch richer, so it still reads printed on lantern paper.
  var printed: PetalInk {
    PetalInk(hue: hue, saturation: saturation + 0.12, brightness: brightness)
  }

  /// The body colour as plain RGB.
  var tint: PetalTint {
    let sector = Self.fraction(hue) * 6
    let chroma = brightness * saturation
    let second = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
    let base = brightness - chroma
    let (r, g, b): (Double, Double, Double) = switch Int(sector) {
    case 0: (chroma, second, 0)
    case 1: (second, chroma, 0)
    case 2: (0, chroma, second)
    case 3: (0, second, chroma)
    case 4: (second, 0, chroma)
    default: (chroma, 0, second)
    }
    return PetalTint(red: r + base, green: g + base, blue: b + base)
  }

  static func lerpHue(_ from: Double, _ to: Double, _ amount: Double) -> Double {
    var delta = to - from
    if delta > 0.5 { delta -= 1 } else if delta < -0.5 { delta += 1 }
    return fraction(from + delta * amount)
  }

  private static func fraction(_ x: Double) -> Double { x - floor(x) }
}
#endif
