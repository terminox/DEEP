import Testing
import Foundation
@testable import Deep

/// Day keys are the contract with the server: always Gregorian
/// `"YYYY-MM-DD"`, whatever calendar or zone the device is set to.
@MainActor
struct MoodDayTests {
  private static func instant(_ iso: String) -> Date {
    ISO8601DateFormatter().date(from: iso)!
  }

  @Test("A key round-trips through parsing and formatting")
  func keyRoundTrip() {
    let day = MoodDay(key: "2026-10-09")
    #expect(day?.year == 2026)
    #expect(day?.month == 10)
    #expect(day?.day == 9)
    #expect(day?.key == "2026-10-09")
    #expect(MoodDay(year: 7, month: 1, day: 2)?.key == "0007-01-02")
  }

  @Test("Impossible or malformed keys are refused", arguments: [
    "2026-02-30", "2026-13-01", "2026-00-10", "2026-1-09", "26-10-09",
    "2026-10-09T00:00", "", "2026/10/09", "๒๐๒๖-๑๐-๐๙", "2027-02-29",
  ])
  func malformedKeys(_ key: String) {
    #expect(MoodDay(key: key) == nil)
  }

  @Test("A leap day is a real day")
  func leapDay() {
    #expect(MoodDay(key: "2028-02-29") != nil)
  }

  @Test("Days order by the calendar")
  func ordering() {
    let days = ["2026-10-09", "2025-12-31", "2026-01-01", "2026-10-10"].compactMap(MoodDay.init(key:))
    #expect(days.sorted().map(\.key) == ["2025-12-31", "2026-01-01", "2026-10-09", "2026-10-10"])
  }

  @Test("Adding days crosses months and years")
  func addingDays() {
    let day = MoodDay(key: "2026-12-30")!
    #expect(day.adding(days: 2).key == "2027-01-01")
    #expect(day.adding(days: -30).key == "2026-11-30")
    #expect(MoodDay(key: "2028-03-01")!.adding(days: -1).key == "2028-02-29")
  }

  @Test("The weekday follows the Gregorian calendar")
  func weekday() {
    // 9 October 2026 is a Friday.
    #expect(MoodDay(key: "2026-10-09")!.weekday == 6)
    #expect(MoodDay(key: "2026-10-04")!.weekday == 1)
  }

  @Test("Today is the member's local day, across a time-zone boundary")
  func todayAcrossZones() {
    // 20:00 UTC is already the next morning in Bangkok and still the
    // afternoon in Los Angeles.
    let now = Self.instant("2026-10-09T20:00:00Z")
    #expect(MoodDay(containing: now, in: TimeZone(identifier: "UTC")!).key == "2026-10-09")
    #expect(MoodDay(containing: now, in: TimeZone(identifier: "Asia/Bangkok")!).key == "2026-10-10")
    #expect(MoodDay(containing: now, in: TimeZone(identifier: "America/Los_Angeles")!).key == "2026-10-09")
  }

  @Test("A Buddhist-calendar device still makes Gregorian keys")
  func buddhistCalendar() {
    var buddhist = Calendar(identifier: .buddhist)
    buddhist.locale = Locale(identifier: "th_TH")
    buddhist.timeZone = TimeZone(identifier: "Asia/Bangkok")!
    let instant = buddhist.date(from: DateComponents(year: 2569, month: 10, day: 9, hour: 9))!

    let day = MoodDay(containing: instant, in: buddhist.timeZone)
    #expect(day.key == "2026-10-09")
    // Read back with the Buddhist calendar, the key's day is the same day.
    let back = buddhist.dateComponents([.year, .month, .day], from: day.instant(in: buddhist.timeZone))
    #expect(back.year == 2569)
    #expect(back.month == 10)
    #expect(back.day == 9)
  }

  @Test("Midday of a day stays on that day in every zone, even on a DST change")
  func instantStaysOnDay() {
    let day = MoodDay(key: "2026-03-08")!
    for identifier in ["America/New_York", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Asia/Bangkok"] {
      let zone = TimeZone(identifier: identifier)!
      #expect(MoodDay(containing: day.instant(in: zone), in: zone) == day)
    }
  }

  @Test("Encodes as its bare key and refuses a bad one")
  func codable() throws {
    let day = MoodDay(key: "2026-10-09")!
    let data = try JSONEncoder().encode([day])
    #expect(String(decoding: data, as: UTF8.self) == "[\"2026-10-09\"]")
    #expect(try JSONDecoder().decode([MoodDay].self, from: data) == [day])
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode([MoodDay].self, from: Data("[\"2026-02-30\"]".utf8))
    }
  }
}
