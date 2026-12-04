import Foundation

/// The only place a day key is made or read. Always Gregorian and
/// `en_US_POSIX`, never `Calendar.current`: a Thai device's current calendar is
/// Buddhist, and a key built or parsed with it lands ~543 years away from the
/// server's.
struct MoodDay: Hashable, Comparable, Sendable, Identifiable {
  let year: Int
  let month: Int
  let day: Int

  /// Nil for anything that is not a real Gregorian date (`2026-02-30`).
  init?(year: Int, month: Int, day: Int) {
    var components = DateComponents()
    components.year = year
    components.month = month
    components.day = day
    guard year >= 1,
          (1...12).contains(month),
          let date = Self.calendar.date(from: components)
    else { return nil }
    let back = Self.calendar.dateComponents([.year, .month, .day], from: date)
    guard back.year == year, back.month == month, back.day == day else { return nil }
    self.year = year
    self.month = month
    self.day = day
  }

  init?(key: String) {
    let parts = key.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3,
          parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
          parts.allSatisfy({ $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }),
          let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return nil }
    self.init(year: year, month: month, day: day)
  }

  init(containing instant: Date, in timeZone: TimeZone) {
    var calendar = Self.calendar
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.year, .month, .day], from: instant)
    self.year = parts.year!
    self.month = parts.month!
    self.day = parts.day!
  }

  var key: String {
    String(format: "%04d-%02d-%02d", locale: Self.posix, year, month, day)
  }

  var id: String { key }

  func adding(days count: Int) -> MoodDay {
    let moved = Self.calendar.date(byAdding: .day, value: count, to: utcMidnight)!
    return MoodDay(containing: moved, in: Self.utc)
  }

  /// 1 = Sunday … 7 = Saturday, as `Calendar.weekday` counts.
  var weekday: Int {
    Self.calendar.component(.weekday, from: utcMidnight)
  }

  /// Midday of this day in `timeZone`: an instant to hand a date formatter, far
  /// enough from either midnight that no DST shift carries it into a neighbour.
  func instant(in timeZone: TimeZone) -> Date {
    var calendar = Self.calendar
    calendar.timeZone = timeZone
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
  }

  static func < (lhs: MoodDay, rhs: MoodDay) -> Bool {
    (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
  }

  // MARK: - Calendar

  private static let posix = Locale(identifier: "en_US_POSIX")
  private static let utc = TimeZone(identifier: "UTC")!

  /// Day arithmetic runs in UTC, where every day is 24 hours long.
  static let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = posix
    calendar.timeZone = utc
    return calendar
  }()

  private var utcMidnight: Date {
    Self.calendar.date(from: DateComponents(year: year, month: month, day: day))!
  }
}

extension MoodDay: Codable {
  init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    let key = try container.decode(String.self)
    guard let day = MoodDay(key: key) else {
      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "Not a YYYY-MM-DD day key: \(key)"
      )
    }
    self = day
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(key)
  }
}
