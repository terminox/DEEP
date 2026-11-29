#if EXPERIMENTS
import SwiftUI

// The one colour per EEG band every experiment uses, so "alpha" reads as the same
// green on a lantern's flower, a petal and a waveform chart.
// Origin: the EEG art prototype's `EEGPalette` (`prototype/eeg-art`).

// MARK: - Palette (experiment-local source of truth)

nonisolated private struct EEGBandColorToken {
  let red: Double
  let green: Double
  let blue: Double

  var color: Color { Color(red: red, green: green, blue: blue) }

  /// The token's hue, 0…1.
  var hue: Double {
    let high = max(red, green, blue)
    let low = min(red, green, blue)
    let spread = high - low
    guard spread > 0 else { return 0 }
    let sector: Double
    if high == red {
      sector = (green - blue) / spread
    } else if high == green {
      sector = 2 + (blue - red) / spread
    } else {
      sector = 4 + (red - green) / spread
    }
    let turn = sector / 6
    return turn - floor(turn)
  }
}

nonisolated private enum EEGBandPalette {
  static let duskIndigo = EEGBandColorToken(red: 0.420, green: 0.478, blue: 0.784)
  static let violetDrift = EEGBandColorToken(red: 0.663, green: 0.494, blue: 0.851)
  static let auroraGreen = EEGBandColorToken(red: 0.388, green: 0.769, blue: 0.659)
  static let warmRose = EEGBandColorToken(red: 0.929, green: 0.565, blue: 0.565)
  static let pollenGold = EEGBandColorToken(red: 0.957, green: 0.784, blue: 0.447)
}

// MARK: - Bands

extension EEGBand {
  private nonisolated var token: EEGBandColorToken {
    switch self {
    case .delta: EEGBandPalette.duskIndigo
    case .theta: EEGBandPalette.violetDrift
    case .alpha: EEGBandPalette.auroraGreen
    case .beta: EEGBandPalette.warmRose
    case .gamma: EEGBandPalette.pollenGold
    }
  }

  /// The band's colour.
  var tint: Color { token.color }

  /// The band colour's hue, 0…1, for rules that blend between bands.
  nonisolated var hue: Double { token.hue }
}
#endif
