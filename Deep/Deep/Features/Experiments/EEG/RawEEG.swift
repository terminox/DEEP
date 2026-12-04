#if EXPERIMENTS
import Foundation

// The raw EEG a Muse 2 streams: four sensors at 256 Hz, in microvolts around zero.
// One sample is a `SIMD4<Float>`, TP9 · AF7 · AF8 · TP10; NaN marks a gap (a sensor
// LibMuse couldn't read). Waveform draws the last few seconds of it. Raw is "what the
// headband streams now", not sit history, so it is kept by wall time and only for a
// moment.

/// The last few seconds of raw EEG, oldest first. A fixed ring, so a long sit never
/// grows it.
nonisolated struct RawEEGTail: Sendable {
  static let sampleRate = 256.0
  static let seconds = 4.0
  static let capacity = Int(sampleRate * seconds)

  private var ring = [SIMD4<Float>](repeating: SIMD4(repeating: .nan), count: RawEEGTail.capacity)
  private var next = 0
  /// Samples held, up to `capacity`.
  private(set) var count = 0
  /// Wall time (seconds since the reference date) the newest sample arrived.
  private(set) var newestWall: Double?

  init() {}

  mutating func append(_ batch: [SIMD4<Float>], wall: Double) {
    guard !batch.isEmpty else { return }
    for sample in batch.suffix(Self.capacity) {
      ring[next] = sample
      next = (next + 1) % Self.capacity
    }
    count = min(count + batch.count, Self.capacity)
    newestWall = wall
  }

  /// Every sample held, oldest first.
  var samples: [SIMD4<Float>] {
    let start = (next - count + Self.capacity) % Self.capacity
    return (0..<count).map { ring[(start + $0) % Self.capacity] }
  }
}

/// Raw EEG made up from a frame's band powers, for the simulated headband: a mix of
/// sines inside each band, scaled by the band's absolute power, with a blink's slow
/// bump on the forehead sensors and a jaw clench's muscle burst by the ears.
nonisolated enum SimulatedRawEEG {
  /// Frequencies (Hz) mixed inside each band, with a phase offset.
  private static let components: [(EEGBand, Double, Double)] = [
    (.delta, 1.6, 0.0), (.delta, 2.9, 1.3),
    (.theta, 5.2, 0.7), (.theta, 6.6, 2.1),
    (.alpha, 9.4, 0.3), (.alpha, 10.3, 1.9), (.alpha, 11.1, 2.8),
    (.beta, 15.5, 0.5), (.beta, 19.2, 1.1), (.beta, 24.7, 2.4),
    (.gamma, 33.0, 0.9), (.gamma, 39.5, 2.2)
  ]

  /// One sample of all four sensors at a wall time. `artifacts` are recent artifacts
  /// with the wall time each fired.
  static func sample(at wall: Double, frame: EEGFrame, artifacts: [(kind: EEGArtifactKind, wall: Double)]) -> SIMD4<Float> {
    var result = SIMD4<Float>()
    for channel in MuseChannel.allCases {
      result[channel.rawValue] = Float(value(channel: channel, wall: wall, frame: frame, artifacts: artifacts))
    }
    return result
  }

  private static func value(
    channel: MuseChannel,
    wall: Double,
    frame: EEGFrame,
    artifacts: [(kind: EEGArtifactKind, wall: Double)]
  ) -> Double {
    let c = Double(channel.rawValue)
    let alphaSite = frame.channelAlpha[channel.rawValue] / max(frame.relative.alpha, 0.001)
    var value = 0.0
    for (band, hz, phase) in components {
      // Slow amplitude and phase wander make it read as EEG, not a synth pad.
      let wobble = 1 + 0.45 * eegNoise(wall * 1.7 + hz + c * 5, seed: 3)
      let jitter = 0.9 * eegNoise(wall * 0.8 + hz * 3 + c, seed: 5)
      var amplitude = 7.5 * sqrt(pow(10, frame.absolute[band])) * wobble
      if band == .alpha { amplitude *= alphaSite }
      value += amplitude * sin(2 * .pi * hz * wall + phase + c * 0.9 + jitter)
    }
    value += 4 * eegNoise(wall * 90 + c * 13, seed: 8)
    if frame.fit[channel.rawValue] == .bad {
      value = value * 0.3 + 45 * eegNoise(wall * 3 + c, seed: 12) + 25 * sin(2 * .pi * 50 * wall)
    }
    for artifact in artifacts {
      let age = wall - artifact.wall
      switch artifact.kind {
      case .blink where channel.isFrontal:
        // A blink is a big slow bump on the forehead sensors.
        value += 130 * exp(-pow((age - 0.16) / 0.09, 2)) * (channel == .af7 ? 1 : 0.92)
      case .jawClench where age >= 0 && age < 0.9:
        // A clench is a burst of fast muscle noise, strongest by the ears.
        value += (channel.isFrontal ? 22.0 : 38.0) * sin(.pi * age / 0.9) * eegNoise(wall * 260 + c * 7, seed: 21)
      default:
        break
      }
    }
    return value
  }
}
#endif
