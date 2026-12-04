import Foundation

struct MoodDraft: Equatable {
  enum Phase: Equatable {
    case reading
    case editing
  }

  enum Question: Equatable {
    case today
    case pastDay
  }

  let day: MoodDay
  let isToday: Bool
  private(set) var saved: MoodEntry?
  private(set) var tone: MoodTone?
  private(set) var text: String
  private(set) var phase: Phase

  init(day: MoodDay, isToday: Bool, saved: MoodEntry?) {
    self.day = day
    self.isToday = isToday
    self.saved = saved
    self.tone = saved?.tone
    self.text = saved?.note ?? ""
    self.phase = saved?.note == nil ? .editing : .reading
  }

  mutating func stage(_ tone: MoodTone) {
    self.tone = tone
  }

  mutating func write(_ text: String) {
    self.text = MoodNote.capped(text)
  }

  mutating func beginEditing() {
    phase = .editing
  }

  /// The store's value for the day moved while the sheet was open (a keep was
  /// refused and rolled back, or a refresh landed). Only what counts as kept
  /// follows it; what is on screen stays, so a refused value can be kept again.
  mutating func follow(saved: MoodEntry?) {
    self.saved = saved
  }

  var note: String? { MoodNote.normalized(text) }

  var canKeep: Bool {
    guard let tone else { return false }
    return tone != saved?.tone || note != saved?.note
  }

  var isWordsEnabled: Bool { tone != nil }

  /// Stays while a colour is staged, so the tones don't jump under the finger.
  var question: Question? {
    guard saved == nil else { return nil }
    return isToday ? .today : .pastDay
  }

  var entry: MoodEntry? {
    guard canKeep, let tone else { return nil }
    return MoodEntry(day: day, tone: tone, note: note)
  }
}
