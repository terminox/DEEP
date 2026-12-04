import Testing
import Foundation
import UIKit
@testable import Deep

@MainActor
struct MoodStoreTests {
  private static let now = ISO8601DateFormatter().date(from: "2026-10-09T12:00:00Z")!
  private static let utc = TimeZone(identifier: "UTC")!
  private static let today = MoodDay(key: "2026-10-09")!

  private static func makeSuite() -> (defaults: UserDefaults, name: String) {
    let name = "DeepTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return (defaults, name)
  }

  private static func makeStore(
    remote: MockMoodRemote,
    defaults: UserDefaults
  ) -> MoodStore {
    MoodStore(
      remote: remote,
      defaults: defaults,
      notificationCenter: NotificationCenter(),
      now: { now },
      timeZone: { utc }
    )
  }

  private static func cachedCount(in defaults: UserDefaults) -> Int {
    guard let data = defaults.data(forKey: "deep.mood.state"),
          let cached = try? JSONDecoder().decode([MoodEntry].self, from: data)
    else { return 0 }
    return cached.count
  }

  private static var seeded: [MoodEntry] { MoodFixtures.entries(before: today) }

  // MARK: - Loading

  @Test("Today comes from the injected clock and zone")
  func todayIsInjected() {
    let store = MoodStore(now: { Self.now }, timeZone: { TimeZone(identifier: "Pacific/Kiritimati")! })
    // UTC+14: midday UTC is already the next day.
    #expect(store.today.key == "2026-10-10")
  }

  @Test("Refresh adopts every entry, keyed by day")
  func refreshAdopts() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let store = Self.makeStore(remote: MockMoodRemote(entries: Self.seeded), defaults: defaults)
    #expect(!store.hasLoaded)

    await store.refresh()
    #expect(store.hasLoaded)
    #expect(!store.loadFailed)
    #expect(store.entries.count == Self.seeded.count)
    let first = Self.seeded[0]
    #expect(store.entry(for: first.day) == first)
    #expect(store.earliestDay == first.day)
    #expect(store.entry(for: Self.today) == nil)
  }

  @Test("A failed first load asks to be retried and shows no days")
  func failedFirstLoad() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    remote.failsFetch = true
    let store = Self.makeStore(remote: remote, defaults: defaults)

    await store.refresh()
    #expect(store.hasLoaded)
    #expect(store.loadFailed)
    #expect(store.entries.isEmpty)

    remote.failsFetch = false
    await store.refresh()
    #expect(!store.loadFailed)
    #expect(store.entries.count == Self.seeded.count)
  }

  @Test("A failed refresh keeps the days already on screen")
  func failedRefreshKeepsDays() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()

    remote.failsFetch = true
    await store.refresh()
    #expect(!store.loadFailed)
    #expect(store.entries.count == Self.seeded.count)
  }

  @Test("refreshIfNeeded fetches once")
  func refreshIfNeeded() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: [])
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refreshIfNeeded()
    #expect(store.hasLoaded)

    remote.entries = Self.seeded
    await store.refreshIfNeeded()
    #expect(store.entries.isEmpty)
  }

  // MARK: - Keeping

  @Test("A keep shows at once and settles with the server")
  func optimisticKeep() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()

    let entry = MoodEntry(day: Self.today, tone: .light, note: "walked home in the rain")
    store.keep(entry)
    #expect(store.entry(for: Self.today) == entry)

    await store.pendingChange?.value
    #expect(store.entry(for: Self.today) == entry)
    #expect(remote.entries.contains(entry))
    #expect(store.keepFailure == nil)
  }

  @Test("A refused keep puts the day back as it was and says so")
  func rollback() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()

    let kept = Self.seeded.last!
    remote.failsKeep = true
    store.keep(MoodEntry(day: kept.day, tone: .bright, note: nil))
    #expect(store.entry(for: kept.day)?.tone == .bright)

    await store.pendingChange?.value
    #expect(store.entry(for: kept.day) == kept)
    #expect(store.keepFailure == kept.day)

    store.keep(MoodEntry(day: Self.today, tone: .steady))
    await store.pendingChange?.value
    #expect(store.entry(for: Self.today) == nil)

    store.acknowledgeKeepFailure()
    #expect(store.keepFailure == nil)
  }

  @Test("A day still to come can't be kept, and the screen is told")
  func futureRefused() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote()
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()

    let tomorrow = Self.today.adding(days: 1)
    store.keep(MoodEntry(day: tomorrow, tone: .bright))
    #expect(store.entries.isEmpty)
    #expect(store.pendingChange == nil)
    #expect(remote.keepRequests.isEmpty)
    #expect(store.keepFailure == tomorrow)
  }

  // MARK: - Races

  @Test("A refresh landing mid-keep keeps the day on screen, and the settled keep wins")
  func refreshMidKeep() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()
    remote.isGated = true

    let entry = MoodEntry(day: Self.today, tone: .light, note: "rain")
    store.keep(entry)
    await remote.waitUntilHeld(.keep)

    let refreshing = Task { await store.refresh() }
    await remote.waitUntilHeld(.fetch)
    remote.release(.fetch)
    await refreshing.value
    #expect(store.entry(for: Self.today) == entry)

    remote.release(.keep)
    await store.pendingChange?.value
    #expect(store.entry(for: Self.today) == entry)
    #expect(Self.cachedCount(in: defaults) == Self.seeded.count + 1)
  }

  @Test("A fetch that read the server before a keep settled doesn't erase it")
  func staleFetchAfterSettle() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()
    remote.isGated = true

    let refreshing = Task { await store.refresh() }
    await remote.waitUntilHeld(.fetch)
    let entry = MoodEntry(day: Self.today, tone: .bright)
    store.keep(entry)
    await remote.waitUntilHeld(.keep)
    remote.release(.keep)
    await store.pendingChange?.value

    remote.release(.fetch)
    await refreshing.value
    #expect(store.entry(for: Self.today) == entry)
  }

  @Test("Two keeps of one day that both fail reveal what the server confirmed")
  func twoKeepsBothFail() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()
    remote.isGated = true

    let confirmed = Self.seeded.last!
    let first = MoodEntry(day: confirmed.day, tone: .bright)
    let second = MoodEntry(day: confirmed.day, tone: .heavy, note: "changed my mind")
    store.keep(first)
    await remote.waitUntilHeld(.keep)
    store.keep(second)
    #expect(store.entry(for: confirmed.day) == second)

    remote.release(.keep, failing: true)
    await remote.waitUntilHeld(.keep)
    #expect(store.entry(for: confirmed.day) == second)
    #expect(store.keepFailure == nil)

    remote.release(.keep, failing: true)
    await remote.waitUntilHeld(.fetch)
    remote.release(.fetch)
    await store.pendingChange?.value
    #expect(store.entry(for: confirmed.day) == confirmed)
    #expect(store.keepFailure == confirmed.day)

    store.keep(MoodEntry(day: Self.today, tone: .steady))
    await remote.waitUntilHeld(.keep)
    store.keep(MoodEntry(day: Self.today, tone: .light))
    remote.release(.keep, failing: true)
    await remote.waitUntilHeld(.keep)
    remote.release(.keep, failing: true)
    await remote.waitUntilHeld(.fetch)
    remote.release(.fetch)
    await store.pendingChange?.value
    #expect(store.entry(for: Self.today) == nil)
  }

  @Test("A failed keep asks the server what it holds, once, and shows that")
  func failedKeepRefreshes() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()
    remote.isGated = true

    // The server stores the keep, but the answer never arrives.
    let entry = MoodEntry(day: Self.today, tone: .light, note: "rain")
    store.keep(entry)
    await remote.waitUntilHeld(.keep)
    remote.entries.append(entry)
    remote.release(.keep, failing: true)
    await remote.waitUntilHeld(.fetch)
    #expect(store.entry(for: Self.today) == nil)
    #expect(store.keepFailure == Self.today)

    remote.release(.fetch)
    await store.pendingChange?.value
    #expect(store.entry(for: Self.today) == entry)
    #expect(Self.cachedCount(in: defaults) == Self.seeded.count + 1)

    // When the refresh fails too, the store gives up rather than retrying.
    let day = Self.today.adding(days: -1)
    store.keep(MoodEntry(day: day, tone: .heavy))
    await remote.waitUntilHeld(.keep)
    remote.release(.keep, failing: true)
    await remote.waitUntilHeld(.fetch)
    remote.release(.fetch, failing: true)
    await store.pendingChange?.value
    for _ in 0..<100 { await Task.yield() }
    #expect(remote.heldCount(.fetch) == 0)
    #expect(remote.heldCount(.keep) == 0)
    #expect(remote.keepRequests.count == 2)
    #expect(store.entry(for: day) == Self.seeded.first { $0.day == day })
    #expect(!store.isRefreshing)
  }

  @Test("Two keeps of one day that both succeed reach the server in order and end on the second")
  func twoKeepsBothSucceed() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()
    remote.isGated = true

    let first = MoodEntry(day: Self.today, tone: .tender)
    let second = MoodEntry(day: Self.today, tone: .bright, note: "better by evening")
    store.keep(first)
    await remote.waitUntilHeld(.keep)
    store.keep(second)
    #expect(remote.keepRequests == [first])
    remote.release(.keep)
    await remote.waitUntilHeld(.keep)
    #expect(remote.keepRequests == [first, second])
    #expect(store.entry(for: Self.today) == second)

    remote.release(.keep)
    await store.pendingChange?.value
    #expect(store.entry(for: Self.today) == second)
    #expect(remote.entries.contains(second))
    #expect(!remote.entries.contains(first))
    #expect(store.keepFailure == nil)

    // Keeps queued behind one in flight collapse to the latest.
    let third = MoodEntry(day: Self.today, tone: .steady)
    let fourth = MoodEntry(day: Self.today, tone: .light)
    let fifth = MoodEntry(day: Self.today, tone: .tender, note: "settled")
    store.keep(third)
    await remote.waitUntilHeld(.keep)
    store.keep(fourth)
    store.keep(fifth)
    remote.release(.keep)
    await remote.waitUntilHeld(.keep)
    remote.release(.keep)
    await store.pendingChange?.value
    #expect(remote.keepRequests == [first, second, third, fifth])
    #expect(store.entry(for: Self.today) == fifth)
  }

  @Test("Signing out during a refresh drops its answer, on screen and on disk")
  func resetDuringRefresh() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    remote.isGated = true
    let store = Self.makeStore(remote: remote, defaults: defaults)

    let refreshing = Task { await store.refresh() }
    await remote.waitUntilHeld(.fetch)
    store.resetLocalState()
    remote.release(.fetch)
    await refreshing.value

    #expect(store.entries.isEmpty)
    #expect(!store.hasLoaded)
    #expect(!store.isRefreshing)
    #expect(Self.cachedCount(in: defaults) == 0)
  }

  @Test("Signing out during a keep drops its answer, on screen and on disk")
  func resetDuringKeep() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    let store = Self.makeStore(remote: remote, defaults: defaults)
    await store.refresh()
    remote.isGated = true

    store.keep(MoodEntry(day: Self.today, tone: .light))
    await remote.waitUntilHeld(.keep)
    store.resetLocalState()
    #expect(store.entries.isEmpty)

    remote.release(.keep)
    await store.pendingChange?.value
    #expect(store.entries.isEmpty)
    #expect(store.keepFailure == nil)
    #expect(Self.cachedCount(in: defaults) == 0)

    // A refused keep from the old account says nothing to the new one.
    store.keep(MoodEntry(day: Self.today, tone: .heavy))
    await remote.waitUntilHeld(.keep)
    store.resetLocalState()
    remote.release(.keep, failing: true)
    await store.pendingChange?.value
    #expect(store.keepFailure == nil)
    #expect(store.entries.isEmpty)
  }

  @Test("A refused keep before the first load leaves nothing of its own behind")
  func failedKeepBeforeLoad() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let remote = MockMoodRemote(entries: Self.seeded)
    remote.failsKeep = true
    let store = Self.makeStore(remote: remote, defaults: defaults)
    #expect(!store.hasLoaded)

    store.keep(MoodEntry(day: Self.today, tone: .bright))
    #expect(store.entry(for: Self.today)?.tone == .bright)
    await store.pendingChange?.value

    #expect(store.entry(for: Self.today) == nil)
    #expect(store.keepFailure == Self.today)
    #expect(store.entries.count == Self.seeded.count)
    #expect(Self.cachedCount(in: defaults) == Self.seeded.count)
  }

  // MARK: - Today

  @Test("Today turns over at midnight, and on a zone change, once it is signalled")
  func todayAdvances() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let center = NotificationCenter()
    var clock = ISO8601DateFormatter().date(from: "2026-10-31T23:59:00Z")!
    let store = MoodStore(
      remote: MockMoodRemote(),
      defaults: defaults,
      notificationCenter: center,
      now: { clock },
      timeZone: { Self.utc }
    )
    let halloween = MoodDay(key: "2026-10-31")!
    #expect(store.today == halloween)

    clock = clock.addingTimeInterval(120)
    #expect(store.today == halloween)
    center.post(name: UIApplication.significantTimeChangeNotification, object: nil)

    let november = MoodDay(key: "2026-11-01")!
    #expect(store.today == november)
    let bounds = MoodMonth.pagingBounds(earliest: store.earliestDay, today: store.today)
    #expect(bounds.upperBound == MoodMonthKey(year: 2026, month: 11))
    let month = MoodMonth(bounds.upperBound, firstWeekday: 1, today: store.today)
    #expect(month.weeks.joined().contains(.today(november)))
    let october = MoodMonth(MoodMonthKey(year: 2026, month: 10), firstWeekday: 1, today: store.today)
    #expect(october.weeks.joined().contains(.past(halloween)))

    clock = ISO8601DateFormatter().date(from: "2026-11-01T12:00:00Z")!
    var zone = Self.utc
    let zoned = MoodStore(
      remote: MockMoodRemote(),
      defaults: defaults,
      notificationCenter: center,
      now: { clock },
      timeZone: { zone }
    )
    zone = TimeZone(identifier: "Pacific/Kiritimati")!
    center.post(name: .NSSystemTimeZoneDidChange, object: nil)
    #expect(zoned.today == MoodDay(key: "2026-11-02")!)
  }

  // MARK: - Persistence

  @Test("Kept days survive a cold launch, including an optimistic keep")
  func cacheRoundTrip() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let store = Self.makeStore(remote: MockMoodRemote(entries: Self.seeded), defaults: defaults)
    await store.refresh()
    let entry = MoodEntry(day: Self.today, tone: .tender, note: "a slow morning")
    store.keep(entry)
    await store.pendingChange?.value

    let cold = Self.makeStore(remote: MockMoodRemote(), defaults: defaults)
    #expect(cold.hasLoaded)
    #expect(cold.entries.count == Self.seeded.count + 1)
    #expect(cold.entry(for: Self.today) == entry)
  }

  @Test("A store without a backend never touches the saved days")
  func fixtureDoesNotPersist() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let live = Self.makeStore(remote: MockMoodRemote(entries: Self.seeded), defaults: defaults)
    await live.refresh()

    let fixture = MoodStore(defaults: defaults, now: { Self.now }, timeZone: { Self.utc })
    #expect(fixture.entries.isEmpty)
    fixture.keep(MoodEntry(day: Self.today, tone: .light))

    let cold = Self.makeStore(remote: MockMoodRemote(), defaults: defaults)
    #expect(cold.entries.count == Self.seeded.count)
    #expect(cold.entry(for: Self.today) == nil)
  }

  @Test("Signing out forgets the days, on screen and on disk")
  func resetOnSignOut() async {
    let (defaults, name) = Self.makeSuite()
    defer { defaults.removePersistentDomain(forName: name) }

    let store = Self.makeStore(remote: MockMoodRemote(entries: Self.seeded), defaults: defaults)
    await store.refresh()

    store.resetLocalState()
    #expect(store.entries.isEmpty)
    #expect(!store.hasLoaded)
    #expect(!store.loadFailed)

    let next = Self.makeStore(remote: MockMoodRemote(), defaults: defaults)
    #expect(next.entries.isEmpty)
    #expect(!next.hasLoaded)
  }

  // MARK: - Wire

  @Test("Wire entries map to days, dropping ones this build can't read")
  func wireMapping() {
    let good = MoodEntryDTO(dayKey: "2026-10-09", tone: "light", note: "rain", updatedAt: nil)
    #expect(APIMoodRemote.entry(from: good) == MoodEntry(day: Self.today, tone: .light, note: "rain"))
    #expect(APIMoodRemote.entry(from: MoodEntryDTO(dayKey: "2026-10-09", tone: "grey", note: nil, updatedAt: nil)) == nil)
    #expect(APIMoodRemote.entry(from: MoodEntryDTO(dayKey: "2026-02-30", tone: "light", note: nil, updatedAt: nil)) == nil)
  }

  @Test("A keep always sends the note, as null when there are no words")
  func keepBodyEncoding() throws {
    let empty = try JSONEncoder().encode(KeepMoodRequestDTO(tone: "heavy", note: nil))
    let object = try JSONSerialization.jsonObject(with: empty) as? [String: Any]
    #expect(object?["tone"] as? String == "heavy")
    #expect(object?.keys.contains("note") == true)
    #expect(object?["note"] is NSNull)
  }
}
