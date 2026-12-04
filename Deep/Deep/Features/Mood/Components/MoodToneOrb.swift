import SwiftUI

/// The faint white rim is the one `PlantGrowthHalo` gives its portrait, so the
/// disc sits in the frost rather than on it.
struct MoodToneOrb: View {
  /// Nil draws the unlogged day: a faint ring and no fill.
  let tone: MoodTone?
  var diameter: CGFloat = 36
  var isRinged = false

  private static let ringGap: CGFloat = 5

  var body: some View {
    ZStack {
      if let tone {
        Circle()
          .fill(tone.color)
          .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
      } else {
        Circle()
          .strokeBorder(Color.driftGrey.opacity(0.3), lineWidth: 1)
      }
    }
    .frame(width: diameter, height: diameter)
    .padding(Self.ringGap)
    .overlay {
      if isRinged {
        Circle()
          .strokeBorder(Color.deepPlum.opacity(0.5), lineWidth: 1.5)
      }
    }
    .accessibilityHidden(true)
  }
}

#Preview("Tone orbs") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: .rhythm) {
      HStack(spacing: 12) {
        ForEach(MoodTone.allCases, id: \.self) { tone in
          MoodToneOrb(tone: tone)
        }
      }
      HStack(spacing: 12) {
        MoodToneOrb(tone: .light, isRinged: true)
        MoodToneOrb(tone: nil)
        MoodToneOrb(tone: nil, isRinged: true)
      }
    }
  }
}
