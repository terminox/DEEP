#if EXPERIMENTS
import SwiftUI

// Waveform's After screen: the whole sit read back as the short version, a
// band-power history, a spectrogram, phases, the body and the muscle artifacts.

private extension MeditationPhase {
  var tint: Color {
    switch self {
    // Relaxing wears alpha's green and wandering beta's rose, the rhythms that
    // define them.
    case .settling: .lavenderMist
    case .drifting: EEGBand.alpha.tint
    case .wandering: EEGBand.beta.tint
    case .deep: .irisDusk
    case .returning: .peachCloud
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

/// Coloured spans along a capsule track: which phase the sitter was in.
private func drawPhaseRibbon(_ context: GraphicsContext, in rect: CGRect, summary: WaveformSummary) {
  let duration = max(summary.duration, 0.1)
  for span in summary.phases {
    let x0 = rect.minX + rect.width * span.start / duration
    let x1 = rect.minX + rect.width * span.end / duration
    let piece = CGRect(x: x0 + 0.75, y: rect.minY, width: max(x1 - x0 - 1.5, 1.5), height: rect.height)
    context.fill(Path(roundedRect: piece, cornerRadius: rect.height / 2), with: .color(span.phase.tint))
  }
}

struct WaveformAfterContent: View {
  let summary: WaveformSummary

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      WaveformHeader(eyebrow: eyebrow, title: "What your brain did")
      SummaryCard(summary: summary)
      BandHistoryCard(summary: summary)
      SpectrogramCard(summary: summary)
      PhasesCard(summary: summary)
      BodyCard(summary: summary)
      MuscleCard(summary: summary)
      HonestNoteCard()
    }
  }

  private var eyebrow: String {
    summary.isComplete
      ? "After · \(Int((summary.length / 60).rounded()))-minute sit · Muse 2"
      : "After · ended at \(waveformClock(summary.duration)) · Muse 2"
  }
}

// MARK: - The short version

private struct SummaryCard: View {
  let summary: WaveformSummary

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 16) {
        ZStack {
          CompassionRing(
            segments: [RingSegment(share: min(max(summary.averageCalm, 0.001), 1), colors: [EEGBand.alpha.tint, .irisDusk])],
            lineWidth: 8,
            gap: 0
          )
          VStack(spacing: 0) {
            Text(String(format: "%.2f", summary.averageCalm))
              .font(DeepType.counter)
              .foregroundStyle(.deepPlum)
              .monospacedDigit()
            Text("calm index")
              .font(DeepType.micro)
              .foregroundStyle(.driftGrey)
          }
        }
        .frame(width: 96, height: 96)

        VStack(alignment: .leading, spacing: 5) {
          Text("The short version".uppercased())
            .font(DeepType.micro)
            .tracking(.microTracking)
            .foregroundStyle(.driftGrey)
          Text("Alpha rose \(summary.alphaRisePercent)%")
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
          WaveformFact(value: summary.factLabel(from: summary.peakAlphaStart, to: summary.peakAlphaEnd), label: "peak alpha")
          WaveformFact(value: String(format: "%.2f", summary.averageCalm), label: "average DEEP's calm index (from α/β)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      VStack(alignment: .leading, spacing: 10) {
        Text("Compared with your first \(summary.span(summary.duration * 0.2)), alpha was \(summary.alphaRisePercent)% higher \(summary.phrase(from: summary.peakAlphaStart, to: summary.peakAlphaEnd)), a pattern linked with relaxed, wakeful attention.")
        Text(thetaSentence)
        if let wanderSentence {
          Text(wanderSentence)
        }
      }
      .font(DeepType.body)
      .foregroundStyle(.deepPlum)
      .lineSpacing(3)
      .fixedSize(horizontal: false, vertical: true)
    }
    .padding(20)
    .frostedCard()
  }

  private var thetaSentence: String {
    let rise = summary.thetaRisePercent
    if rise >= 15 {
      return "Theta rose \(rise)% \(summary.phrase(from: summary.thetaStart, to: summary.thetaEnd)), a slower rhythm often seen as attention turns inward in deeper meditation."
    }
    return "Theta stayed close to where it started (\(rise >= 0 ? "+" : "")\(rise)%), so this sit stayed light and awake rather than deeply absorbed."
  }

  private var wanderSentence: String? {
    switch summary.wanderEpisodes {
    case 0: nil
    case 1: "Your mind wandered once. Beta, the busy-mind rhythm, climbed while it did, then eased as you came back."
    default: "Your mind wandered \(summary.wanderEpisodes) times. Each time beta, the busy-mind rhythm, climbed, then eased as you came back."
    }
  }
}

// MARK: - Rhythms over time

/// Stacked relative band power across the whole sit, with phases beneath.
private struct BandHistoryCard: View {
  let summary: WaveformSummary

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      WaveformCardTitle(eyebrow: "Relative band power · \(summary.durationLabel)", title: "Rhythms over time")

      Canvas { context, size in
        let top: CGFloat = 22
        let ribbonHeight: CGFloat = 8
        let plot = CGRect(x: 0, y: top, width: size.width, height: size.height - top - ribbonHeight - 8)
        let duration = max(summary.duration, 0.1)
        let xOf = { (time: Double) in plot.minX + plot.width * min(time / duration, 1) }

        // Stacked bands, delta at the floor. A lone sample spans the whole plot.
        let times = summary.times.count == 1 ? [0, duration] : summary.times
        let stacks = summary.stacks.count == 1 ? summary.stacks + summary.stacks : summary.stacks
        if times.count >= 2 {
          for band in EEGBand.allCases {
            let lower = band.rawValue
            var area = Path()
            for (index, time) in times.enumerated() {
              let point = CGPoint(x: xOf(time), y: plot.maxY - plot.height * stacks[index][lower + 1])
              if index == 0 { area.move(to: point) } else { area.addLine(to: point) }
            }
            for (index, time) in times.enumerated().reversed() {
              area.addLine(to: CGPoint(x: xOf(time), y: plot.maxY - plot.height * stacks[index][lower]))
            }
            area.closeSubpath()
            context.fill(area, with: .color(band.tint.opacity(0.88)))
          }
        }

        // The strongest alpha stretch, bracketed above the plot.
        let x0 = xOf(summary.peakAlphaStart)
        let x1 = xOf(summary.peakAlphaEnd)
        context.fill(
          Path(roundedRect: CGRect(x: x0, y: top - 6, width: max(x1 - x0, 3), height: 3), cornerRadius: 1.5),
          with: .color(EEGBand.alpha.tint)
        )
        let label = context.resolve(
          Text("α peak +\(summary.alphaRisePercent)%")
            .font(DeepType.micro.weight(.semibold))
            .foregroundStyle(.deepPlum)
        )
        let width = label.measure(in: size).width
        context.draw(label, at: CGPoint(x: min(max((x0 + x1) / 2, width / 2), size.width - width / 2), y: 4), anchor: .center)

        drawPhaseRibbon(
          context,
          in: CGRect(x: plot.minX, y: plot.maxY + 8, width: plot.width, height: ribbonHeight),
          summary: summary
        )
      }
      .frame(height: 178)
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

      TimeAxis(summary: summary)

      FlowLayout(spacing: 12, runSpacing: 6) {
        ForEach(EEGBand.allCases) { band in
          WaveformLegendChip(color: band.tint, label: "\(band.symbol) \(band.name)")
        }
      }

      PhaseLegend(summary: summary)

      WaveformExplainer("Each colour's height is that rhythm's share of the whole. Watch the green alpha layer thicken as you settle and the rose beta layer swell when your mind wanders.")
    }
    .padding(20)
    .frostedCard()
  }
}

/// Start, middle and end of the sit under a time chart.
private struct TimeAxis: View {
  let summary: WaveformSummary

  var body: some View {
    let labels = summary.axisLabels
    HStack {
      Text(labels.start)
      Spacer()
      Text(labels.middle)
      Spacer()
      Text(labels.end)
    }
    .font(DeepType.micro)
    .foregroundStyle(.driftGrey)
  }
}

private struct PhaseLegend: View {
  let summary: WaveformSummary

  var body: some View {
    let present = Set(summary.phases.map(\.phase))
    FlowLayout(spacing: 12, runSpacing: 6) {
      ForEach(MeditationPhase.allCases.filter { present.contains($0) }) { phase in
        WaveformLegendChip(color: phase.tint, label: phase.label)
      }
    }
  }
}

// MARK: - Frequencies

/// Time × frequency heatmap: where in the spectrum the power sat, moment by moment.
private struct SpectrogramCard: View {
  let summary: WaveformSummary

  private let height: CGFloat = 150
  private let gutter: CGFloat = 22

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      WaveformCardTitle(eyebrow: "Spectrogram · 1–44 Hz", title: "Frequencies")

      HStack(alignment: .top, spacing: 6) {
        // Band symbols at each band's centre, low at the bottom.
        ZStack(alignment: .topLeading) {
          ForEach(EEGBand.allCases) { band in
            let centre = (band.hertz.lowerBound * band.hertz.upperBound).squareRoot()
            Text(band.symbol)
              .font(DeepType.caption.weight(.semibold))
              .foregroundStyle(band.tint)
              .position(x: gutter / 2, y: yOf(hertz: centre))
          }
        }
        .frame(width: gutter, height: height)

        VStack(spacing: 8) {
          ZStack {
            if let image = summary.spectrogram {
              Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
            }
          }
          .frame(height: height)
          .frame(maxWidth: .infinity)
          .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

          Canvas { context, size in
            drawPhaseRibbon(context, in: CGRect(origin: .zero, size: size), summary: summary)
          }
          .frame(height: 8)

          TimeAxis(summary: summary)
        }

        // Band edges in Hz.
        ZStack(alignment: .topLeading) {
          ForEach([4.0, 8.0, 13.0, 30.0], id: \.self) { hertz in
            Text("\(Int(hertz))")
              .font(DeepType.micro)
              .foregroundStyle(.driftGrey)
              .monospacedDigit()
              .position(x: 10, y: yOf(hertz: hertz))
          }
        }
        .frame(width: 20, height: height)
      }

      WaveformExplainer("Time runs left to right, frequency bottom to top on a log scale, darker is more power (tilted to undo the natural fall-off at higher frequencies). Look for the alpha band, 8 to 13 Hz, darkening as you settle. Thin vertical streaks up high are jaw clenches.")
    }
    .padding(20)
    .frostedCard()
  }

  private func yOf(hertz: Double) -> CGFloat {
    height * (1 - WaveformSummary.logPosition(of: hertz))
  }
}

// MARK: - Phases

/// Time in each phase, as a halo of shares.
private struct PhasesCard: View {
  let summary: WaveformSummary

  var body: some View {
    let phases = MeditationPhase.allCases.filter { (summary.timeInPhase[$0] ?? 0) > 0 }
    let total = max(summary.timeInPhase.values.reduce(0, +), 1)
    HStack(alignment: .top, spacing: 16) {
      ZStack {
        CompassionRing(
          segments: phases.map { RingSegment(share: (summary.timeInPhase[$0] ?? 0) / total, colors: [$0.tint, $0.tint]) },
          lineWidth: 10
        )
        VStack(spacing: 0) {
          Text("\(summary.wanderEpisodes)")
            .font(DeepType.counter)
            .foregroundStyle(.deepPlum)
            .monospacedDigit()
          Text(summary.wanderEpisodes == 1 ? "wander" : "wanders")
            .font(DeepType.micro)
            .foregroundStyle(.driftGrey)
        }
      }
      .frame(width: 96, height: 96)

      VStack(alignment: .leading, spacing: 5) {
        Text("Time in each phase".uppercased())
          .font(DeepType.micro)
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
        Text("Phases")
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
        ForEach(phases) { phase in
          WaveformFact(value: waveformClock(summary.timeInPhase[phase] ?? 0), label: phase.label.lowercased(), dot: phase.tint)
        }
        WaveformExplainer("Read from your EEG, not the clock: deep calm is high alpha with rising theta, wandering is when beta takes over.")
          .padding(.top, 4)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(20)
    .frostedCard()
  }
}

// MARK: - Body

/// Heart rate from PPG and stillness from the accelerometer.
private struct BodyCard: View {
  let summary: WaveformSummary

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 5) {
        WaveformCardTitle(eyebrow: "Heart and stillness · PPG + motion", title: "Your body")
        WaveformFact(
          value: "\(Int(summary.heartRateStart.rounded())) → \(Int(summary.heartRateEnd.rounded())) bpm",
          label: "heart rate, start to end"
        )
        WaveformFact(value: "\(Int((summary.averageStillness * 100).rounded()))%", label: "still on average")
      }

      Canvas { context, size in
        let values = summary.heartRate
        guard let low = values.min(), let high = values.max(), values.count > 1 else { return }
        let span = max(high - low, 1)
        var line = Path()
        for (index, value) in values.enumerated() {
          let point = CGPoint(
            x: size.width * Double(index) / Double(values.count - 1),
            y: 4 + (size.height - 8) * (1 - (value - low) / span)
          )
          if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
        }
        var fill = line
        fill.addLine(to: CGPoint(x: size.width, y: size.height))
        fill.addLine(to: CGPoint(x: 0, y: size.height))
        fill.closeSubpath()
        context.fill(fill, with: .linearGradient(
          Gradient(colors: [Color.blushPowder.opacity(0.55), Color.blushPowder.opacity(0)]),
          startPoint: .zero,
          endPoint: CGPoint(x: 0, y: size.height)
        ))
        context.stroke(line, with: .color(.duskRose.opacity(0.7)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
      }
      .frame(height: 48)

      TimeAxis(summary: summary)

      WaveformExplainer("A slowing heart and a stiller body usually travel with the brain settling. Bumps line up with the moments your mind wandered.")
    }
    .padding(20)
    .frostedCard()
  }
}

// MARK: - Muscle

/// Blinks and clenches: real signals, but from muscle, not the brain.
private struct MuscleCard: View {
  let summary: WaveformSummary

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 5) {
        WaveformCardTitle(eyebrow: "Artifacts · eyes and jaw", title: "Muscle, not mind")
        WaveformFact(value: "\(summary.blinks)", label: summary.blinks == 1 ? "blink" : "blinks", dot: EEGArtifactKind.blink.tint)
        if let rate = summary.blinksPerMinute {
          WaveformFact(
            value: "\(formatRate(rate.start)) → \(formatRate(rate.end))",
            label: "blinks a minute, start to end"
          )
        }
        if summary.jawClenches > 0 {
          WaveformFact(
            value: "\(summary.jawClenches)",
            label: summary.jawClenches == 1 ? "jaw clench" : "jaw clenches",
            dot: EEGArtifactKind.jawClench.tint
          )
        }
      }

      Canvas { context, size in
        let duration = max(summary.duration, 0.1)
        for event in summary.events {
          let x: CGFloat = size.width * min(event.time / duration, 1)
          switch event.kind {
          case .blink:
            context.fill(
              Path(ellipseIn: CGRect(x: x - 2, y: size.height * 0.3 - 2, width: 4, height: 4)),
              with: .color(EEGArtifactKind.blink.tint.opacity(0.75))
            )
          case .jawClench:
            context.fill(
              Path(ellipseIn: CGRect(x: x - 4, y: size.height * 0.75 - 4, width: 8, height: 8)),
              with: .color(EEGArtifactKind.jawClench.tint)
            )
          }
        }
      }
      .frame(height: 26)

      TimeAxis(summary: summary)

      WaveformExplainer("The headband hears your eyelids and jaw far louder than your brain. A blink swells delta and a clench swells gamma and beta for a moment, so a spike right after one is muscle, not mind. Fewer as the sit goes on is your body settling too.")
    }
    .padding(20)
    .frostedCard()
  }

  private func formatRate(_ value: Double) -> String {
    value.rounded() == value ? "\(Int(value))" : String(format: "%.1f", value)
  }
}

// MARK: - Honest note

private struct HonestNoteCard: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      WaveformCardTitle(eyebrow: "What this is, and isn't", title: "An honest note")
      WaveformExplainer("Muse 2 is a consumer headband with four dry sensors, two on the forehead and two behind the ears. It reads broad rhythms well, fine detail poorly, and can't see deeper parts of the brain.")
      WaveformExplainer("These numbers describe this one sit, not your health or how good you are at meditating. DEEP's calm index is our own measure from alpha and beta, not Muse's score. This is not a medical device and it doesn't diagnose anything.")
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .frostedCard()
  }
}

#Preview("After cards") {
  ScrollView {
    WaveformAfterContent(summary: WaveformSummary(.replaying(.regular, length: 300)))
      .padding(.horizontal, .edge)
  }
  .background(Color.moonCream)
}
#endif
