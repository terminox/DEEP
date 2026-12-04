import SwiftUI

/// Content only: the header, the subtab pills, the scroll and the atmosphere
/// belong to `YouView`.
struct MoodView: View {
  @Environment(\.moodStore) private var store

  /// The month on the card. Nil follows the current month, so the card turns
  /// over by itself when a new month starts.
  @State private var shownMonth: MoodMonthKey?
  @State private var openDay: MoodDay?

  var body: some View {
    content
      .animation(.bloom, value: store.hasLoaded)
      .animation(.bloom, value: store.loadFailed)
      .task { await store.refreshIfNeeded() }
      .sheet(item: $openDay) { day in
        MoodDaySheet(day: day, isToday: day == store.today, saved: store.entry(for: day)) { entry in
          store.keep(entry)
        }
      }
  }

  @ViewBuilder
  private var content: some View {
    if !store.hasLoaded {
      MoodSkeleton()
        .transition(.opacity)
    } else if store.loadFailed {
      failure
    } else {
      journey
    }
  }

  private var journey: some View {
    let today = store.today
    let bounds = MoodMonth.pagingBounds(earliest: store.earliestDay, today: today)
    let key = min(max(shownMonth ?? bounds.upperBound, bounds.lowerBound), bounds.upperBound)
    let firstWeekday = MoodMonth.firstWeekday(for: .app)

    return VStack(alignment: .leading, spacing: .rhythm) {
      MoodTodayCard(entry: store.entry(for: today)) { openDay = today }

      VStack(alignment: .leading, spacing: 12) {
        Text("LOOKING BACK")
          .font(DeepType.micro)
          .tracking(.microTracking)
          .foregroundStyle(.driftGrey)
          .accessibilityAddTraits(.isHeader)

        MoodMonthCard(
          month: MoodMonth(key, firstWeekday: firstWeekday, today: today),
          weekdayInitials: MoodMonth.weekdayInitials(for: .app, firstWeekday: firstWeekday),
          canGoBack: key > bounds.lowerBound,
          canGoForward: key < bounds.upperBound,
          entry: { store.entry(for: $0) },
          goBack: { page(to: key.previous, latest: bounds.upperBound) },
          goForward: { page(to: key.next, latest: bounds.upperBound) },
          open: { openDay = $0 }
        )
      }
    }
    .padding(.horizontal, .edge)
  }

  private func page(to month: MoodMonthKey, latest: MoodMonthKey) {
    withAnimation(.exhale) {
      shownMonth = month >= latest ? nil : month
    }
  }

  /// `PlaylistView`'s failure state, never fixture data that looks real.
  private var failure: some View {
    VStack(spacing: 14) {
      Text("We couldn't reach your moods just now.")
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .multilineTextAlignment(.center)
      Button {
        Task { await store.refresh() }
      } label: {
        Text("Try again")
          .font(DeepType.body.weight(.medium))
          .foregroundStyle(.deepPlum)
          .padding(.horizontal, 22)
          .padding(.vertical, 12)
          .frostedCard(cornerRadius: .chip)
      }
      .buttonStyle(.softPress)
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, .edge)
    .padding(.vertical, 48)
  }
}

#if DEBUG
#Preview("Mood — a few months kept") {
  MoodViewPreview(store: .sample)
}

#Preview("Mood — today kept") {
  MoodViewPreview(store: .keptToday)
}

#Preview("Mood — nothing kept yet") {
  MoodViewPreview(store: .empty)
}

#Preview("Mood — loading") {
  MoodViewPreview(store: .loading)
}

#Preview("Mood — unreachable") {
  MoodViewPreview(store: .failed)
}

private struct MoodViewPreview: View {
  let store: MoodStore

  var body: some View {
    ScrollView {
      MoodView()
        .padding(.vertical, .rhythm)
    }
    .background { AtmosphereBackground() }
    .environment(\.moodStore, store)
  }
}
#endif
