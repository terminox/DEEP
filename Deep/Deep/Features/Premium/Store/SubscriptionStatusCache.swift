import Foundation

/// The last-known entitlement, remembered across launches so the paywall and
/// the Settings plan chip open on the right state immediately, rather than on
/// "Checking…" while the store is queried.
///
/// It lives apart from any one store conformer because two of them must never
/// encode this key differently — a StoreKit build and a RevenueCat build have
/// to read each other's cache across an app update.
struct SubscriptionStatusCache {
  private static let key = "deep.subscription.status"
  /// DEEP Premium. The spelling every earlier build wrote, back when it was
  /// the only membership — so an old entry still reads as what it was.
  private static let subscribedPrefix = "subscribed:"
  /// DEEP Supporter. A prefix of its own rather than a tier inside the old
  /// one: an entry an older build can't parse reads as nothing remembered,
  /// never as DEEP Premium.
  private static let supporterPrefix = "supporter:"

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// The remembered entitlement, or `nil` when nothing has been cached yet.
  func load() -> SubscriptionState? {
    guard let raw = defaults.string(forKey: Self.key) else { return nil }
    // `SubscriptionState.none` is spelled out on purpose: inside a function
    // returning an optional, a bare `.none` is `Optional.none` — nil — and a
    // remembered "free plan" would silently read as "nothing remembered",
    // leaving every launch on `.unknown`.
    if raw == "none" { return SubscriptionState.none }
    if raw.hasPrefix(Self.subscribedPrefix) {
      return .subscribed(productID: String(raw.dropFirst(Self.subscribedPrefix.count)), tier: .premium)
    }
    if raw.hasPrefix(Self.supporterPrefix) {
      return .subscribed(productID: String(raw.dropFirst(Self.supporterPrefix.count)), tier: .supporter)
    }
    return nil
  }

  func save(_ state: SubscriptionState) {
    let raw: String
    switch state {
    case .subscribed(let id, .premium): raw = Self.subscribedPrefix + id
    case .subscribed(let id, .supporter): raw = Self.supporterPrefix + id
    case .none: raw = "none"
    case .unknown: return // the transient state is not worth remembering
    }
    defaults.set(raw, forKey: Self.key)
  }
}
