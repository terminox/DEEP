import Foundation
import Observation

struct PassportExportFile: Equatable, Identifiable {
  let url: URL
  let issue: PassportIssueReference

  var id: URL { url }
}

enum PassportExportFailure: Equatable {
  case premiumLocked
  case rateLimited
  case unavailable
  case rendering
}

enum PassportExportState: Equatable {
  case editing
  case issuing
  case ready(PassportExportFile)
  case failed(PassportExportFailure)
}

/// The PDF is always drawn from the issue the server answers with, never from
/// the record on screen, so the printed figures are the ones a reader will see
/// when they check the code.
@MainActor
@Observable
final class PassportExportFlow {
  private(set) var state: PassportExportState = .editing

  @ObservationIgnored private let issue: (String) async throws(PassportRemoteError) -> PassportIssue
  @ObservationIgnored private let render: (PassportIssue) async throws -> URL

  init(
    issue: @escaping (String) async throws(PassportRemoteError) -> PassportIssue,
    render: @escaping (PassportIssue) async throws -> URL
  ) {
    self.issue = issue
    self.render = render
  }

  /// The longest name the server accepts.
  static let nameLimit = 60

  static func printedName(_ raw: String) -> String {
    raw.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func isValidName(_ raw: String) -> Bool {
    (1...nameLimit).contains(printedName(raw).count)
  }

  var isIssuing: Bool { state == .issuing }

  func export(holderName raw: String) async {
    guard !isIssuing, Self.isValidName(raw) else { return }
    state = .issuing
    let issued: PassportIssue
    do {
      issued = try await issue(Self.printedName(raw))
    } catch {
      state = Task.isCancelled ? .editing : .failed(Self.failure(from: error))
      return
    }
    do {
      let url = try await render(issued)
      try Task.checkCancellation()
      state = .ready(PassportExportFile(url: url, issue: issued.reference))
    } catch {
      state = Task.isCancelled ? .editing : .failed(.rendering)
    }
  }

  func edit() {
    guard !isIssuing else { return }
    state = .editing
  }

  private static func failure(from error: PassportRemoteError) -> PassportExportFailure {
    switch error {
    case .premiumLocked: .premiumLocked
    case .rateLimited: .rateLimited
    case .unavailable: .unavailable
    }
  }
}
