#if EXPERIMENTS
import SwiftUI

// Waveform: the real data, explained by the science. Live shows what the headband
// actually streams (raw µV traces per sensor, electrode fit, relative band power,
// PPG heart rate); After reads the whole sit back as a band-power history, a
// spectrogram and a plain-language summary. Calm and precise, pale DEEP atmosphere
// and frosted cards, never a hospital monitor.
// Origin: the EEG art prototype's variant A, "Scientific Waveform".

struct WaveformArtView: View {
  let sit: LiveSit

  /// The After screen's digest, computed once when the sit finishes.
  @State private var summaries = WaveformSummaryCache()

  var body: some View {
    ScrollView {
      Group {
        if sit.isFinished {
          WaveformAfterContent(summary: summaries.summary(of: sit))
            .transition(.opacity)
        } else {
          WaveformLiveContent(sit: sit)
            .transition(.opacity)
        }
      }
      .animation(.hush, value: sit.isFinished)
      .padding(.horizontal, .edge)
      // Clear of the stage's close button.
      .padding(.top, 52)
      .padding(.bottom, .rhythm)
    }
    .scrollIndicators(.hidden)
    .background {
      ZStack {
        Color.moonCream
        AtmosphereBackground()
      }
      .ignoresSafeArea()
    }
  }
}

/// Holds the After digest so a finished sit is summarised once, not per redraw.
/// Deliberately not observed: filling it in mid-render must not invalidate the view.
final class WaveformSummaryCache {
  private var cached: WaveformSummary?

  func summary(of sit: LiveSit) -> WaveformSummary {
    if let cached { return cached }
    let summary = WaveformSummary(sit)
    cached = summary
    return summary
  }
}

// MARK: - Shared vocabulary

/// "m:ss" for a number of seconds.
func waveformClock(_ seconds: Double) -> String {
  let whole = max(Int(seconds.rounded(.down)), 0)
  return "\(whole / 60):\(String(format: "%02d", whole % 60))"
}

func waveformHertzLabel(_ band: EEGBand) -> String {
  let format: (Double) -> String = { $0.rounded() == $0 ? "\(Int($0))" : String(format: "%.1f", $0) }
  return "\(format(band.hertz.lowerBound))–\(format(band.hertz.upperBound)) Hz"
}

/// Page header: an eyebrow and one serif line.
struct WaveformHeader: View {
  let eyebrow: String
  let title: String

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(eyebrow.uppercased())
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
      Text(title)
        .font(DeepType.wordmark)
        .foregroundStyle(.deepPlum)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 4)
    .padding(.top, 12)
    .padding(.bottom, 4)
  }
}

/// A card's eyebrow plus its one serif headline.
struct WaveformCardTitle: View {
  let eyebrow: String
  let title: String

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(eyebrow.uppercased())
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
      Text(title)
        .font(DeepType.displayTitle)
        .foregroundStyle(.deepPlum)
    }
  }
}

/// A bold numeral and its plain label: "68 bpm heart rate".
struct WaveformFact: View {
  let value: String
  let label: String
  var dot: Color? = nil

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      if let dot {
        Circle().fill(dot).frame(width: 7, height: 7)
      }
      Text("\(Text(value).font(DeepType.caption.weight(.semibold)).foregroundStyle(.deepPlum)) \(Text(label).font(DeepType.caption).foregroundStyle(.driftGrey))")
        .monospacedDigit()
        .contentTransition(.numericText())
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

struct WaveformExplainer: View {
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(DeepType.caption)
      .foregroundStyle(.driftGrey)
      .lineSpacing(2)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A small chip legend: dot + label.
struct WaveformLegendChip: View {
  let color: Color
  let label: String

  var body: some View {
    HStack(spacing: 5) {
      Circle().fill(color).frame(width: 7, height: 7)
      Text(label)
        .font(DeepType.micro)
        .foregroundStyle(.driftGrey)
    }
  }
}

// MARK: - Previews

#Preview("Live") {
  WaveformArtView(sit: .replaying(.regular, length: 600, upTo: 200))
}

#Preview("After") {
  WaveformArtView(sit: .replaying(.regular, length: 600))
}

#Preview("After · 3-min sit ended at 0:40") {
  let sit = LiveSit.replaying(.regular, length: 180, upTo: 40)
  sit.finish()
  return WaveformArtView(sit: sit)
}
#endif
