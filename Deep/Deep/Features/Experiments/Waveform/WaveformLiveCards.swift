#if EXPERIMENTS
import SwiftUI

// Waveform's Live screen: the raw traces, where the sitter is, the five rhythms and
// electrode fit, all read off the sit as it happens.

private extension HorseshoeFit {
  var tint: Color {
    switch self {
    case .good: EEGBand.alpha.tint
    case .ok: EEGBand.gamma.tint
    case .bad: .duskRose
    }
  }
}

private extension EEGArtifactKind {
  /// A blink floods delta, a clench floods gamma, so each wears that band.
  var tint: Color {
    switch self {
    case .blink: EEGBand.delta.tint
    case .jawClench: EEGBand.gamma.tint
    }
  }
}

private extension EEGBand {
  var symbol: String {
    switch self {
    case .delta: "δ"
    case .theta: "θ"
    case .alpha: "α"
    case .beta: "β"
    case .gamma: "γ"
    }
  }
}

private extension EEGFrame {
  /// One sensor's fit; a frame missing a channel reads as no contact.
  func fit(_ channel: MuseChannel) -> HorseshoeFit {
    fit.indices.contains(channel.rawValue) ? fit[channel.rawValue] : .bad
  }
}

struct WaveformLiveContent: View {
  let sit: LiveSit

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      WaveformHeader(eyebrow: "Live · Muse 2 · 4 sensors · 256 Hz", title: "Your brain, right now")
      RawSignalCard(sit: sit)
      LiveStateCard(sit: sit)
      LiveBandCard(sit: sit)
      SensorFitCard(sit: sit)
    }
  }
}

// MARK: - Raw EEG

/// Four scrolling raw traces, one per electrode, newest on the right.
private struct RawSignalCard: View {
  let sit: LiveSit

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      WaveformCardTitle(eyebrow: "Raw EEG · microvolts", title: "Four sensors")

      // One timeline for all four rows, so the tail is copied once a frame.
      TimelineView(.animation) { timeline in
        let now = timeline.date.timeIntervalSinceReferenceDate
        let trace = RawTrace(tail: sit.raw, now: now)
        let artifacts = sit.recentArtifacts
        let frame = sit.frame(at: timeline.date)
        VStack(spacing: 12) {
          ForEach(MuseChannel.allCases) { channel in
            RawTraceRow(
              channel: channel,
              trace: trace,
              artifacts: artifacts,
              fit: frame?.fit(channel)
            )
          }
        }
      }

      HStack {
        Text("4 seconds ago")
        Spacer()
        Text("±220 µV per row")
        Spacer()
        Text("now")
      }
      .font(DeepType.micro)
      .foregroundStyle(.driftGrey)

      WaveformExplainer("Tall slow bumps on the forehead sensors are blinks. Fuzzy bursts, strongest by the ears, are your jaw. Both are muscle, not mind.")
    }
    .padding(20)
    .frostedCard()
  }
}

/// The raw tail placed on screen: each sample's x as a share of the window (0 four
/// seconds ago, 1 now) and each channel's mean over what is visible.
private struct RawTrace {
  static let window = RawEEGTail.seconds

  /// Wall time at the right edge.
  let now: Double
  let samples: [SIMD4<Float>]
  /// Share of the window of the first sample; each later one is `step` further.
  let start: Double
  let step: Double
  /// Per channel, the mean of the visible samples: real LibMuse raw EEG rides on a
  /// DC offset (~800 µV) that would push the trace off its row.
  let means: SIMD4<Float>

  init(tail: RawEEGTail, now: Double) {
    self.now = now
    let samples = tail.samples
    let step = 1 / (RawEEGTail.sampleRate * Self.window)
    guard let newestWall = tail.newestWall, !samples.isEmpty else {
      self.samples = []
      self.start = 0
      self.step = step
      means = .zero
      return
    }
    // Sample i of n arrived at newestWall - (n - 1 - i) / rate.
    let newest = 1 - (now - newestWall) / Self.window
    let start = newest - Double(samples.count - 1) * step
    self.samples = samples
    self.start = start
    self.step = step

    let firstVisible = max(Int((-start / step).rounded(.up)), 0)
    var sum = SIMD4<Float>.zero
    var count = SIMD4<Float>.zero
    if firstVisible < samples.count {
      for sample in samples[firstVisible...] {
        let valid = sample .== sample
        sum += sample.replacing(with: 0, where: .!valid)
        count += SIMD4<Float>(repeating: 1).replacing(with: 0, where: .!valid)
      }
    }
    means = sum / count.replacing(with: 1, where: count .== 0)
  }

  /// The stroked trace for one channel, NaN gaps breaking it into pieces.
  func path(channel: Int, in size: CGSize, fullScale: Double) -> Path {
    var path = Path()
    let mid = size.height / 2
    let scale = mid / fullScale
    let mean = means[channel]
    var penDown = false
    for (index, sample) in samples.enumerated() {
      let x = (start + Double(index) * step) * size.width
      // Skip what has scrolled off, keeping a few points past the edge so the line
      // enters the row cleanly.
      if x < -2 { continue }
      let value = sample[channel]
      guard !value.isNaN else {
        penDown = false
        continue
      }
      let y = mid - min(max(Double(value - mean) * scale, -mid), mid)
      let point = CGPoint(x: x, y: y)
      if penDown { path.addLine(to: point) } else { path.move(to: point) }
      penDown = true
    }
    return path
  }
}

private struct RawTraceRow: View {
  let channel: MuseChannel
  let trace: RawTrace
  let artifacts: [(kind: EEGArtifactKind, wall: Double)]
  let fit: HorseshoeFit?

  /// Half the row's height, in µV.
  static let fullScale: Double = 220

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(channel.name)
          .font(DeepType.micro.weight(.semibold))
          .tracking(.microTracking)
          .foregroundStyle(.deepPlum)
        Text(channel.place)
          .font(DeepType.micro)
          .foregroundStyle(.driftGrey)
          .frame(maxWidth: .infinity, alignment: .leading)
        if let fit {
          WaveformLegendChip(color: fit.tint, label: fit.label)
        }
      }

      Canvas { context, size in
        context.clip(to: Path(CGRect(origin: .zero, size: size)))
        drawArtifacts(context, size: size)
        let ink: Color = fit == .bad ? .duskRose : .deepPlum
        context.stroke(
          trace.path(channel: channel.rawValue, in: size, fullScale: Self.fullScale),
          with: .color(ink.opacity(0.78)),
          style: StrokeStyle(lineWidth: 1, lineJoin: .round)
        )
      }
      .frame(height: 58)
    }
  }

  /// A soft wash where an artifact hits, and a small label on the sensors it shows
  /// on most (forehead for blinks, ears for clenches).
  private func drawArtifacts(_ context: GraphicsContext, size: CGSize) {
    for artifact in artifacts {
      if artifact.kind == .blink, !channel.isFrontal { continue }
      let span = artifact.kind == .blink ? 0.34 : 0.9
      let x0 = xOf(artifact.wall, size: size)
      let x1 = xOf(artifact.wall + span, size: size)
      guard x1 > 0, x0 < size.width else { continue }
      let wash = CGRect(x: x0, y: 0, width: x1 - x0, height: size.height)
      context.fill(Path(roundedRect: wash, cornerRadius: 6), with: .color(artifact.kind.tint.opacity(0.16)))

      let labelled = artifact.kind == .blink ? channel == .af7 || channel == .af8 : !channel.isFrontal
      guard labelled else { continue }
      let label = context.resolve(
        Text(artifact.kind == .blink ? "blink" : "jaw")
          .font(DeepType.micro)
          .foregroundStyle(.deepPlum.opacity(0.8))
      )
      let labelSize = label.measure(in: size)
      let chip = CGRect(
        x: min(max(x0, 0), size.width - labelSize.width - 10),
        y: size.height - labelSize.height - 2,
        width: labelSize.width + 10,
        height: labelSize.height + 2
      )
      context.fill(Path(roundedRect: chip, cornerRadius: chip.height / 2), with: .color(.white.opacity(0.85)))
      context.draw(label, at: CGPoint(x: chip.midX, y: chip.midY), anchor: .center)
    }
  }

  /// A wall time's x on the row: the window ends at the timeline's "now".
  private func xOf(_ wall: Double, size: CGSize) -> CGFloat {
    (1 - (trace.now - wall) / RawTrace.window) * size.width
  }
}

// MARK: - State

/// Where the sitter is: elapsed time in a halo, the phase, the body.
private struct LiveStateCard: View {
  let sit: LiveSit

  var body: some View {
    // Observed once a second; the frame and progress are read alongside it.
    let seconds = sit.wholeSeconds
    let frame = sit.frame(at: .now)
    HStack(spacing: 16) {
      ZStack {
        CompassionRing(
          segments: [RingSegment(share: max(sit.progress, 0.001), colors: [.lavenderMist, .irisDusk])],
          lineWidth: 8,
          gap: 0
        )
        VStack(spacing: 0) {
          Text(waveformClock(Double(seconds)))
            .font(DeepType.counter)
            .foregroundStyle(.deepPlum)
            .monospacedDigit()
          Text("of \(waveformClock(sit.length))")
            .font(DeepType.micro)
            .foregroundStyle(.driftGrey)
        }
      }
      .frame(width: 96, height: 96)

      VStack(alignment: .leading, spacing: 5) {
        Text("Phase, from EEG".uppercased())
          .font(DeepType.micro)
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
        Text(frame?.phase.label ?? MeditationPhase.settling.label)
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
          .contentTransition(.opacity)
          .animation(.exhale, value: frame?.phase)
        if let frame {
          WaveformFact(value: "\(Int(frame.heartRate.rounded())) bpm", label: "heart rate, from PPG")
          WaveformFact(value: "\(Int((frame.stillness * 100).rounded()))%", label: "still, from motion")
          WaveformFact(value: String(format: "%.2f", frame.calm), label: "DEEP's calm index (from α/β)")
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(20)
    .frostedCard()
  }
}

// MARK: - Rhythms

/// Relative δ θ α β γ power, the share each rhythm holds right now.
private struct LiveBandCard: View {
  let sit: LiveSit

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      WaveformCardTitle(eyebrow: "Relative band power · all sensors", title: "Rhythms")

      TimelineView(.animation) { timeline in
        let relative = sit.frame(at: timeline.date)?.relative ?? .zero
        VStack(spacing: 11) {
          ForEach(EEGBand.allCases) { band in
            BandRow(band: band, share: relative[band])
          }
        }
      }

      WaveformExplainer("Each bar is that rhythm's share of all brain activity, so together they make 100%. As you settle, alpha and theta usually grow and beta, the busy-mind rhythm, shrinks.")
    }
    .padding(20)
    .frostedCard()
  }
}

private struct BandRow: View {
  let band: EEGBand
  let share: Double

  var body: some View {
    HStack(spacing: 12) {
      Text(band.symbol)
        .font(DeepType.sectionTitle)
        .foregroundStyle(band.tint)
        .frame(width: 18)

      VStack(alignment: .leading, spacing: 5) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(band.name)
            .font(DeepType.caption.weight(.semibold))
            .foregroundStyle(.deepPlum)
          Text(waveformHertzLabel(band))
            .font(DeepType.micro)
            .foregroundStyle(.driftGrey)
            .frame(maxWidth: .infinity, alignment: .leading)
          Text("\(Int((share * 100).rounded()))%")
            .font(DeepType.caption.weight(.semibold))
            .foregroundStyle(.deepPlum)
            .monospacedDigit()
        }
        GeometryReader { proxy in
          ZStack(alignment: .leading) {
            Capsule().fill(.lavenderMist.opacity(0.16))
            Capsule()
              .fill(band.tint)
              .frame(width: max(proxy.size.width * min(max(share, 0), 1), 6))
          }
        }
        .frame(height: 6)
      }
    }
  }
}

// MARK: - Electrode fit

/// Top view of the head with the four sensors coloured by fit.
private struct SensorFitCard: View {
  let sit: LiveSit

  var body: some View {
    _ = sit.wholeSeconds
    let frame = sit.frame(at: .now)
    let fit = MuseChannel.allCases.map { frame?.fit($0) ?? .bad }
    let good = fit.filter { $0 == .good }.count
    return HStack(spacing: 16) {
      HeadDiagram(fit: fit)
        .frame(width: 112, height: 124)

      VStack(alignment: .leading, spacing: 5) {
        Text("Electrode fit".uppercased())
          .font(DeepType.micro)
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
        Text("Contact")
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
        WaveformFact(value: "\(good) of 4", label: "sensors reading cleanly")
        FlowLayout(spacing: 10, runSpacing: 4) {
          WaveformLegendChip(color: HorseshoeFit.good.tint, label: "Good")
          WaveformLegendChip(color: HorseshoeFit.ok.tint, label: "OK")
          WaveformLegendChip(color: HorseshoeFit.bad.tint, label: "No contact")
        }
        .padding(.top, 2)
        if good < 4 {
          WaveformExplainer("Sensors settle as skin warms. Tuck hair away from the ear sensors if a dot stays gold.")
            .padding(.top, 2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(20)
    .frostedCard()
    .animation(.exhale, value: good)
  }
}

private struct HeadDiagram: View {
  /// TP9 · AF7 · AF8 · TP10.
  let fit: [HorseshoeFit]

  var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      let centre = CGPoint(x: size.width / 2, y: size.height / 2 + 4)
      let radius = min(size.width, size.height - 8) / 2 - 8
      ZStack {
        Canvas { context, _ in
          // Ears.
          for side in [-1.0, 1.0] {
            let ear = CGRect(x: centre.x + side * radius - 5, y: centre.y - 12, width: 10, height: 24)
            context.fill(Path(ellipseIn: ear), with: .color(.lavenderMist.opacity(0.35)))
          }
          // Nose, pointing up.
          var nose = Path()
          nose.move(to: CGPoint(x: centre.x - 8, y: centre.y - radius + 2))
          nose.addLine(to: CGPoint(x: centre.x, y: centre.y - radius - 9))
          nose.addLine(to: CGPoint(x: centre.x + 8, y: centre.y - radius + 2))
          nose.closeSubpath()
          context.fill(nose, with: .color(.lavenderMist.opacity(0.35)))
          // Scalp.
          let head = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
          context.fill(head, with: .color(.white.opacity(0.6)))
          context.stroke(head, with: .color(.lavenderMist.opacity(0.7)), lineWidth: 1.5)
        }

        ForEach(MuseChannel.allCases) { channel in
          let point = position(of: channel, centre: centre, radius: radius)
          let tint = fit[channel.rawValue].tint
          ZStack {
            Circle().fill(tint.opacity(0.35)).frame(width: 20, height: 20).blur(radius: 3)
            Circle().fill(tint).frame(width: 11, height: 11)
          }
          .position(point)
          Text(channel.name)
            .font(DeepType.micro)
            .foregroundStyle(.driftGrey)
            .fixedSize()
            .position(x: point.x + (channel.isFrontal ? 0 : (channel == .tp9 ? 10 : -10)), y: point.y + 15)
        }
      }
    }
    .accessibilityElement()
    .accessibilityLabel("Sensor fit: " + MuseChannel.allCases.map { "\($0.name) \(fit[$0.rawValue].label)" }.joined(separator: ", "))
  }

  /// Angles from the nose, clockwise: AF7/AF8 on the forehead, TP9/TP10 just
  /// behind the ears.
  private func position(of channel: MuseChannel, centre: CGPoint, radius: CGFloat) -> CGPoint {
    let (degrees, reach): (Double, Double) = switch channel {
    case .af7: (-38, 0.78)
    case .af8: (38, 0.78)
    case .tp9: (-112, 0.86)
    case .tp10: (112, 0.86)
    }
    let angle = degrees * .pi / 180
    let distance = Double(radius) * reach
    return CGPoint(
      x: Double(centre.x) + distance * sin(angle),
      y: Double(centre.y) - distance * cos(angle)
    )
  }
}

#Preview("Live cards") {
  ScrollView {
    WaveformLiveContent(sit: .replaying(.regular, length: 180, upTo: 30))
      .padding(.horizontal, .edge)
  }
  .background(Color.moonCream)
}
#endif
