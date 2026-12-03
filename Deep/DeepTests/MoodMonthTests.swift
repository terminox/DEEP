import Testing
import Foundation
@testable import Deep

@MainActor
struct MoodMonthTests {
  private static func day(_ key: String) -> MoodDay { MoodDay(key: key)! }

  private static let today = day("2026-10-09")

  @Test("Rows follow the month: 4, 5 or 6, never a spare", arguments: [
    // February 2026 starts on a Sunday and has 28 days: exactly four weeks.
    (2026, 2, 1, 4),
    // October 2026 starts on a Thursday: five weeks.
    (2026, 10, 1, 5),
    // August 2026 starts on a Saturday with 31 days: six weeks.
    (2026, 8, 1, 6),
    // Monday-first, February 2026 needs a fifth row.
    (2026, 2, 2, 5),
  ])
  func rowCounts(year: Int, month: Int, firstWeekday: Int, rows: Int) {
    let grid = MoodMonth(MoodMonthKey(year: year, month: month), firstWeekday: firstWeekday, today: Self.today)
    #expect(grid.weeks.count == rows)
    #expect(grid.weeks.allSatisfy { $0.count == 7 })
    #expect(grid.weeks.last?.contains { $0.day != nil } == true)
  }

  @Test("The 1st lands under its weekday for the locale's first weekday")
  func firstWeekdayOffsets() {
    let october = MoodMonthKey(year: 2026, month: 10)
    // Thursday the 1st: four blanks Sunday-first, three Monday-first.
    let sundayFirst = MoodMonth(october, firstWeekday: 1, today: Self.today)
    #expect(sundayFirst.weeks[0].prefix(4).allSatisfy { $0 == .blank })
    #expect(sundayFirst.weeks[0][4].day == Self.day("2026-10-01"))

    let mondayFirst = MoodMonth(october, firstWeekday: 2, today: Self.today)
    #expect(mondayFirst.weeks[0].prefix(3).allSatisfy { $0 == .blank })
    #expect(mondayFirst.weeks[0][3].day == Self.day("2026-10-01"))

    let days = sundayFirst.weeks.flatMap { $0 }.compactMap(\.day)
    #expect(days.count == 31)
    #expect(days.first == Self.day("2026-10-01"))
    #expect(days.last == Self.day("2026-10-31"))
  }

  @Test("Days before today are past, today is today, the rest are still to come")
  func cellKinds() {
    let cells = MoodMonth(MoodMonthKey(Self.today), firstWeekday: 1, today: Self.today)
      .weeks.flatMap { $0 }.filter { $0 != .blank }
    #expect(cells[0] == .past(Self.day("2026-10-01")))
    #expect(cells[7] == .past(Self.day("2026-10-08")))
    #expect(cells[8] == .today(Self.today))
    #expect(cells[9] == .future(Self.day("2026-10-10")))
    #expect(cells.filter(\.opens).count == 9)
  }

  @Test("A past month is all past; a later month is all future")
  func wholeMonths() {
    let september = MoodMonth(MoodMonthKey(year: 2026, month: 9), firstWeekday: 1, today: Self.today)
    #expect(september.weeks.flatMap { $0 }.allSatisfy { $0 == .blank || $0.opens })
    let november = MoodMonth(MoodMonthKey(year: 2026, month: 11), firstWeekday: 1, today: Self.today)
    #expect(november.weeks.flatMap { $0 }.allSatisfy { !$0.opens })
  }

  @Test("With nothing kept, paging stays on the current month")
  func boundsWithoutEntries() {
    let bounds = MoodMonth.pagingBounds(earliest: nil, today: Self.today)
    #expect(bounds.lowerBound == MoodMonthKey(year: 2026, month: 10))
    #expect(bounds.upperBound == MoodMonthKey(year: 2026, month: 10))
  }

  @Test("Paging reaches back to the month of the earliest entry, across a year")
  func boundsWithEntries() {
    let bounds = MoodMonth.pagingBounds(earliest: Self.day("2025-11-20"), today: Self.today)
    #expect(bounds.lowerBound == MoodMonthKey(year: 2025, month: 11))
    #expect(bounds.upperBound == MoodMonthKey(year: 2026, month: 10))
    #expect(bounds.contains(MoodMonthKey(year: 2026, month: 1)))
    #expect(!bounds.contains(MoodMonthKey(year: 2025, month: 10)))
    #expect(!bounds.contains(MoodMonthKey(year: 2026, month: 11)))
  }

  @Test("Month keys wrap the year when paging")
  func monthKeyWrapping() {
    let january = MoodMonthKey(year: 2026, month: 1)
    #expect(january.previous == MoodMonthKey(year: 2025, month: 12))
    #expect(MoodMonthKey(year: 2025, month: 12).next == january)
    #expect(MoodMonthKey(year: 2028, month: 2).dayCount == 29)
    #expect(MoodMonthKey(year: 2026, month: 2).dayCount == 28)
  }

  @Test("Weekday initials start from the given first weekday")
  func weekdayInitials() {
    let english = Locale(identifier: "en_US")
    #expect(MoodMonth.weekdayInitials(for: english, firstWeekday: 1) == ["S", "M", "T", "W", "T", "F", "S"])
    #expect(MoodMonth.weekdayInitials(for: english, firstWeekday: 2) == ["M", "T", "W", "T", "F", "S", "S"])
    #expect(MoodMonth.firstWeekday(for: english) == 1)
    #expect(MoodMonth.firstWeekday(for: Locale(identifier: "en_GB")) == 2)
  }
}
