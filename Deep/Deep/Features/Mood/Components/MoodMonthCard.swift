import SwiftUI

/// The owner pages inside `.exhale`, which carries the card's height change
/// between months of different row counts too.
struct MoodMonthCard: View {
  let month: MoodMonth
  let weekdayInitials: [String]
  let canGoBack: Bool
  let canGoForward: Bool
  let entry: (MoodDay) -> MoodEntry?
  let goBack: () -> Void
  let goForward: () -> Void
  let open: (MoodDay) -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 0) {
      header
      weekdays
        .padding(.top, 16)
      // Sized to the incoming month and clipped, so while the card shrinks the
      // outgoing month's extra row can't hang below its edge.
      ZStack(alignment: .top) {
        grid
          .id(month.key)
          .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.98)))
      }
      .frame(height: CGFloat(month.weeks.count) * MoodDayCell.height, alignment: .top)
      .clipped()
      .padding(.top, 16)
    }
    .padding(.horizontal, 20)
    .padding(.top, 20)
    .padding(.bottom, 21)
    .frostedCard()
  }

  private var header: some View {
    HStack(spacing: 0) {
      chevron("chevron.left", label: "Previous month", isEnabled: canGoBack, action: goBack)
      Text(month.key.title)
        .font(DeepType.sectionTitle)
        .foregroundStyle(.deepPlum)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        // Swapped, never cross-faded: two month names of different widths
        // double-expose mid-fade.
        .contentTransition(.identity)
        .accessibilityAddTraits(.isHeader)
      chevron("chevron.right", label: "Next month", isEnabled: canGoForward, action: goForward)
    }
  }

  private var weekdays: some View {
    HStack(spacing: 0) {
      ForEach(Array(weekdayInitials.enumerated()), id: \.offset) { _, initial in
        Text(verbatim: initial)
          .font(DeepType.micro)
          .foregroundStyle(.driftGrey)
          .frame(maxWidth: .infinity)
      }
    }
    .accessibilityHidden(true)
  }

  private var grid: some View {
    VStack(spacing: 0) {
      ForEach(Array(month.weeks.enumerated()), id: \.offset) { _, week in
        HStack(spacing: 0) {
          ForEach(Array(week.enumerated()), id: \.offset) { _, cell in
            MoodDayCell(cell: cell, entry: cell.day.flatMap(entry), open: open)
          }
        }
      }
    }
  }

  private func chevron(
    _ systemName: String,
    label: LocalizedStringKey,
    isEnabled: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 14, weight: .regular))
        .foregroundStyle(isEnabled ? Color.deepPlum : Color.driftGrey.opacity(0.35))
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.softPress)
    .disabled(!isEnabled)
    .accessibilityLabel(label)
  }
}

#Preview("Month card") {
  @Previewable @State var key = MoodMonthKey(year: 2026, month: 8)
  let today = MoodDay(year: 2026, month: 10, day: 9)!
  let entries = Dictionary(
    MoodFixtures.entries(before: today).map { ($0.day, $0) },
    uniquingKeysWith: { _, last in last }
  )
  ZStack {
    AtmosphereBackground()
    MoodMonthCard(
      month: MoodMonth(key, firstWeekday: 1, today: today),
      weekdayInitials: MoodMonth.weekdayInitials(for: .app, firstWeekday: 1),
      canGoBack: key > MoodMonthKey(year: 2026, month: 8),
      canGoForward: key < MoodMonthKey(today),
      entry: { entries[$0] },
      goBack: { withAnimation(.exhale) { key = key.previous } },
      goForward: { withAnimation(.exhale) { key = key.next } },
      open: { _ in }
    )
    .padding(.edge)
  }
}
