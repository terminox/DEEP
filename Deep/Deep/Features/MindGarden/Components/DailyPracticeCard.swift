import SwiftUI

/// The primary call to action on the home — a gentle nudge into today's
/// practice. Today's progress rides the play button itself as a soft ring,
/// with the minutes resting beneath it, so the card stays a single quiet row.
struct DailyPracticeCard: View {
  var state: GardenState
  /// The selected plant's display name ("Sakura"); nil while the garden is
  /// still loading, when the copy falls back to the plant-agnostic "garden".
  var plantName: String? = nil
  var action: () -> Void = {}

  // `Text(String)` renders verbatim, so the copy resolves in the reading
  // language here.
  private var headline: String {
    state.minutesRemaining == 0
      ? String(localized: "Today’s goal complete", bundle: .app, locale: .app)
      : String(localized: "Tend your garden", bundle: .app, locale: .app)
  }

  private var subtitle: String {
    guard state.minutesRemaining > 0 else {
      return String(localized: "Return tomorrow for new growth", bundle: .app, locale: .app)
    }
    let fed = plantName?.lowercased() ?? String(localized: "garden", bundle: .app, locale: .app)
    return String(localized: "Each session feeds your \(fed)", bundle: .app, locale: .app)
  }

  private var accessibilitySummary: String {
    let today = state.minutesToday
    let goal = state.dailyGoalMinutes
    return state.minutesRemaining == 0
      ? String(localized: "Today’s goal complete, \(today) of \(goal) minutes", bundle: .app, locale: .app)
      : String(localized: "Begin today’s practice, \(today) of \(goal) minutes complete", bundle: .app, locale: .app)
  }

  var body: some View {
    Button(action: action) {
      #if DEBUG
      if MekhaPrototype.shared.variant == .skies {
        MekhaSkyCard(
          eyebrow: Text("TODAY’S PRACTICE"),
          title: Text(headline),
          subtitle: Text(subtitle),
          pose: mekhaPose,
          mood: state.minutesRemaining == 0 ? .night : .dusk
        ) {
          MekhaSkyAction(
            symbol: state.minutesRemaining == 0 ? "checkmark" : "play.fill",
            progress: state.progress,
            caption: Text("\(state.minutesToday) of \(state.dailyGoalMinutes) min")
          )
        }
      } else {
        card
      }
      #else
      card
      #endif
    }
    .buttonStyle(.softPress)
    .accessibilityLabel(accessibilitySummary)
  }

  #if DEBUG
  private var mekhaPose: MekhaPose { state.minutesRemaining == 0 ? .sleep : .calm }
  #endif

  private var card: some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 5) {
        Text("TODAY’S PRACTICE")
          .font(DeepType.micro)
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
        Text(headline)
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
        Text(subtitle)
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      progressDial
    }
    .padding(20)
    .frostedCard()
  }

  /// The play button inside today's ring, minutes beneath — one column that
  /// tells the whole progress story without a separate meter row.
  private var progressDial: some View {
    VStack(spacing: 6) {
      ZStack {
        CompassionRing(
          segments: [RingSegment(share: state.progress, colors: [.lavenderMist, .blushPowder])],
          lineWidth: 3.5,
          gap: 0
        )
        .frame(width: 69, height: 69)

        playCircle
      }
      Text("\(state.minutesToday) of \(state.dailyGoalMinutes) min")
        .font(DeepType.micro)
        .foregroundStyle(.driftGrey)
        .contentTransition(.numericText())
        .monospacedDigit()
    }
  }

  private var playCircle: some View {
    Image(systemName: state.minutesRemaining == 0 ? "checkmark" : "play.fill")
      .font(.system(size: 18, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: 54, height: 54)
      .background(
        Circle().fill(LinearGradient(
          colors: [.lavenderMist, .softLilac],
          startPoint: .topLeading, endPoint: .bottomTrailing
        ))
      )
      .shadow(color: .lavenderMist.opacity(0.4), radius: 12, x: 0, y: 6)
  }
}

#Preview("Daily practice") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: 16) {
      DailyPracticeCard(state: .sample, plantName: "Oak")
      DailyPracticeCard(state: .fresh, plantName: "Sakura")
      // No plant yet (garden still loading) — the copy falls back to "garden".
      DailyPracticeCard(state: .fresh)
      DailyPracticeCard(state: .flourishing, plantName: "Oak")
    }
    .padding(.edge)
  }
}
