import Foundation

struct MoodMonthKey: Hashable, Comparable, Sendable {
  let year: Int
  let month: Int

  init(year: Int, month: Int) {
    let index = year * 12 + (month - 1)
    self.year = index.floorDivided(by: 12)
    self.month = index - self.year * 12 + 1
  }

  init(_ day: MoodDay) {
    self.init(year: day.year, month: day.month)
  }

  var previous: MoodMonthKey { MoodMonthKey(year: year, month: month - 1) }
  var next: MoodMonthKey { MoodMonthKey(year: year, month: month + 1) }

  var firstDay: MoodDay { MoodDay(year: year, month: month, day: 1)! }

  var dayCount: Int {
    let first = MoodDay.calendar.date(from: DateComponents(year: year, month: month, day: 1))!
    return MoodDay.calendar.range(of: .day, in: .month, for: first)!.count
  }

  static func < (lhs: MoodMonthKey, rhs: MoodMonthKey) -> Bool {
    (lhs.year, lhs.month) < (rhs.year, rhs.month)
  }
}

enum MoodCell: Hashable, Sendable {
  case blank
  case past(MoodDay)
  case today(MoodDay)
  case future(MoodDay)

  var day: MoodDay? {
    switch self {
    case .blank: nil
    case .past(let day), .today(let day), .future(let day): day
    }
  }

  var opens: Bool {
    switch self {
    case .past, .today: true
    case .blank, .future: false
    }
  }
}

/// A month laid out as week rows for the display calendar, with every cell
/// already told whether it is past, today or still to come. Views render this;
/// they do no calendar math of their own.
struct MoodMonth: Equatable, Sendable {
  let key: MoodMonthKey
  /// As many rows as the month needs (4, 5 or 6), never a spare.
  let weeks: [[MoodCell]]

  /// - Parameter firstWeekday: 1 = Sunday … 7 = Saturday, from the display
  ///   locale (see `MoodMonth.firstWeekday(for:)`).
  init(_ key: MoodMonthKey, firstWeekday: Int, today: MoodDay) {
    self.key = key
    let leading = (key.firstDay.weekday - firstWeekday + 7) % 7
    var cells = Array(repeating: MoodCell.blank, count: leading)
    for number in 1...key.dayCount {
      let day = MoodDay(year: key.year, month: key.month, day: number)!
      if day < today {
        cells.append(.past(day))
      } else if day == today {
        cells.append(.today(day))
      } else {
        cells.append(.future(day))
      }
    }
    let trailing = (7 - cells.count % 7) % 7
    cells += Array(repeating: MoodCell.blank, count: trailing)
    self.weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
  }

  /// The months the card may page through: from the month of the earliest entry
  /// (or the current month when there is none) up to the current month, so
  /// paging never wanders into empty months.
  static func pagingBounds(earliest: MoodDay?, today: MoodDay) -> ClosedRange<MoodMonthKey> {
    let latest = MoodMonthKey(today)
    let first = earliest.map(MoodMonthKey.init) ?? latest
    return min(first, latest)...latest
  }

  // MARK: - Display calendar

  static func firstWeekday(for locale: Locale) -> Int {
    displayCalendar(for: locale).firstWeekday
  }

  static func weekdayInitials(for locale: Locale, firstWeekday: Int) -> [String] {
    let symbols = displayCalendar(for: locale).veryShortStandaloneWeekdaySymbols
    return (0..<7).map { symbols[(firstWeekday - 1 + $0) % 7] }
  }

  /// Gregorian whatever the locale prefers: the grid is laid out from Gregorian
  /// day keys, and only its words follow the locale.
  private static func displayCalendar(for locale: Locale) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = locale
    return calendar
  }
}

private extension Int {
  func floorDivided(by divisor: Int) -> Int {
    let quotient = self / divisor
    return (self % divisor < 0) ? quotient - 1 : quotient
  }
}
