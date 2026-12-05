import SwiftUI
import Observation

/// The paywall's purchasing surface. The UI depends on this protocol, never on
/// RevenueCat directly, so the paywall previews against `MockSubscriptionStore`
/// offline. `RevenueCatSubscriptionStore` is the one live conformer.
protocol SubscriptionStore: AnyObject, Observable {
  var status: SubscriptionState { get }
  var plans: [SubscriptionPlan] { get }
  var isSubscribed: Bool { get }
  /// Where this member manages their membership — told as plainly as Settings
  /// needs it, so no view ever touches the purchasing SDK's own types.
  var management: SubscriptionManagement { get }
  /// Who bills the membership in force — whether this app can sell the step
  /// up from it.
  var billing: MembershipBilling { get }

  /// Fetch the available plans from the store. Safe to call repeatedly.
  func loadPlans() async
  func purchase(_ plan: SubscriptionPlan) async throws -> PurchaseOutcome
  func restore() async throws
}

extension SubscriptionStore {
  var isSubscribed: Bool {
    if case .subscribed = status { return true }
    return false
  }

  /// The App Store, unless a conformer knows better.
  var management: SubscriptionManagement { .appStore }

  /// The App Store, unless a conformer knows better.
  var billing: MembershipBilling { .appStore }
}

/// Who bills a membership. It decides whether this app may sell the step up:
/// the App Store can replace a DEEP Supporter subscription it bills with DEEP
/// Premium, but not one Google Play (or anyone else) bills — selling there
/// would charge the member twice.
nonisolated enum MembershipBilling: Equatable {
  /// The App Store — including the RevenueCat Test Store, which stands in for
  /// it on development builds.
  case appStore
  /// Promotional, or granted by the server: no store bills it, so buying DEEP
  /// Premium here replaces nothing.
  case granted
  /// Google Play, the web, or any other store this app can't replace.
  case elsewhere

  /// The server's spelling of the store (RevenueCat's: APP_STORE,
  /// PLAY_STORE, PROMOTIONAL …). No store at all is a server-side grant.
  init(serverStore: String?) {
    switch serverStore {
    case nil, "PROMOTIONAL": self = .granted
    case "APP_STORE", "MAC_APP_STORE", "TEST_STORE": self = .appStore
    default: self = .elsewhere
    }
  }
}

/// Where a member goes to change or cancel their membership.
enum SubscriptionManagement: Equatable {
  /// Bought through the App Store: Apple's own manage-subscriptions sheet.
  case appStore
  /// Bought somewhere else (the web, another platform): the page the
  /// purchasing service names for it.
  case web(URL)
}

/// What came of a purchase attempt.
///
/// Backing out and Ask-to-Buy are ordinary outcomes, not errors: the paywall
/// stands down in silence for one and says something quiet for the other. A
/// thrown error means the purchase genuinely failed. Without this the three
/// are indistinguishable, and a family purchase awaiting approval would look
/// exactly like a change of heart.
enum PurchaseOutcome: Equatable {
  case purchased
  case cancelled
  case pending
}

/// Product identifiers for the memberships — the same ids in `Deep.storekit`,
/// the RevenueCat Test Store, and App Store Connect. DEEP Premium keeps the
/// product's former name: an App Store Connect product id can never be reused.
/// `nonisolated` so they read as the plain compile-time constants they are from
/// any isolation.
enum DeepProduct {
  nonisolated static let monthly = "deep.pro.monthly"
  nonisolated static let yearly = "deep.pro.yearly"
  nonisolated static let supporterMonthly = "deep.supporter.monthly"
  nonisolated static let all = [yearly, monthly, supporterMonthly]

  /// The product id without a Play base plan: Google Play names a
  /// subscription `deep.supporter.monthly:monthly`, and an entitlement bought
  /// on Android reaches this app spelled that way.
  nonisolated static func baseID(_ productID: String) -> String {
    productID.split(separator: ":", maxSplits: 1).first.map(String.init) ?? productID
  }
}

/// The RevenueCat entitlements — the DEEP Premium project's identifiers, and
/// the ones deep-api's webhook reads. `supporter` is attached to every product
/// (DEEP Premium includes it); `premium` to the DEEP Premium products only.
enum DeepEntitlement {
  nonisolated static let premium = "deep_premium"
  nonisolated static let supporter = "deep_supporter"
}

extension EnvironmentValues {
  /// The default is the offline mock so paywall previews are hermetic; the real
  /// `RevenueCatSubscriptionStore` is built in `AppDependencies` and injected at
  /// `AppRootView` — and again inside the UIKit tab shell, which the SwiftUI
  /// environment does not survive.
  @Entry var subscriptionStore: any SubscriptionStore = PreviewSubscriptionStore()
}

/// A tiny always-available stand-in for the `@Entry` default (the DEBUG-only
/// `MockSubscriptionStore` can't be referenced from non-DEBUG default values).
@MainActor
@Observable
final class PreviewSubscriptionStore: SubscriptionStore {
  var status: SubscriptionState = .none
  var plans: [SubscriptionPlan] = []
  func loadPlans() async {}
  func purchase(_ plan: SubscriptionPlan) async throws -> PurchaseOutcome { .cancelled }
  func restore() async throws {}
}
