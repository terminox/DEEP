import Foundation

/// A purchasable plan — DEEP Premium yearly or monthly, or DEEP Supporter — projected from a StoreKit `Product` (or,
/// later, a RevenueCat `Package`) so the paywall UI never depends on the store
/// SDK.
///
/// It carries both the store's own strings (`displayPrice`, `perMonthLabel`)
/// and the numbers behind them (`price`, `currency`, `freeTrialDays`). The
/// paywall shows the strings and reasons about the numbers — a savings badge
/// or a billing sentence has to be derived, never hardcoded.
struct SubscriptionPlan: Identifiable, Equatable {
  enum Period: Equatable {
    case monthly
    case yearly
  }

  /// Store product identifier, e.g. `deep.pro.yearly`.
  let id: String
  let period: Period
  /// The membership buying this plan grants. DEEP Supporter is sold monthly
  /// only; both periods of DEEP Premium are `.premium`.
  var tier: MembershipTier = .premium
  /// Localised price as the store formats it, e.g. "$91.98".
  let displayPrice: String
  /// The same price as a number, for arithmetic the label can't do.
  let price: Decimal
  /// How the store spells money here — its currency and its locale. Derived
  /// figures are formatted through this so they can never disagree with
  /// `displayPrice` beside them.
  let currency: Decimal.FormatStyle.Currency
  /// Short price-per-period label, e.g. "$7.67/mo".
  var perMonthLabel: String? = nil
  /// The free trial this member can still take, as numbers. The paywall words
  /// it at display time (`SubscriptionPlanFormatting.trialNote`) so the note
  /// follows the language picked in-app, even after plans have loaded.
  var trial: SubscriptionPlanFormatting.Trial? = nil
  /// The trial's length in days, when the store offers one this member is
  /// still eligible for. `nil` means: promise nothing.
  var freeTrialDays: Int? = nil

  var title: String {
    if tier == .supporter { return "DEEP Supporter" }
    switch period {
    case .monthly: return "Monthly"
    case .yearly: return "Yearly"
    }
  }
}

/// The user's known entitlement state. `.unknown` until the store is queried;
/// the paywall treats anything other than `.subscribed` as "not yet a member".
///
/// Named `SubscriptionState` (not `…Status`) deliberately, to avoid colliding
/// with StoreKit's own `SubscriptionStatus` (`Product.SubscriptionInfo.Status`).
enum SubscriptionState: Equatable {
  case unknown
  case none
  /// An active membership: the product behind it, and the tier it grants —
  /// DEEP Premium whenever `deep_premium` is active, else DEEP Supporter.
  case subscribed(productID: String, tier: MembershipTier)

  /// The active membership's tier; `nil` when there is none (or none known).
  nonisolated var tier: MembershipTier? {
    if case .subscribed(_, let tier) = self { return tier }
    return nil
  }
}
