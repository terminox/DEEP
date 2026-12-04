import SwiftUI
import Observation

/// A reference type injected through the environment, mirroring
/// `PlaylistStore`: the today card, the month card and the day sheet all read
/// one truth, so keeping a day updates the card and its cell at once.
///
/// Two layers: what the server last confirmed (fetches and settled keeps) and
/// the keeps still on their way (at most the latest per day). Views read the
/// pending layer laid over the confirmed one, so a keep shows at once, a
/// refresh landing mid-keep can't make the day vanish, and a refused keep
/// simply reveals the confirmed value again.
///
/// Only confirmed days persist, as one JSON blob, so an offline cold launch
/// opens on the member's month instead of a skeleton. Refresh flags live here
/// rather than in view `@State`: flipping view state that the refreshing body
/// reads cancels the in-flight refresh.
@MainActor
@Observable
final class MoodStore {
  private static let key = "deep.mood.state"

  private var confirmed: [MoodDay: MoodEntry] = [:]
  private var pending: [MoodDay: MoodEntry] = [:]
  private(set) var isRefreshing = false
  /// True only when there is nothing to show *and* the last fetch failed —
  /// a cached month on screen is worth more than an error.
  private(set) var loadFailed = false
  /// False until the first fetch settles, so the card and month can breathe a
  /// skeleton rather than flash an empty month on launch.
  private(set) var hasLoaded = false
  /// The day whose keep the server refused (or that could not be kept), until
  /// the screen has said so and cleared it.
  private(set) var keepFailure: MoodDay?
  /// The member's day, in the zone the server is told about. Stored so views
  /// re-render when it turns over; see `refreshToday()`.
  private(set) var today: MoodDay

  @ObservationIgnored private var refreshQueued = false
  /// Bumped by `resetLocalState()`: any fetch or keep that started before is
  /// another account's answer and is dropped.
  @ObservationIgnored private var session = 0
  /// Keeps that settled while the current fetch was in flight. The fetch may
  /// have read the server before they were stored, so they are laid back over
  /// its answer.
  @ObservationIgnored private var settledDuringFetch: [MoodDay: MoodEntry] = [:]
  /// The latest keep per day: its token, and the task the next keep of that
  /// day waits on, so two keeps of one day reach the server in order.
  @ObservationIgnored private var latestKeep: [MoodDay: (token: Int, task: Task<Void, Never>)] = [:]
  @ObservationIgnored private var nextKeepToken = 0

  @ObservationIgnored private let remote: (any MoodRemote)?
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private let timeZone: () -> TimeZone
  /// The most recent keep round trip — tests await it to make the
  /// reconcile/rollback deterministic.
  @ObservationIgnored private(set) var pendingChange: Task<Void, Never>?

  /// Only a store with a backend keeps a snapshot on disk or listens for the
  /// clock. A store without one is a fixture — previews and tests must neither
  /// read the real member's days nor write over them.
  private var persists: Bool { remote != nil }

  init(
    remote: (any MoodRemote)? = nil,
    defaults: UserDefaults = .standard,
    notificationCenter: NotificationCenter = .default,
    now: @escaping () -> Date = Date.init,
    timeZone: @escaping () -> TimeZone = { .autoupdatingCurrent }
  ) {
    self.remote = remote
    self.defaults = defaults
    self.now = now
    self.timeZone = timeZone
    self.today = MoodDay(containing: now(), in: timeZone())
    guard remote != nil else { return }
    if let data = defaults.data(forKey: Self.key),
       let cached = try? JSONDecoder().decode([MoodEntry].self, from: data) {
      adopt(cached, persist: false)
      hasLoaded = true
    }
    for name in [UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange] {
      notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.refreshToday() }
      }
    }
  }

  // MARK: - Reading

  var entries: [MoodDay: MoodEntry] {
    confirmed.merging(pending) { _, staged in staged }
  }

  func entry(for day: MoodDay) -> MoodEntry? {
    pending[day] ?? confirmed[day]
  }

  var earliestDay: MoodDay? {
    [confirmed.keys.min(), pending.keys.min()].compactMap { $0 }.min()
  }

  /// Re-reads the clock and zone. Called on midnight, a time zone change and
  /// the app coming forward; the last because a suspended app misses the
  /// notifications.
  func refreshToday() {
    let current = MoodDay(containing: now(), in: timeZone())
    if current != today { today = current }
  }

  /// Pulls every entry. Errors are swallowed while something is already on
  /// screen; the next refresh retries. A refresh asked for during another runs
  /// once that one lands.
  func refresh() async {
    guard let remote else { return }
    guard !isRefreshing else {
      refreshQueued = true
      return
    }
    let started = session
    isRefreshing = true
    repeat {
      refreshQueued = false
      settledDuringFetch = [:]
      do {
        let fetched = try await remote.fetchEntries()
        guard started == session else { return }
        loadFailed = false
        withAnimation(.bloom) { adopt(fetched) }
      } catch {
        guard started == session else { return }
        loadFailed = entries.isEmpty
      }
    } while refreshQueued
    isRefreshing = false
    hasLoaded = true
  }

  /// The first look on entering the subtab; later visits keep what is on
  /// screen and leave refreshing to the pull and the foreground seam.
  func refreshIfNeeded() async {
    guard !hasLoaded else { return }
    await refresh()
  }

  // MARK: - Keeping

  /// Keeps a day's colour and words together. Optimistic: the day changes at
  /// once, then the round trip settles it or reveals the confirmed value again.
  /// Days still to come are refused, as the server would, and said so.
  func keep(_ entry: MoodEntry) {
    let day = entry.day
    refreshToday()
    guard day <= today else {
      withAnimation(.exhale) { keepFailure = day }
      return
    }
    keepFailure = nil

    guard let remote else {
      withAnimation(.exhale) { confirmed[day] = entry }
      return
    }

    withAnimation(.exhale) { pending[day] = entry }
    nextKeepToken += 1
    let token = nextKeepToken
    let started = session
    let previous = latestKeep[day]?.task
    let task = Task { [weak self] in
      await previous?.value
      // A later keep of the day replaced this one before it was sent: only the
      // latest value needs to reach the server.
      guard let self, self.session == started, self.latestKeep[day]?.token == token else { return }
      do {
        let settled = try await remote.keep(entry)
        self.settle(settled, token: token, session: started)
      } catch {
        // A request that timed out may still have been stored: ask the server
        // what it holds rather than go on saying it wasn't kept.
        if self.fail(day, token: token, session: started) {
          await self.refresh()
        }
      }
    }
    latestKeep[day] = (token, task)
    pendingChange = task
  }

  func acknowledgeKeepFailure() {
    keepFailure = nil
  }

  /// Forgets the signed-out account's days, so the next member never sees a
  /// previous one's month while their first fetch is in flight.
  func resetLocalState() {
    session += 1
    confirmed = [:]
    pending = [:]
    latestKeep = [:]
    settledDuringFetch = [:]
    refreshQueued = false
    isRefreshing = false
    loadFailed = false
    hasLoaded = false
    keepFailure = nil
    defaults.removeObject(forKey: Self.key)
  }

  // MARK: - Book-keeping

  /// The server stored it, so it is confirmed whether or not a later keep of
  /// the day is still pending over it.
  private func settle(_ settled: MoodEntry, token: Int, session started: Int) {
    guard started == session else { return }
    let day = settled.day
    settledDuringFetch[day] = settled
    withAnimation(.exhale) {
      confirmed[day] = settled
      if latestKeep[day]?.token == token {
        pending[day] = nil
        latestKeep[day] = nil
      }
    }
    save()
  }

  /// Only the latest keep of a day speaks for it: an older one failing under a
  /// newer one changes nothing.
  private func fail(_ day: MoodDay, token: Int, session started: Int) -> Bool {
    guard started == session, latestKeep[day]?.token == token else { return false }
    withAnimation(.exhale) {
      pending[day] = nil
      latestKeep[day] = nil
      keepFailure = day
    }
    return true
  }

  private func adopt(_ fetched: [MoodEntry], persist: Bool = true) {
    var next = Dictionary(fetched.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
    next.merge(settledDuringFetch) { _, settled in settled }
    confirmed = next
    if persist { save() }
  }

  private func save() {
    guard persists else { return }
    let ordered = confirmed.values.sorted { $0.day < $1.day }
    if let data = try? JSONEncoder().encode(ordered) {
      defaults.set(data, forKey: Self.key)
    }
  }
}

extension MoodStore {
  static var sample: MoodStore {
    let store = MoodStore()
    store.adopt(MoodFixtures.entries(before: store.today), persist: false)
    store.hasLoaded = true
    return store
  }

  static var keptToday: MoodStore {
    let store = MoodStore()
    let today = MoodEntry(day: store.today, tone: .light, note: "walked home in the rain")
    store.adopt(MoodFixtures.entries(before: store.today) + [today], persist: false)
    store.hasLoaded = true
    return store
  }

  static var empty: MoodStore {
    let store = MoodStore()
    store.hasLoaded = true
    return store
  }

  static var loading: MoodStore {
    MoodStore()
  }

  static var failed: MoodStore {
    let store = MoodStore()
    store.loadFailed = true
    store.hasLoaded = true
    return store
  }
}

extension EnvironmentValues {
  /// The member's kept days. `AppRootView` and the tab shell inject the live
  /// store; the default keeps previews hermetic.
  @Entry var moodStore: MoodStore = MoodStore()
}
