#if EXPERIMENTS
import SwiftUI

/// Everything Waveform's After screen draws, read once from a finished sit. Every
/// window is a share of how long the sit actually ran, so a 3-minute sit, a 10-minute
/// sit and one ended at 40 seconds all read the same way; a sit with no frames yields
/// zeros and empty charts, never a crash.
struct WaveformSummary {
  struct PhaseSpan {
    let phase: MeditationPhase
    let start: Double
    let end: Double
  }

  /// Session seconds the sit ran.
  let duration: Double
  /// The sit ran its full length (not ended early).
  let isComplete: Bool
  let length: Double

  // The short version.
  /// Mean relative alpha over the first fifth of the sit.
  let baselineAlpha: Double
  /// Best mean relative alpha over three tenths of the sit, and when it started.
  let peakAlpha: Double
  let peakAlphaStart: Double
  let peakAlphaEnd: Double
  /// Theta from 55% to 80% of the sit against its first fifth.
  let thetaRisePercent: Int
  let thetaStart: Double
  let thetaEnd: Double
  let averageCalm: Double
  let averageStillness: Double

  // Phases.
  let phases: [PhaseSpan]
  /// Seconds spent in each phase.
  let timeInPhase: [MeditationPhase: Double]
  let wanderEpisodes: Int

  // Body.
  /// Mean heart rate over the first and the last tenth of the sit.
  let heartRateStart: Double
  let heartRateEnd: Double
  /// Heart rate across the sit, evenly spaced.
  let heartRate: [Double]

  // Muscle.
  let events: [EEGEvent]
  let blinks: Int
  let jawClenches: Int
  /// Blinks a minute over the first and last fifth; nil when the sit was too short
  /// for a rate to mean anything.
  let blinksPerMinute: (start: Double, end: Double)?

  // Charts.
  /// Session seconds of each stacked sample.
  let times: [Double]
  /// Per sample, the cumulative boundaries 0, δ, δ+θ, … up to 1 (six values).
  let stacks: [[Double]]
  let spectrogram: CGImage?

  var alphaRisePercent: Int { Int(((peakAlpha / max(baselineAlpha, 0.001)) - 1) * 100) }

  init(_ sit: LiveSit) {
    duration = sit.elapsed
    length = sit.length
    isComplete = sit.elapsed >= sit.length
    // One frame a second is plenty for every chart and fact.
    let seconds = stride(from: 0, to: sit.frames.count, by: Int(LiveSit.frameRate)).map { sit.frames[$0] }
    let count = seconds.count
    let duration = self.duration

    func mean(_ from: Double, _ to: Double, _ value: (EEGFrame) -> Double) -> Double {
      let range = Self.indices(from: from, to: to, count: count)
      guard !range.isEmpty else { return 0 }
      return seconds[range].reduce(0) { $0 + value($1) } / Double(range.count)
    }

    // Alpha: the best stretch against the opening.
    baselineAlpha = mean(0, 0.2) { $0.relative.alpha }
    let window = max(Int(Double(count) * 0.3), 1)
    let earliest = min(Int(Double(count) * 0.1), max(count - window, 0))
    var bestAlpha = 0.0
    var bestStart = earliest
    for start in stride(from: earliest, through: max(count - window, earliest), by: max(count / 60, 1)) {
      let end = min(start + window, count)
      guard end > start else { continue }
      let value = seconds[start..<end].reduce(0) { $0 + $1.relative.alpha } / Double(end - start)
      if value > bestAlpha {
        bestAlpha = value
        bestStart = start
      }
    }
    peakAlpha = bestAlpha
    peakAlphaStart = min(Double(bestStart), duration)
    peakAlphaEnd = min(Double(bestStart + window), duration)

    thetaStart = duration * 0.55
    thetaEnd = duration * 0.8
    let thetaBase = mean(0, 0.2) { $0.relative.theta }
    let thetaPeak = mean(0.55, 0.8) { $0.relative.theta }
    thetaRisePercent = Int((thetaPeak / max(thetaBase, 0.001) - 1) * 100)

    averageCalm = mean(0, 1) { $0.calm }
    averageStillness = mean(0, 1) { $0.stillness }

    // Phases, read from the EEG.
    var spans: [PhaseSpan] = []
    var timeInPhase: [MeditationPhase: Double] = [:]
    var episodes = 0
    if let first = seconds.first {
      var spanStart = 0.0
      var current = first.phase
      var previous: MeditationPhase?
      for frame in seconds {
        timeInPhase[frame.phase, default: 0] += 1
        if frame.phase == .wandering, previous != .wandering { episodes += 1 }
        previous = frame.phase
        if frame.phase != current {
          spans.append(PhaseSpan(phase: current, start: spanStart, end: frame.time))
          spanStart = frame.time
          current = frame.phase
        }
      }
      spans.append(PhaseSpan(phase: current, start: spanStart, end: max(duration, spanStart)))
    }
    phases = spans
    self.timeInPhase = timeInPhase
    wanderEpisodes = episodes

    // Body.
    heartRateStart = mean(0, 0.1) { $0.heartRate }
    heartRateEnd = mean(0.9, 1) { $0.heartRate }
    heartRate = stride(from: 0, to: count, by: max(count / 120, 1)).map { seconds[$0].heartRate }

    // Muscle.
    events = sit.events.filter { $0.time <= duration }
    blinks = events.filter { $0.kind == .blink }.count
    jawClenches = events.filter { $0.kind == .jawClench }.count
    let blinkWindow = duration * 0.2
    if blinkWindow >= 20 {
      let blinkTimes = events.filter { $0.kind == .blink }.map(\.time)
      let early = blinkTimes.filter { $0 < blinkWindow }.count
      let late = blinkTimes.filter { $0 >= duration - blinkWindow }.count
      blinksPerMinute = (Double(early) / (blinkWindow / 60), Double(late) / (blinkWindow / 60))
    } else {
      blinksPerMinute = nil
    }

    // Band shares, smoothed over about 2% of the sit either side, sampled ~150 times.
    let step = max(count / 150, 1)
    let half = max(count / 100, 1)
    var times: [Double] = []
    var stacks: [[Double]] = []
    for index in stride(from: 0, to: count, by: step) {
      let window = seconds[max(index - half, 0)..<min(index + half + 1, count)]
      var mean = BandPowers.zero
      for frame in window { mean = mean + frame.relative }
      mean = mean / Double(window.count)
      var running = 0.0
      var boundaries = [0.0]
      for band in EEGBand.allCases {
        running += mean[band]
        boundaries.append(running)
      }
      times.append(seconds[index].time)
      stacks.append(boundaries.map { $0 / max(running, 0.0001) })
    }
    self.times = times
    self.stacks = stacks

    spectrogram = Self.spectrogramImage(seconds)
  }

  /// Indices of `count` per-second samples between shares `from` and `to` of the
  /// sit, never empty while there is at least one sample.
  private static func indices(from: Double, to: Double, count: Int) -> Range<Int> {
    guard count > 0 else { return 0..<0 }
    let lower = min(max(Int(Double(count) * from), 0), count - 1)
    let upper = min(max(Int((Double(count) * to).rounded(.up)), lower + 1), count)
    return lower..<upper
  }

  // MARK: Spectrogram

  /// Rows in the spectrogram image, on a log-frequency axis from 1 to 44 Hz so the
  /// slow bands get room.
  static let spectrogramRows = 96
  static let topHertz: Double = 44

  /// Where a frequency sits on the spectrogram, 0 at the bottom (1 Hz), 1 at the
  /// top (44 Hz).
  static func logPosition(of hertz: Double) -> Double {
    log(max(hertz, 1)) / log(topHertz)
  }

  /// A 1–44 Hz power spectrum (linear, unnormalised) for a frame, built from its
  /// absolute band powers over a 1/f floor.
  private static func spectrum(of frame: EEGFrame, bins: Int) -> [Double] {
    (0..<bins).map { bin in
      let hz = Double(bin) + 1
      var power = 0.6 / hz
      for band in EEGBand.allCases {
        let range = band.hertz
        let centre = (range.lowerBound + range.upperBound) / 2
        let width = (range.upperBound - range.lowerBound) / 2
        let distance = (hz - centre) / width
        power += pow(10, frame.absolute[band]) * exp(-distance * distance * 1.6) / width
      }
      return power
    }
  }

  /// Time × 1–44 Hz heatmap. Log power, tilted by frequency to undo the natural 1/f
  /// fall-off, so every band is readable on one scale.
  private static func spectrogramImage(_ seconds: [EEGFrame]) -> CGImage? {
    let bins = Int(topHertz)
    let rows = spectrogramRows
    let columns = seconds.count
    guard columns > 0 else { return nil }
    // Each row's frequency, sampled between the 1 Hz bins.
    let rowHertz = (0..<rows).map { exp(log(topHertz) * (Double($0) + 0.5) / Double(rows)) }
    var values: [Double] = []
    values.reserveCapacity(columns * rows)
    for frame in seconds {
      let spectrum = spectrum(of: frame, bins: bins)
      for hertz in rowHertz {
        let position = min(max(hertz - 1, 0), Double(bins - 1))
        let lower = min(Int(position), bins - 2)
        let mix = position - Double(lower)
        let power = spectrum[lower] + (spectrum[lower + 1] - spectrum[lower]) * mix
        let value = log10(max(power * hertz, 0.0001))
        values.append(value.isFinite ? value : -4)
      }
    }
    let sorted = values.sorted()
    let low = sorted[sorted.count * 3 / 100]
    let high = sorted[min(sorted.count * 995 / 1000, sorted.count - 1)]

    let environment = EnvironmentValues()
    let ramp = [Color.moonCream, .softLilac, .lavenderMist, .irisDusk, .deepPlum].map { $0.resolve(in: environment) }
    func colour(_ unit: Double) -> (UInt8, UInt8, UInt8) {
      let position = min(max(unit, 0), 1) * Double(ramp.count - 1)
      let index = min(Int(position), ramp.count - 2)
      let mix = Float(position - Double(index))
      let a = ramp[index]
      let b = ramp[index + 1]
      func channel(_ x: Float, _ y: Float) -> UInt8 { UInt8(min(max((x + (y - x) * mix) * 255, 0), 255)) }
      return (channel(a.red, b.red), channel(a.green, b.green), channel(a.blue, b.blue))
    }

    var pixels = [UInt8](repeating: 255, count: columns * rows * 4)
    for column in 0..<columns {
      for row in 0..<rows {
        let unit = (values[column * rows + row] - low) / max(high - low, 0.0001)
        let (red, green, blue) = colour(unit)
        // Low frequencies at the bottom.
        let offset = ((rows - 1 - row) * columns + column) * 4
        pixels[offset] = red
        pixels[offset + 1] = green
        pixels[offset + 2] = blue
      }
    }
    guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
    return CGImage(
      width: columns,
      height: rows,
      bitsPerComponent: 8,
      bitsPerPixel: 32,
      bytesPerRow: columns * 4,
      space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
      provider: provider,
      decode: nil,
      shouldInterpolate: true,
      intent: .defaultIntent
    )
  }
}

// MARK: - Describing time

extension WaveformSummary {
  /// Minutes read better than clock times once the sit is long enough for them.
  private var speaksInMinutes: Bool { duration >= 240 }

  /// A stretch of the sit as a fact: "min 3–6" or "0:12–0:24".
  func factLabel(from start: Double, to end: Double) -> String {
    speaksInMinutes
      ? "min \(Int(start / 60))–\(Int((end / 60).rounded()))"
      : "\(waveformClock(start))–\(waveformClock(end))"
  }

  /// The same stretch in a sentence: "from minute 3 to 6" or "from 0:12 to 0:24".
  func phrase(from start: Double, to end: Double) -> String {
    speaksInMinutes
      ? "from minute \(Int(start / 60)) to \(Int((end / 60).rounded()))"
      : "from \(waveformClock(start)) to \(waveformClock(end))"
  }

  /// A length of time in words: "2 minutes", "8 seconds".
  func span(_ seconds: Double) -> String {
    if seconds >= 90 {
      let minutes = Int((seconds / 60).rounded())
      return "\(minutes) minutes"
    }
    if seconds >= 60 { return "minute" }
    let whole = max(Int(seconds.rounded()), 1)
    return whole == 1 ? "second" : "\(whole) seconds"
  }

  /// The sit's length for an eyebrow: "10 minutes", "40 seconds", "2:30".
  var durationLabel: String {
    let whole = Int(duration.rounded())
    if whole < 60 { return "\(whole) seconds" }
    if whole % 60 == 0 { return whole == 60 ? "1 minute" : "\(whole / 60) minutes" }
    return waveformClock(duration)
  }

  /// Three ticks under a time chart: start, middle, end.
  var axisLabels: (start: String, middle: String, end: String) {
    guard duration >= 120 else {
      return ("0", waveformClock(duration / 2), waveformClock(duration))
    }
    func minutes(_ seconds: Double) -> String {
      let value = seconds / 60
      return value.rounded() == value ? "\(Int(value))" : String(format: "%.1f", value)
    }
    return ("0", "\(minutes(duration / 2)) min", minutes(duration))
  }
}
#endif
