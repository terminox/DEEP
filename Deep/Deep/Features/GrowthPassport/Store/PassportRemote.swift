import Foundation

/// The server's `premium_locked` is its own outcome: a lapsed member is shown the
/// DEEP Premium, never "something went wrong".
enum PassportRemoteError: Error, Equatable {
  case premiumLocked
  case rateLimited
  case unavailable
}

@MainActor
protocol PassportRemote: AnyObject {
  func fetchPassport() async throws(PassportRemoteError) -> PassportSnapshot
  /// Idempotent server-side: unchanged content returns the latest issue again.
  func issuePassport(holderName: String) async throws(PassportRemoteError) -> PassportIssue
}

// MARK: - API

@MainActor
final class APIPassportRemote: PassportRemote {
  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func fetchPassport() async throws(PassportRemoteError) -> PassportSnapshot {
    do {
      let dto: PassportResponseDTO = try await client.request("/me/passport")
      return try PassportMapping.snapshot(from: dto)
    } catch {
      throw Self.remoteError(from: error)
    }
  }

  func issuePassport(holderName: String) async throws(PassportRemoteError) -> PassportIssue {
    do {
      let dto: PassportIssueResponseDTO = try await client.request(
        "/me/passport/issues",
        method: "POST",
        body: PassportIssueRequestDTO(holderName: holderName)
      )
      return try PassportMapping.issue(from: dto.issue)
    } catch {
      throw Self.remoteError(from: error)
    }
  }

  static func remoteError(from error: Error) -> PassportRemoteError {
    switch error {
    case APIError.http(403, "premium_locked", _): .premiumLocked
    case APIError.http(429, _, _): .rateLimited
    case let passportError as PassportRemoteError: passportError
    default: .unavailable
    }
  }
}

// MARK: - Wire shapes

struct PassportResponseDTO: Decodable {
  let passport: PassportRecordDTO
  let latestIssue: PassportIssueReferenceDTO?
}

struct PassportIssueResponseDTO: Decodable {
  let issue: PassportIssueDTO
}

struct PassportIssueRequestDTO: Encodable {
  let holderName: String
}

struct PassportIssueReferenceDTO: Decodable {
  let code: String
  let displayCode: String
  let verifyUrl: String
  let issuedAt: String
}

struct PassportIssueDTO: Decodable {
  let code: String
  let displayCode: String
  let verifyUrl: String
  let issuedAt: String
  let passport: PassportRecordDTO
}

struct PassportRecordDTO: Decodable {
  let schemaVersion: Int
  let locale: String
  let timezone: String
  let holder: Holder
  let plants: [Plant]
  let practice: Practice
  let pause: Pause
  let compassion: [Cause]
  let peaceMessages: PeaceMessages

  struct Holder: Decodable {
    let name: String
    let memberSince: String
  }

  struct Plant: Decodable {
    let plantId: String
    let name: String
    let tagline: String
    let palette: String?
    let selected: Bool
    let sunlight: Int
    let nextThreshold: Int?
    let stages: [Stage]
  }

  struct Stage: Decodable {
    let index: Int
    let name: String
    let sunlightRequired: Int
    let reached: Bool
    let reachedOn: String?
    let artUrl: String?
  }

  struct Practice: Decodable {
    let sessions: Int
    let minutes: Int
    let practiceDays: Int
    let firstSessionOn: String?
  }

  struct Pause: Decodable {
    let attended: Int
    let firstOn: String?
  }

  struct Cause: Decodable {
    let causeId: String
    let label: String
    let hearts: Int
    let firstGivenOn: String?
  }

  struct PeaceMessages: Decodable {
    let count: Int
    let firstOn: String?
  }
}

// MARK: - Mapping

/// A record that fails here never reaches a screen half-read.
enum PassportMapping {
  struct Malformed: Error {
    let field: String
  }

  static func snapshot(from dto: PassportResponseDTO) throws -> PassportSnapshot {
    PassportSnapshot(
      passport: try passport(from: dto.passport),
      latestIssue: try dto.latestIssue.map { try reference(from: $0) }
    )
  }

  static func issue(from dto: PassportIssueDTO) throws -> PassportIssue {
    PassportIssue(
      reference: try reference(
        code: dto.code,
        displayCode: dto.displayCode,
        verifyURL: dto.verifyUrl,
        issuedAt: dto.issuedAt
      ),
      passport: try passport(from: dto.passport)
    )
  }

  static func reference(from dto: PassportIssueReferenceDTO) throws -> PassportIssueReference {
    try reference(code: dto.code, displayCode: dto.displayCode, verifyURL: dto.verifyUrl, issuedAt: dto.issuedAt)
  }

  static func passport(from dto: PassportRecordDTO) throws -> GrowthPassport {
    GrowthPassport(
      language: PassportLanguage(rawValue: dto.locale) ?? .english,
      timeZone: dto.timezone,
      holder: PassportHolder(
        name: dto.holder.name,
        memberSince: try day(dto.holder.memberSince, field: "holder.memberSince")
      ),
      plants: try dto.plants.map { try plant(from: $0) },
      practice: PassportPractice(
        sessions: dto.practice.sessions,
        minutes: dto.practice.minutes,
        practiceDays: dto.practice.practiceDays,
        firstSessionOn: try optionalDay(dto.practice.firstSessionOn, field: "practice.firstSessionOn")
      ),
      pause: PassportPause(
        attended: dto.pause.attended,
        firstOn: try optionalDay(dto.pause.firstOn, field: "pause.firstOn")
      ),
      compassion: try dto.compassion.map { cause in
        PassportCause(
          causeID: cause.causeId,
          label: cause.label,
          hearts: cause.hearts,
          firstGivenOn: try optionalDay(cause.firstGivenOn, field: "compassion.firstGivenOn")
        )
      },
      peaceMessages: PassportPeaceMessages(
        count: dto.peaceMessages.count,
        firstOn: try optionalDay(dto.peaceMessages.firstOn, field: "peaceMessages.firstOn")
      )
    )
  }

  private static func plant(from dto: PassportRecordDTO.Plant) throws -> PassportPlant {
    PassportPlant(
      id: dto.plantId,
      name: dto.name,
      tagline: dto.tagline,
      // A palette the app has not met yet still draws, in the default wash.
      palette: dto.palette.flatMap(ArtworkPalette.init(rawValue:)) ?? .mist,
      isSelected: dto.selected,
      sunlight: dto.sunlight,
      nextThreshold: dto.nextThreshold,
      stages: try dto.stages.map { stage in
        PassportStage(
          index: stage.index,
          name: stage.name,
          sunlightRequired: stage.sunlightRequired,
          // `reached` is the truth; the ledger only dates it. A date on a
          // stage still ahead is ignored rather than trusted.
          reach: stage.reached
            ? .reached(on: try optionalDay(stage.reachedOn, field: "stages.reachedOn"))
            : .ahead,
          artURL: stage.artUrl.flatMap(URL.init(string:))
        )
      }
    )
  }

  private static func reference(
    code: String,
    displayCode: String,
    verifyURL: String,
    issuedAt: String
  ) throws -> PassportIssueReference {
    guard let url = URL(string: verifyURL), url.scheme != nil else { throw Malformed(field: "verifyUrl") }
    guard let instant = isoFormatter.date(from: issuedAt) ?? plainISOFormatter.date(from: issuedAt) else {
      throw Malformed(field: "issuedAt")
    }
    return PassportIssueReference(code: code, displayCode: displayCode, verifyURL: url, issuedAt: instant)
  }

  private static func day(_ string: String, field: String) throws -> CalendarDay {
    guard let day = CalendarDay(string) else { throw Malformed(field: field) }
    return day
  }

  private static func optionalDay(_ string: String?, field: String) throws -> CalendarDay? {
    guard let string else { return nil }
    return try day(string, field: field)
  }

  private static let isoFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()

  private static let plainISOFormatter = ISO8601DateFormatter()
}

// MARK: - Mock

#if DEBUG
@MainActor
final class MockPassportRemote: PassportRemote {
  var snapshot: PassportSnapshot
  var fetchFailure: PassportRemoteError?
  var issueFailure: PassportRemoteError?
  var delay: Duration = .zero
  private(set) var issuedNames: [String] = []
  private var issues: [String: PassportIssue] = [:]

  init(snapshot: PassportSnapshot) {
    self.snapshot = snapshot
  }

  convenience init(passport: GrowthPassport) {
    self.init(snapshot: PassportSnapshot(passport: passport, latestIssue: nil))
  }

  func fetchPassport() async throws(PassportRemoteError) -> PassportSnapshot {
    try await pause()
    if let fetchFailure { throw fetchFailure }
    return snapshot
  }

  func issuePassport(holderName: String) async throws(PassportRemoteError) -> PassportIssue {
    try await pause()
    if let issueFailure { throw issueFailure }
    issuedNames.append(holderName)
    if let existing = issues[holderName] { return existing }
    let live = snapshot.passport
    let frozen = GrowthPassport(
      language: live.language,
      timeZone: live.timeZone,
      holder: PassportHolder(name: holderName, memberSince: live.holder.memberSince),
      plants: live.plants,
      practice: live.practice,
      pause: live.pause,
      compassion: live.compassion,
      peaceMessages: live.peaceMessages
    )
    let code = Self.code(index: issues.count)
    let display = stride(from: 0, to: 12, by: 4).map { start in
      let lower = code.index(code.startIndex, offsetBy: start)
      return String(code[lower..<code.index(lower, offsetBy: 4)])
    }.joined(separator: "-")
    let reference = PassportIssueReference(
      code: code,
      displayCode: display,
      verifyURL: URL(string: "https://deeppeace.space/verify/\(display)")!,
      issuedAt: Self.issuedAt
    )
    let issue = PassportIssue(reference: reference, passport: frozen)
    issues[holderName] = issue
    snapshot = PassportSnapshot(passport: snapshot.passport, latestIssue: reference)
    return issue
  }

  private func pause() async throws(PassportRemoteError) {
    guard delay > .zero else { return }
    do { try await Task.sleep(for: delay) } catch { throw .unavailable }
  }

  private static func code(index: Int) -> String {
    ["K7M2Q9XH4TAB", "P3WN8RVC2DKE", "H6TJ4MQB9XSA"][index % 3]
  }

  private static let issuedAt = Date(timeIntervalSince1970: 1_796_285_700)
}
#endif
