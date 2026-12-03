import SwiftUI

struct MoodDayCell: View {
  let cell: MoodCell
  let entry: MoodEntry?
  let open: (MoodDay) -> Void

  static let orbDiameter: CGFloat = 30
  /// The tap target; rows sit edge to edge at this height.
  static let height: CGFloat = 44

  var body: some View {
    switch cell {
    case .blank:
      Color.clear
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .accessibilityHidden(true)
    case .future(let day):
      number(day, color: Color.driftGrey.opacity(0.2))
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .accessibilityLabel(day.monthAndDay)
    case .past(let day):
      openable(day, isToday: false)
    case .today(let day):
      openable(day, isToday: true)
    }
  }

  private func openable(_ day: MoodDay, isToday: Bool) -> some View {
    Button {
      open(day)
    } label: {
      ZStack {
        MoodToneOrb(tone: entry?.tone, diameter: Self.orbDiameter, isRinged: isToday)
        number(day, color: ink)
          .overlay(alignment: .bottom) {
            if entry?.note != nil {
              Circle()
                .fill(ink.opacity(0.75))
                .frame(width: 3, height: 3)
                .offset(y: 2)
            }
          }
      }
      .frame(maxWidth: .infinity)
      .frame(height: Self.height)
      .contentShape(Rectangle())
    }
    .buttonStyle(.softPress)
    .accessibilityLabel(day.accessibilityLabel(isToday: isToday, entry: entry))
  }

  /// Plum can't be read on the heaviest tone, so its day turns white.
  private var ink: Color {
    guard let tone = entry?.tone else { return .driftGrey }
    return tone == .heavy ? .white : Color.deepPlum.opacity(0.8)
  }

  private func number(_ day: MoodDay, color: Color) -> some View {
    Text(verbatim: String(day.day))
      .font(DeepType.micro)
      .foregroundStyle(color)
      .lineLimit(1)
      .minimumScaleFactor(0.7)
  }
}

#Preview("Day cells") {
  let today = MoodDay(year: 2026, month: 10, day: 9)!
  ZStack {
    AtmosphereBackground()
    HStack(spacing: 0) {
      MoodDayCell(cell: .past(today.adding(days: -3)), entry: nil) { _ in }
      MoodDayCell(
        cell: .past(today.adding(days: -2)),
        entry: MoodEntry(day: today.adding(days: -2), tone: .tender)
      ) { _ in }
      MoodDayCell(
        cell: .past(today.adding(days: -1)),
        entry: MoodEntry(day: today.adding(days: -1), tone: .heavy, note: "A long day")
      ) { _ in }
      MoodDayCell(cell: .today(today), entry: MoodEntry(day: today, tone: .light, note: "rain")) { _ in }
      MoodDayCell(cell: .today(today), entry: nil) { _ in }
      MoodDayCell(cell: .future(today.adding(days: 1)), entry: nil) { _ in }
      MoodDayCell(cell: .blank, entry: nil) { _ in }
    }
    .padding(.edge)
  }
}
