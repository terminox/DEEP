import Foundation

/// A day is not an instant, so it never passes through `Date` while parsing.
/// A Thai locale defaults to the Buddhist calendar, and a `DateFormatter` left
/// on it reads "2026-07-03" as a year 543 years away; reading the three numbers
/// and checking them against a fixed Gregorian calendar cannot drift that way.
struct CalendarDay: Hashable, Comparable {
  let year: Int
  let month: Int
  let day: Int

  init?(year: Int, month: Int, day: Int) {
    let components = DateComponents(year: year, month: month, day: day)
    guard components.isValidDate(in: Self.gregorian) else { return nil }
    self.year = year
    self.month = month
    self.day = day
  }

  init?(_ string: String) {
    let parts = string.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3,
          parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
          let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return nil }
    self.init(year: year, month: month, day: day)
  }

  /// Noon UTC on this day: the instant the formatters below read back, in UTC,
  /// so no device time zone can tip it into a neighbouring day.
  var date: Date {
    Self.gregorian.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
  }

  static func < (lhs: CalendarDay, rhs: CalendarDay) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }

  private static let gregorian: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US_POSIX")
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    return calendar
  }()
}

// MARK: - Display

extension CalendarDay {
  /// How a day is printed. The locale picks the calendar it is shown in, so a
  /// Thai reader sees the Buddhist year their documents use; only parsing is
  /// pinned to Gregorian.
  enum Style {
    case medium
    case long
    case monthYear
    case dayMonth
    case year
  }

  func formatted(_ style: Style, locale: Locale) -> String {
    var format: Date.FormatStyle
    switch style {
    case .medium: format = .dateTime.day().month(.abbreviated).year()
    case .long: format = .dateTime.day().month(.wide).year()
    case .monthYear: format = .dateTime.month(.wide).year()
    case .dayMonth: format = .dateTime.day().month(.abbreviated)
    case .year: format = .dateTime.year()
    }
    format.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    format.calendar = locale.calendar
    return date.formatted(format.locale(locale))
  }
}
