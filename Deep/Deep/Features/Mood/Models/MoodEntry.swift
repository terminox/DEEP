import Foundation

struct MoodEntry: Hashable, Codable, Sendable {
  let day: MoodDay
  let tone: MoodTone
  let note: String?

  init(day: MoodDay, tone: MoodTone, note: String? = nil) {
    self.day = day
    self.tone = tone
    self.note = MoodNote.normalized(note)
  }
}

/// The rules the server applies to a note (`deep-api` `moodDay.ts`), applied
/// here first so what the member sees kept is exactly what is stored.
enum MoodNote {
  /// Counted in Unicode scalars, as the server's `Array.from(note).length`
  /// counts code points.
  static let limit = 1000

  static func normalized(_ text: String?) -> String? {
    guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
          !trimmed.isEmpty
    else { return nil }
    return trimmed
  }

  /// `text` held to the limit while typing, cut on a whole character so an
  /// emoji is never split.
  static func capped(_ text: String) -> String {
    guard text.unicodeScalars.count > limit else { return text }
    var kept = ""
    var scalars = 0
    for character in text {
      let size = character.unicodeScalars.count
      guard scalars + size <= limit else { break }
      kept.append(character)
      scalars += size
    }
    return kept
  }
}
