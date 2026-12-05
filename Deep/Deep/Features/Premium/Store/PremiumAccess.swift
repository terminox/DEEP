import SwiftUI
import Observation

/// The app's one answer to "what may this person open?" — free content only,
/// DEEP Supporter content too, or everything with DEEP Premium.
///
/// `SubscriptionStore` stays purely about purchasing; this is where its answer
/// meets the server's. Every lock decision reads `tier` and hands it to
/// `PremiumGate` — no screen asks the store directly.
///
/// **The rule is the highest witness.** The tier is the highest of what the
/// server says, what the store says, and what a purchase that has just
/// completed grants while the server catches up. The costs are asymmetric: a
/// false lock on a member whose webhook hasn't landed is a refund request,
/// while a false unlock costs at most a tap — the server still withholds the
/// audio itself.
///
/// The server's last answer is remembered per member, so a launch where the
/// store is still checking — or the server is unreachable — opens on what the
/// server last said rather than regressing to locked.
@MainActor
@Observable
final class PremiumAccess {
  /// How long a completed purchase unlocks on its own word, while the server
  /// hears about it.
  nonisolated static let graceWindow: TimeInterval = 120

  /// The waits between asking the server again after a purchase — the
  /// onboarding config's retry ladder, stretched to span the grace window.
  nonisolated static let confirmationDelays: [Duration] = [
    .seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(15), .seconds(30), .seconds(60),
  ]

  /// The purchasing side. Observed (see `observeStore()`), not owned.
  @ObservationIgnored let store: any SubscriptionStore
  @ObservationIgnored private let fetcher: (any EntitlementFetching)?
  @ObservationIgnored private let cache: ServerAnswerCache
  @ObservationIgnored private let now: () -> Date
  @ObservationIgnored private let sleep: (Duration) async throws -> Void
  @ObservationIgnored private let confirmationDelays: [Duration]
  @ObservationIgnored private var confirmationTask: Task<Void, Never>?
  @ObservationIgnored private var graceTask: Task<Void, Never>?
  /// Whether the server has answered since launch — a remembered answer is a
  /// stand-in, not an answer.
  @ObservationIgnored private(set) var hasServerAnswerThisSession = false
  /// Moves whenever the member changes. An answer fetched for one member that
  /// lands after another (or none) is signed in is dropped, never adopted.
  @ObservationIgnored private var identityGeneration = 0

  /// What the server last said for this member: `nil` until it has ever
  /// answered (or after sign-out), remembered across launches otherwise.
  private(set) var server: AccessTier?
  /// The server's full answer, when one arrived this session.
  private(set) var entitlement: ServerEntitlement?
  /// Until when a completed purchase unlocks on its own word.
  private(set) var graceUntil: Date?
  /// What that purchase bought.
  private(set) var graceTier: MembershipTier?
  /// The answer every lock reads.
  private(set) var tier: AccessTier
  /// Moves exactly once each time `tier` changes.
  private(set) var flipCount = 0
  /// Moves whenever content fetched earlier may carry stale verdicts: on every
  /// change of `tier`, *and* whenever the server changes its own answer. The
  /// second matters right after a purchase — `tier` rose on the store's word
  /// and stays there when the server catches up, but the audio the server
  /// withheld until then only arrives with a re-fetch. Content screens key
  /// their loading on this: `.task(id: premiumAccess.contentEpoch)`.
  private(set) var contentEpoch = 0

  /// Whether this member has DEEP Premium — everything open.
  var hasPremium: Bool { tier == .premium }

  /// Whether content of this tier is open to this member.
  func unlocks(_ content: AccessTier) -> Bool {
    tier.unlocks(content)
  }

  init(
    store: any SubscriptionStore,
    fetcher: (any EntitlementFetching)? = nil,
    defaults: UserDefaults = .standard,
    now: @escaping () -> Date = Date.init,
    sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
    confirmationDelays: [Duration] = PremiumAccess.confirmationDelays
  ) {
    let cache = ServerAnswerCache(defaults: defaults)
    self.store = store
    self.fetcher = fetcher
    self.cache = cache
    self.now = now
    self.sleep = sleep
    self.confirmationDelays = confirmationDelays
    let remembered = cache.load()?.answer
    self.server = remembered
    self.tier = Self.resolve(server: remembered, store: store.status, grace: nil)
    observeStore()
  }

  /// The reconciliation truth table: the highest of the three witnesses.
  /// `store` being `.unknown` — RevenueCat still checking — counts for nothing
  /// on its own; the server's remembered answer carries the launch until the
  /// store settles.
  nonisolated static func resolve(server: AccessTier?, store: SubscriptionState, grace: MembershipTier?) -> AccessTier {
    max(server ?? .free, AccessTier(store.tier), AccessTier(grace))
  }

  /// The tier a completed purchase still grants on its own word.
  private var activeGrace: MembershipTier? {
    guard let graceUntil, now() < graceUntil else { return nil }
    return graceTier
  }

  // MARK: - The server's answer

  /// Asks the server. Any failure changes nothing: the last answer — the
  /// server's remembered one, or the store's cached one — stands.
  func refresh() async {
    guard let fetcher else { return }
    let generation = identityGeneration
    guard let answer = try? await fetcher.currentEntitlement(),
          generation == identityGeneration
    else { return }
    adopt(answer)
  }

  /// Asks the server only if it hasn't answered since launch — the launch
  /// session restore often carries the answer already.
  func refreshIfUnanswered() async {
    guard !hasServerAnswerThisSession else { return }
    await refresh()
  }

  /// Takes an answer the server sent, from wherever it arrived (`/me`, or the
  /// sign-in response). `nil` is an older server saying nothing, which
  /// changes nothing.
  func adopt(_ answer: ServerEntitlement?) {
    guard let answer else { return }
    let previous = server
    hasServerAnswerThisSession = true
    entitlement = answer
    server = answer.access
    cache.save(ServerAnswerCache.Entry(owner: cache.load()?.owner, answer: answer.access))
    let flipped = reconcile()
    // The server changed its mind — or answered for the first time — without
    // `tier` moving (it was already carried by the store or a grace window):
    // content still needs the audio the server now releases, or no longer
    // does.
    if !flipped, previous != answer.access {
      contentEpoch += 1
    }
  }

  /// Follows the signed-in member. A different member — or none — must never
  /// inherit the previous one's remembered answer.
  func identify(userID: String?) {
    guard let userID else {
      forgetServer()
      return
    }
    let remembered = cache.load()
    // Someone else's answer — or an answer with no owner at all, which can
    // only be one that landed after a sign-out — is never inherited.
    if let remembered, remembered.owner != userID,
       remembered.owner != nil || remembered.active != nil {
      forgetServer()
    }
    cache.save(ServerAnswerCache.Entry(owner: userID, answer: server))
  }

  private func forgetServer() {
    identityGeneration += 1
    confirmationTask?.cancel()
    confirmationTask = nil
    cache.clear()
    server = nil
    entitlement = nil
    graceUntil = nil
    graceTier = nil
    hasServerAnswerThisSession = false
    reconcile()
  }

  // MARK: - After a purchase

  /// A purchase — or a restore that found one — just completed: unlock `tier`
  /// now, on the store's word, and keep asking the server until it agrees or
  /// the ladder runs out. The server is first nudged to re-check with
  /// RevenueCat rather than wait for the webhook; that nudge failing
  /// (rate-limited, or not configured locally) is fine — the ladder still asks.
  func didPurchase(_ tier: MembershipTier) {
    graceUntil = now().addingTimeInterval(Self.graceWindow)
    graceTier = tier
    reconcile()
    graceTask?.cancel()
    graceTask = Task { [weak self, sleep] in
      try? await sleep(.seconds(Self.graceWindow))
      self?.reconcile()
    }
    confirmationTask?.cancel()
    confirmationTask = Task { [weak self] in await self?.confirmPurchase() }
  }

  /// The confirmation ladder, awaitable so tests can run it to the end.
  func confirmPurchase() async {
    guard let fetcher else { return }
    let generation = identityGeneration
    let bought = AccessTier(graceTier ?? .premium)
    if let nudged = try? await fetcher.refreshEntitlement(), generation == identityGeneration {
      adopt(nudged)
    }
    for delay in confirmationDelays {
      if (server ?? .free) >= bought || Task.isCancelled || generation != identityGeneration { return }
      guard (try? await sleep(delay)) != nil else { return }
      if let answer = try? await fetcher.currentEntitlement(), generation == identityGeneration {
        adopt(answer)
      }
    }
  }

  // MARK: - Reconciling

  /// Recomputes the answer, counting a flip only when it actually flips.
  /// Returns whether it did.
  @discardableResult
  func reconcile() -> Bool {
    let next = Self.resolve(server: server, store: store.status, grace: activeGrace)
    guard next != tier else { return false }
    tier = next
    flipCount += 1
    contentEpoch += 1
    return true
  }

  /// Re-arming observation of the store's status (the `observeHasTrack`
  /// pattern), so a renewal, refund or expiry reaches `tier` without
  /// anyone calling in. `onChange` fires at willSet; the hop reads the new
  /// value.
  private func observeStore() {
    _ = withObservationTracking {
      store.status
    } onChange: { [weak self] in
      Task { @MainActor [weak self] in
        self?.reconcile()
        self?.observeStore()
      }
    }
  }
}

/// The server's last answer, remembered across launches with the member it
/// was about. Stored apart from the store's own cache: they are two different
/// witnesses, and neither may overwrite the other.
struct ServerAnswerCache {
  private static let key = "deep.premium.server"

  struct Entry: Codable, Equatable {
    /// The DEEP user id the answer belongs to, once known.
    var owner: String?
    /// Whether the server said DEEP Premium; `nil` while the owner is known
    /// but unanswered. Every earlier build wrote only this.
    var active: Bool?
    /// The membership the server named, when it named one.
    var tier: MembershipTier?

    init(owner: String?, answer: AccessTier?) {
      self.owner = owner
      self.active = answer.map { $0 == .premium }
      self.tier = switch answer {
      case .premium: .premium
      case .supporter: .supporter
      case .free, nil: nil
      }
    }

    /// The remembered answer. An entry from an earlier build carries only
    /// `active`, which only ever meant DEEP Premium.
    var answer: AccessTier? {
      guard let active else { return nil }
      return AccessTier(tier ?? (active ? .premium : nil))
    }
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults) {
    self.defaults = defaults
  }

  func load() -> Entry? {
    guard let data = defaults.data(forKey: Self.key) else { return nil }
    return try? JSONDecoder().decode(Entry.self, from: data)
  }

  func save(_ entry: Entry) {
    guard let data = try? JSONEncoder().encode(entry) else { return }
    defaults.set(data, forKey: Self.key)
  }

  func clear() {
    defaults.removeObject(forKey: Self.key)
  }
}

extension EnvironmentValues {
  /// The shared membership answer. `AppRootView` injects the real one, and the
  /// UIKit tab shell re-injects it per tab, since the SwiftUI environment does
  /// not survive that boundary. The default rides the hermetic preview store,
  /// which reads as "not subscribed".
  @Entry var premiumAccess: PremiumAccess = PremiumAccess(
    store: PreviewSubscriptionStore(),
    defaults: UserDefaults(suiteName: "deep.premium.preview") ?? .standard
  )
}

#if DEBUG
extension PremiumAccess {
  /// A member, for previews — every lock open.
  static var member: PremiumAccess {
    PremiumAccess(store: MockSubscriptionStore.subscribed, defaults: previewDefaults)
  }

  /// A DEEP Supporter member, for previews — Supporter content open, DEEP
  /// Premium content locked.
  static var supporter: PremiumAccess {
    PremiumAccess(store: MockSubscriptionStore.supporter, defaults: previewDefaults)
  }

  /// Someone on the free plan, for previews — member content locked.
  static var free: PremiumAccess {
    PremiumAccess(store: MockSubscriptionStore.free, defaults: previewDefaults)
  }

  /// A throwaway suite, so a preview never reads or writes the real answer.
  private static var previewDefaults: UserDefaults {
    UserDefaults(suiteName: "deep.premium.preview") ?? .standard
  }
}
#endif
