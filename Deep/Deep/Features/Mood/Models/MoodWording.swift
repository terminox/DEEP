import Foundation

/// How days and months read to the member: in the app's language and that
/// language's calendar, while the day itself stays a Gregorian key. Formatted
/// in UTC on both sides, so no device zone can carry a day into a neighbour.
extension MoodDay {
  var monthAndDay: String {
    instant(in: Self.formattingZone).formatted(Self.style.month(.wide).day())
  }

  var weekdayName: String {
    instant(in: Self.formattingZone).formatted(Self.style.weekday(.wide))
  }

  func accessibilityLabel(isToday: Bool, entry: MoodEntry?) -> String {
    let date = isToday
      ? String(localized: "Today, \(monthAndDay)", bundle: .app, locale: .app)
      : monthAndDay
    guard let entry else {
      return String(localized: "\(date), no colour yet", bundle: .app, locale: .app)
    }
    return entry.note == nil
      ? String(localized: "\(date), \(entry.tone.name)", bundle: .app, locale: .app)
      : String(localized: "\(date), \(entry.tone.name), with a note", bundle: .app, locale: .app)
  }

  fileprivate static let formattingZone = TimeZone(identifier: "UTC")!

  fileprivate static var style: Date.FormatStyle {
    Date.FormatStyle(locale: .app, calendar: Locale.app.calendar, timeZone: formattingZone)
  }
}

extension MoodMonthKey {
  var title: String {
    firstDay.instant(in: MoodDay.formattingZone).formatted(MoodDay.style.month(.wide).year())
  }
}
