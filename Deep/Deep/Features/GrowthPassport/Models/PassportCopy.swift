import Foundation

/// The passport's sentences that carry a count or a name, built outside any
/// view so a label, an accessibility label and a printed page say the same
/// thing, and so 1 and 2 can each be checked. Counts agree in English through
/// Foundation's automatic grammar agreement (`inflect`); Thai has no plural to
/// agree with.
enum PassportCopy {
  static func stageSummary(_ stage: PassportStage, locale: Locale) -> String {
    let bundle = Bundle.localized(for: locale)
    switch stage.reach {
    case .ahead:
      return String(localized: "\(stage.name), still growing", bundle: bundle, locale: locale)
    case .reached(nil):
      return String(localized: "\(stage.name), reached", bundle: bundle, locale: locale)
    case .reached(let day?):
      let date = day.formatted(.long, locale: locale)
      return String(localized: "\(stage.name), reached \(date)", bundle: bundle, locale: locale)
    }
  }

  static func heartsSummary(hearts: Int, causes: Int, locale: Locale) -> String {
    let value: String.LocalizationValue = "^[\(hearts) heart](inflect: true) sent to ^[\(causes) cause](inflect: true)"
    return inflected(value, locale: locale)
  }

  static func causeSummary(_ cause: PassportCause, locale: Locale) -> String {
    guard let first = cause.firstGivenOn else {
      let value: String.LocalizationValue = "\(cause.label), ^[\(cause.hearts) heart](inflect: true) sent"
      return inflected(value, locale: locale)
    }
    let date = first.formatted(.long, locale: locale)
    let value: String.LocalizationValue = "\(cause.label), ^[\(cause.hearts) heart](inflect: true) sent since \(date)"
    return inflected(value, locale: locale)
  }

  static func stampSummary(_ count: Int, locale: Locale) -> String {
    let value: String.LocalizationValue = "^[\(count) stamp](inflect: true) in this passport so far"
    return inflected(value, locale: locale)
  }

  static func nights(_ count: Int, locale: Locale) -> String {
    let value: String.LocalizationValue = "^[\(count) night](inflect: true)"
    return inflected(value, locale: locale)
  }

  static func nightLabel(_ count: Int, locale: Locale) -> String {
    let bundle = Bundle.localized(for: locale)
    return count == 1
      ? String(localized: "night", bundle: bundle, locale: locale)
      : String(localized: "nights", bundle: bundle, locale: locale)
  }

  static func peaceMessages(_ count: Int, locale: Locale) -> String {
    let value: String.LocalizationValue = "^[\(count) peace message](inflect: true)"
    return inflected(value, locale: locale)
  }

  static func practiceLabel(_ fact: PracticeFact, count: Int, locale: Locale) -> String {
    let bundle = Bundle.localized(for: locale)
    switch (fact, count == 1) {
    case (.sessions, true): return String(localized: "DEEP Session", bundle: bundle, locale: locale)
    case (.sessions, false): return String(localized: "DEEP Sessions", bundle: bundle, locale: locale)
    case (.minutes, true): return String(localized: "Minute", bundle: bundle, locale: locale)
    case (.minutes, false): return String(localized: "Minutes", bundle: bundle, locale: locale)
    case (.days, true): return String(localized: "Day of practice", bundle: bundle, locale: locale)
    case (.days, false): return String(localized: "Days of practice", bundle: bundle, locale: locale)
    }
  }

  enum PracticeFact: CaseIterable {
    case sessions, minutes, days
  }

  struct PracticeFigure: Hashable {
    let fact: PracticeFact
    let count: Int
  }

  /// A zero is left out rather than printed.
  static func practiceFacts(_ practice: PassportPractice) -> [PracticeFigure] {
    [
      PracticeFigure(fact: .sessions, count: practice.sessions),
      PracticeFigure(fact: .minutes, count: practice.minutes),
      PracticeFigure(fact: .days, count: practice.practiceDays),
    ]
    .filter { $0.count > 0 }
  }

  private static func inflected(_ value: String.LocalizationValue, locale: Locale) -> String {
    let attributed = AttributedString(localized: value, bundle: Bundle.localized(for: locale), locale: locale)
    return String(attributed.characters)
  }
}
