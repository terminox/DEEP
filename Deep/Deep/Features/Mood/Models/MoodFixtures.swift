import Foundation

/// Kept days for previews and tests, laid out backwards from a given today so
/// the month card always has something to show whatever the date.
///
/// Spread over three months with gaps, runs and a few words here and there:
/// a journal that was filled in every day would hide every empty-cell bug.
enum MoodFixtures {
  /// Day offsets before today, paired with a tone and sometimes words. Today
  /// itself is left open so the card shows its question.
  private static let pattern: [(offset: Int, tone: MoodTone, note: String?)] = [
    (1, .steady, nil),
    (2, .tender, "Slept badly and carried it all morning, then the walk by the water helped more than I expected."),
    (3, .light, nil),
    (5, .bright, "Lunch outside with my sister."),
    (6, .steady, nil),
    (7, .heavy, nil),
    (10, .tender, nil),
    (11, .steady, "walked home in the rain"),
    (12, .light, nil),
    (16, .heavy, nil),
    (17, .heavy, "A long day. Glad it's over."),
    (18, .tender, nil),
    (24, .bright, nil),
    (25, .light, nil),
    (31, .steady, nil),
    (33, .tender, nil),
    (34, .heavy, nil),
    (40, .light, "Quiet morning, coffee on the step."),
    (41, .bright, nil),
    (48, .steady, nil),
    (55, .tender, nil),
    (62, .heavy, nil),
    (63, .steady, nil),
  ]

  static func entries(before today: MoodDay) -> [MoodEntry] {
    pattern
      .map { MoodEntry(day: today.adding(days: -$0.offset), tone: $0.tone, note: $0.note) }
      .sorted { $0.day < $1.day }
  }
}
