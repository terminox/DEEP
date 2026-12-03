import Foundation

/// The backend seam for the mood check-in. `MoodStore` depends on this so
/// previews and tests run against `MockMoodRemote` with no network — the
/// `PlaylistRemote` pattern.
@MainActor
protocol MoodRemote: AnyObject {
  /// Every entry the member kept, in one call: one small row per day.
  func fetchEntries() async throws -> [MoodEntry]
  /// Keeps a day's colour and words together, replacing what was there.
  /// Idempotent server-side; answers with the entry as stored.
  func keep(_ entry: MoodEntry) async throws -> MoodEntry
}

// MARK: - API

@MainActor
final class APIMoodRemote: MoodRemote {
  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func fetchEntries() async throws -> [MoodEntry] {
    let dto: MoodEntriesResponseDTO = try await client.request("/me/moods")
    return dto.entries.compactMap(Self.entry(from:))
  }

  func keep(_ entry: MoodEntry) async throws -> MoodEntry {
    let dto: MoodEntryResponseDTO = try await client.request(
      "/me/moods/\(entry.day.key)",
      method: "PUT",
      body: KeepMoodRequestDTO(tone: entry.tone.rawValue, note: entry.note)
    )
    guard let settled = Self.entry(from: dto.entry) else {
      throw APIError.decoding("Unreadable mood entry")
    }
    return settled
  }

  static func entry(from dto: MoodEntryDTO) -> MoodEntry? {
    guard let day = MoodDay(key: dto.dayKey), let tone = MoodTone(rawValue: dto.tone) else {
      return nil
    }
    return MoodEntry(day: day, tone: tone, note: dto.note)
  }
}

// MARK: - Mock

/// Hermetic stand-in for previews and tests: an in-memory journal that behaves
/// like the server (a keep replaces the day), with failure switches for the
/// rollback paths, and a gate that holds each call until the test releases it.
@MainActor
final class MockMoodRemote: MoodRemote {
  struct Failure: Error {}

  enum Call: Equatable {
    case fetch
    case keep
  }

  var entries: [MoodEntry]
  var failsFetch = false
  var failsKeep = false
  /// While true, every call waits at the gate until `release(_:failing:)`.
  var isGated = false
  private(set) var keepRequests: [MoodEntry] = []
  private var held: [(call: Call, resume: CheckedContinuation<Bool, Never>)] = []

  init(entries: [MoodEntry] = []) {
    self.entries = entries
  }

  func fetchEntries() async throws -> [MoodEntry] {
    // Read when the request arrives, as a server would, not when it answers.
    let snapshot = entries.sorted { $0.day < $1.day }
    if await gate(.fetch) || failsFetch { throw Failure() }
    return snapshot
  }

  func keep(_ entry: MoodEntry) async throws -> MoodEntry {
    keepRequests.append(entry)
    if await gate(.keep) || failsKeep { throw Failure() }
    entries.removeAll { $0.day == entry.day }
    entries.append(entry)
    return entry
  }

  func heldCount(_ call: Call) -> Int {
    held.filter { $0.call == call }.count
  }

  func waitUntilHeld(_ call: Call, count: Int = 1) async {
    var spins = 0
    while heldCount(call) < count, spins < 10_000 {
      spins += 1
      await Task.yield()
    }
  }

  /// Lets the oldest held `call` answer, or throw when `failing`.
  func release(_ call: Call, failing: Bool = false) {
    guard let index = held.firstIndex(where: { $0.call == call }) else { return }
    held.remove(at: index).resume.resume(returning: failing)
  }

  private func gate(_ call: Call) async -> Bool {
    guard isGated else { return false }
    return await withCheckedContinuation { held.append((call, $0)) }
  }
}
