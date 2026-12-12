import Foundation
import Observation

/// `AccountStore` backed by the DEEP backend. Auth calls go through `APIClient`,
/// which persists the rotating token pair in the Keychain; this store keeps only
/// the (non-secret) `Account` identity for the UI — mirrored into `UserDefaults`
/// so an offline launch can restore the signed-in shell without the network.
@MainActor
@Observable
final class APIAccountStore: AccountStore {
  private static let cachedAccountKey = "deep.account.cached"

  private(set) var account: Account?
  private(set) var isRestoring = false

  /// Hears the signed-in DEEP user id whenever it is established (sign-up,
  /// login, launch) and `nil` whenever it ends (logout, deletion, a rejected
  /// session). The composition root points it at the subscription store, so
  /// this store never learns that RevenueCat exists.
  @ObservationIgnored var identitySink: (@MainActor (String?) -> Void)?

  /// Hears the DEEP Premium answer the server sends beside the account on
  /// `/me`, sign-up and login, after `identitySink` has heard who it is for.
  /// Passed along unread: the composition root points it at `PremiumAccess`,
  /// so this store never decides anything about premium.
  @ObservationIgnored var entitlementSink: (@MainActor (ServerEntitlement?) -> Void)?

  /// Runs when the server ends the session without the member logging out —
  /// the session rejected at launch, or a refresh rejected mid-use. Whatever
  /// the device still holds for that account (queued listens, unsynced
  /// practice, the garden, the wallet) must leave with it, exactly as on log
  /// out, or the next account to sign in here is credited with it.
  /// `AppDependencies` points this at the same resets `SettingsView` runs.
  @ObservationIgnored var onSessionEnded: (@MainActor () -> Void)?

  private let client: APIClient
  private let defaults: UserDefaults

  init(client: APIClient, defaults: UserDefaults = .standard) {
    self.client = client
    self.defaults = defaults
    client.onSessionRejected = { [weak self] in self?.endRejectedSession() }
  }

  /// Called once at launch. If a token pair is present, confirm it with `/me`
  /// (refreshing transparently). Only the server *rejecting* the session signs
  /// the user out; an unreachable backend keeps the session and restores the
  /// cached identity, so a dead network never drops a signed-in user onto the
  /// welcome screen.
  func restore() async {
    guard client.isAuthenticated else { return }
    isRestoring = true
    defer { isRestoring = false }
    do {
      let me: MeResponseDTO = try await client.request("/me")
      adopt(Self.account(from: me.user))
      entitlementSink?(me.entitlement.map(ServerEntitlement.init(dto:)))
    } catch {
      if APIClient.isAuthRejection(error) {
        // A rejected refresh has already ended the session through the
        // client (and cleared the tokens); anything else — `/me` refusing a
        // token it never asked to refresh — ends it here.
        if client.isAuthenticated { endRejectedSession() }
        account = nil
        identitySink?(nil)
      } else {
        // Offline / backend blip: stay signed in on the cached identity (or a
        // quiet placeholder for installs that predate the cache); persisted
        // stores render, and the next refresh confirms with the server.
        account = cachedAccount()
          ?? Account(displayName: "Friend", email: nil, method: .email, appleUserID: nil)
        if let userID = account?.userID { identitySink?(userID) }
      }
    }
  }

  func signUp(name: String, email: String, password: String) async throws {
    let resp: AuthResponseDTO = try await client.request(
      "/auth/signup",
      method: "POST",
      body: SignupRequestDTO(email: email, password: password, displayName: name),
      authorized: false
    )
    signIn(with: resp)
  }

  func logIn(email: String, password: String) async throws {
    let resp: AuthResponseDTO = try await client.request(
      "/auth/login",
      method: "POST",
      body: LoginRequestDTO(email: email, password: password),
      authorized: false
    )
    signIn(with: resp)
  }

  func requestPasswordReset(email: String) async throws {
    _ = try await client.request(
      "/auth/password/forgot",
      method: "POST",
      body: ForgotPasswordRequestDTO(email: email),
      authorized: false,
      as: OKResponseDTO.self
    )
  }

  func resetPassword(email: String, code: String, newPassword: String) async throws {
    let resp: AuthResponseDTO = try await client.request(
      "/auth/password/reset",
      method: "POST",
      body: ResetPasswordRequestDTO(email: email, code: code, password: newPassword),
      authorized: false
    )
    signIn(with: resp)
  }

  func logOut() async {
    _ = try? await client.request("/auth/logout", method: "POST", as: OKResponseDTO.self)
    client.tokens.clear()
    clearCachedAccount()
    account = nil
    identitySink?(nil)
  }

  func deleteAccount() async throws {
    _ = try await client.request("/me", method: "DELETE", as: OKResponseDTO.self)
    client.tokens.clear()
    clearCachedAccount()
    account = nil
    identitySink?(nil)
  }

  /// The server has ended the session: forget the tokens and the identity,
  /// and let the app clear what belonged to the account.
  private func endRejectedSession() {
    client.tokens.clear()
    clearCachedAccount()
    account = nil
    identitySink?(nil)
    onSessionEnded?()
  }

  // MARK: - Cached identity

  /// The DEEP user id of the last signed-in account, read straight from the
  /// cache — available at launch, before `restore()` has asked the server, so
  /// the subscription store can start out speaking for the right member.
  var lastKnownUserID: String? { cachedAccount()?.userID }

  /// Keeps the token pair and the identity a successful sign-in answered with.
  private func signIn(with resp: AuthResponseDTO) {
    client.tokens.save(access: resp.accessToken, refresh: resp.refreshToken)
    adopt(Self.account(from: resp.user))
    entitlementSink?(resp.entitlement.map(ServerEntitlement.init(dto:)))
  }

  private func adopt(_ fresh: Account) {
    account = fresh
    identitySink?(fresh.userID)
    if let data = try? JSONEncoder().encode(fresh) {
      defaults.set(data, forKey: Self.cachedAccountKey)
    }
  }

  private func cachedAccount() -> Account? {
    guard let data = defaults.data(forKey: Self.cachedAccountKey) else { return nil }
    return try? JSONDecoder().decode(Account.self, from: data)
  }

  private func clearCachedAccount() {
    defaults.removeObject(forKey: Self.cachedAccountKey)
  }

  private static func account(from dto: UserDTO) -> Account {
    Account(displayName: dto.displayName, email: dto.email, method: .email, appleUserID: nil, userID: dto.id)
  }
}
