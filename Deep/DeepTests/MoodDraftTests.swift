import Testing
import Foundation
@testable import Deep

@MainActor
struct MoodDraftTests {
  private static let day = MoodDay(key: "2026-10-09")!

  private static func fresh(isToday: Bool = true) -> MoodDraft {
    MoodDraft(day: day, isToday: isToday, saved: nil)
  }

  private static func saved(_ tone: MoodTone, note: String?) -> MoodDraft {
    MoodDraft(day: day, isToday: true, saved: MoodEntry(day: day, tone: tone, note: note))
  }

  @Test("An open day asks its question and has nothing to keep")
  func openDay() {
    let draft = Self.fresh()
    #expect(!draft.canKeep)
    #expect(!draft.isWordsEnabled)
    #expect(draft.question == .today)
    #expect(draft.phase == .editing)
    #expect(draft.entry == nil)
    #expect(Self.fresh(isToday: false).question == .pastDay)
  }

  @Test("Words wait for a colour, and the question stays once one is staged")
  func stagingAColour() {
    var draft = Self.fresh()
    draft.write("walked home in the rain")
    #expect(!draft.canKeep)

    draft.stage(.light)
    #expect(draft.canKeep)
    #expect(draft.isWordsEnabled)
    #expect(draft.question == .today)
    #expect(draft.entry == MoodEntry(day: Self.day, tone: .light, note: "walked home in the rain"))
  }

  @Test("A kept day with words opens read-first with no question")
  func keptWithWords() {
    let draft = Self.saved(.light, note: "walked home in the rain")
    #expect(draft.phase == .reading)
    #expect(draft.question == nil)
    #expect(draft.tone == .light)
    #expect(draft.text == "walked home in the rain")
    #expect(!draft.canKeep)
  }

  @Test("A kept day without words opens ready to write")
  func keptWithoutWords() {
    var draft = Self.saved(.heavy, note: nil)
    #expect(draft.phase == .editing)
    #expect(draft.isWordsEnabled)
    #expect(!draft.canKeep)
    draft.write("  ")
    #expect(!draft.canKeep)
    draft.write("a little lighter by evening")
    #expect(draft.canKeep)
  }

  @Test("Keep it is live only when something differs from what is kept")
  func canKeepTracksDifference() {
    var draft = Self.saved(.light, note: "walked home in the rain")
    draft.beginEditing()
    #expect(draft.phase == .editing)

    draft.write("  walked home in the rain \n")
    #expect(!draft.canKeep)

    draft.stage(.bright)
    #expect(draft.canKeep)
    draft.stage(.light)
    #expect(!draft.canKeep)

    draft.write("")
    #expect(draft.canKeep)
    #expect(draft.entry?.note == nil)
  }

  @Test("A keep rolled back under an open sheet can be kept again, as staged")
  func followsRolledBackValue() {
    let refused = MoodEntry(day: Self.day, tone: .bright, note: "a good day")
    var draft = Self.saved(refused.tone, note: refused.note)
    #expect(!draft.canKeep)

    draft.follow(saved: nil)
    #expect(draft.tone == .bright)
    #expect(draft.text == "a good day")
    #expect(draft.canKeep)
    #expect(draft.entry == refused)

    draft.follow(saved: refused)
    #expect(!draft.canKeep)
  }

  @Test("Words are normalized like the server: trimmed, empty means none")
  func normalization() {
    #expect(MoodNote.normalized("  hello \n") == "hello")
    #expect(MoodNote.normalized(" \n\t ") == nil)
    #expect(MoodNote.normalized(nil) == nil)
    #expect(MoodEntry(day: Self.day, tone: .steady, note: "   ").note == nil)
  }

  @Test("Typing stops at the server's limit without splitting a character")
  func noteLimit() {
    var draft = Self.fresh()
    draft.stage(.tender)
    draft.write(String(repeating: "a", count: MoodNote.limit + 20))
    #expect(draft.text.unicodeScalars.count == MoodNote.limit)

    // A family emoji is one character of several scalars: it fits whole or not
    // at all.
    let family = "👨‍👩‍👧"
    draft.write(String(repeating: "a", count: MoodNote.limit - 2) + family)
    #expect(draft.text == String(repeating: "a", count: MoodNote.limit - 2))
    #expect(draft.text.unicodeScalars.count <= MoodNote.limit)
  }
}
