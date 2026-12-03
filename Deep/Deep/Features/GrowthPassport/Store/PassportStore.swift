import SwiftUI
import Observation

enum PassportLoadFailure: Equatable {
  case premiumLocked
  case unavailable
}

enum PassportLoadState: Equatable {
  case loading
  case loaded(PassportSnapshot)
  case failed(PassportLoadFailure)
}

/// Not persisted: the record is DEEP Premium content built fresh by the
/// server, and a stale copy on disk would outlive a lapsed membership. A
/// passport already on screen stays there while a refresh is in flight, and
/// through a refresh that fails for a reason other than the membership.
@MainActor
@Observable
final class PassportStore {
  private(set) var state: PassportLoadState = .loading

  @ObservationIgnored private let remote: (any PassportRemote)?
  @ObservationIgnored private var isFetching = false
  /// Set when a load was asked for during another; it runs once that lands,
  /// so an answer that predates a purchase is never the last word.
  @ObservationIgnored private var fetchQueued = false

  init(remote: (any PassportRemote)?) {
    self.remote = remote
  }

  var snapshot: PassportSnapshot? {
    if case .loaded(let snapshot) = state { return snapshot }
    return nil
  }

  func load() async {
    guard let remote else { return }
    guard !isFetching else {
      fetchQueued = true
      return
    }
    isFetching = true
    defer { isFetching = false }
    if case .failed = state { state = .loading }
    repeat {
      fetchQueued = false
      do {
        state = .loaded(try await remote.fetchPassport())
      } catch .premiumLocked {
        state = .failed(.premiumLocked)
      } catch {
        if snapshot == nil { state = .failed(.unavailable) }
      }
    } while fetchQueued
  }

  func issue(holderName: String) async throws(PassportRemoteError) -> PassportIssue {
    guard let remote else { throw .unavailable }
    let issue: PassportIssue
    do {
      issue = try await remote.issuePassport(holderName: holderName)
    } catch {
      if error == .premiumLocked { state = .failed(.premiumLocked) }
      throw error
    }
    if let snapshot {
      state = .loaded(PassportSnapshot(passport: snapshot.passport, latestIssue: issue.reference))
    }
    return issue
  }

  /// Forgets the signed-out member's passport, so the next one never sees it.
  func resetLocalState() {
    state = .loading
  }
}

#if DEBUG
extension PassportStore {
  static func loaded(_ passport: GrowthPassport, latestIssue: PassportIssueReference? = nil) -> PassportStore {
    let snapshot = PassportSnapshot(passport: passport, latestIssue: latestIssue)
    let store = PassportStore(remote: MockPassportRemote(snapshot: snapshot))
    store.state = .loaded(snapshot)
    return store
  }

  static var loading: PassportStore {
    PassportStore(remote: nil)
  }

  static func failed(_ failure: PassportLoadFailure) -> PassportStore {
    let remote = MockPassportRemote(passport: .sixMonths)
    remote.fetchFailure = failure == .premiumLocked ? .premiumLocked : .unavailable
    let store = PassportStore(remote: remote)
    store.state = .failed(failure)
    return store
  }
}
#endif

extension EnvironmentValues {
  @Entry var passportStore = PassportStore(remote: nil)
}
