import SwiftUI

struct MoodTodayCard: View {
  let entry: MoodEntry?
  let open: () -> Void

  var body: some View {
    Button(action: open) {
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 5) {
          Text("TODAY")
            .font(DeepType.micro)
            .tracking(.microTracking)
            .foregroundStyle(.driftGrey)

          Text(entry?.tone.todayLine ?? String(localized: "How is today?", bundle: .app, locale: .app))
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
            .fixedSize(horizontal: false, vertical: true)

          if let caption {
            Text(caption)
              .font(DeepType.caption)
              .foregroundStyle(.driftGrey)
              .lineLimit(2)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)

        MoodTodayHalo(tone: entry?.tone)
      }
      .padding(20)
      .frostedCard()
      .contentShape(RoundedRectangle(cornerRadius: .card, style: .continuous))
    }
    .buttonStyle(.softPress)
    .animation(.exhale, value: entry)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityAddTraits(.isButton)
  }

  private var caption: String? {
    guard let entry else {
      return String(localized: "Choose a colour for the day, and a few words if you like.", bundle: .app, locale: .app)
    }
    return entry.note
  }

  private var accessibilityLabel: String {
    guard let entry else {
      return String(localized: "Today. How is today? Choose a colour for the day, and a few words if you like.", bundle: .app, locale: .app)
    }
    guard let note = entry.note else { return entry.tone.todayLine }
    return String(localized: "\(entry.tone.todayLine). \(note)", bundle: .app, locale: .app)
  }
}

/// The ring is `CompassionRing`, the portfolio's halo, so it glows into the
/// card the way every other ring in the app does.
struct MoodTodayHalo: View {
  let tone: MoodTone?

  private static let ringGap: CGFloat = 4.5
  private static let ringWidth: CGFloat = 3.5
  static let diameter: CGFloat = 70

  private var segments: [RingSegment] {
    guard let tone else {
      return MoodTone.allCases.map { RingSegment(share: 1 / Double(MoodTone.allCases.count), colors: [$0.color]) }
    }
    return [RingSegment(share: 1, colors: [tone.color])]
  }

  var body: some View {
    ZStack {
      CompassionRing(segments: segments, lineWidth: Self.ringWidth, gap: tone == nil ? 0.04 : 0)

      Circle()
        .fill(orbFill)
        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
        .padding(Self.ringGap + Self.ringWidth)
    }
    .frame(width: Self.diameter, height: Self.diameter)
    .animation(.exhale, value: tone)
    .accessibilityHidden(true)
  }

  private var orbFill: AnyShapeStyle {
    guard let tone else {
      return AnyShapeStyle(
        LinearGradient(colors: [.softLilac, .lavenderMist], startPoint: .topLeading, endPoint: .bottomTrailing)
      )
    }
    return AnyShapeStyle(tone.color)
  }
}

#Preview("Today card") {
  let today = MoodDay(year: 2026, month: 10, day: 9)!
  ZStack {
    AtmosphereBackground()
    VStack(spacing: .rhythm) {
      MoodTodayCard(entry: nil) {}
      MoodTodayCard(entry: MoodEntry(day: today, tone: .light, note: "walked home in the rain")) {}
      MoodTodayCard(entry: MoodEntry(day: today, tone: .heavy)) {}
    }
    .padding(.edge)
  }
}

#Preview("Today card — large type") {
  ZStack {
    AtmosphereBackground()
    MoodTodayCard(entry: nil) {}
      .padding(.edge)
  }
  .environment(\.dynamicTypeSize, .accessibility2)
}
