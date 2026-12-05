import Foundation

/// Which plans the paywall puts on offer — only the ones that open what the
/// member asked for, and only ones that are a step up from what they have.
///
/// Pure, so every door × member pairing is a unit test away.
enum PaywallOffer {
  /// The lowest membership worth offering: what the door asks for, and at
  /// least one step above the member's own. `nil` when there is nothing left
  /// to sell — a DEEP Premium member.
  static func floor(required: AccessTier, member: AccessTier) -> AccessTier? {
    guard let above = step(above: member) else { return nil }
    return max(required, above)
  }

  /// Whether the member already has what this door is for, so the paywall
  /// acknowledges the membership instead of selling one: their tier opens
  /// the item the door names, or — at a general door — there is no tier
  /// above theirs.
  static func isAlreadyOpen(required: AccessTier, member: AccessTier, namesAnItem: Bool) -> Bool {
    if member == .premium { return true }
    return namesAnItem && member.unlocks(required)
  }

  /// Whether the step up from DEEP Supporter has to be bought in another
  /// store: the member's DEEP Supporter subscription is billed somewhere the
  /// App Store can't replace it, so the paywall and Settings sell nothing and
  /// say where to upgrade. The store's own reading wins when it is the one
  /// that sees DEEP Supporter; otherwise the server's, when it does.
  static func upgradeIsElsewhere(
    member: AccessTier,
    storeState: SubscriptionState,
    storeBilling: MembershipBilling,
    server: ServerEntitlement?
  ) -> Bool {
    guard member == .supporter else { return false }
    if storeState.tier == .supporter { return storeBilling == .elsewhere }
    if let server, server.access == .supporter {
      return MembershipBilling(serverStore: server.store) == .elsewhere
    }
    return false
  }

  /// The plans to show, in the store's canonical order (DEEP Premium yearly,
  /// DEEP Premium monthly, DEEP Supporter).
  static func plans(
    _ plans: [SubscriptionPlan],
    required: AccessTier,
    member: AccessTier
  ) -> [SubscriptionPlan] {
    guard let floor = floor(required: required, member: member) else { return [] }
    return plans.filter { AccessTier($0.tier) >= floor }
  }

  /// How many rows the loading skeleton holds, so nothing jumps when the plans
  /// land: three while DEEP Supporter can be on offer, two (the DEEP Premium
  /// periods) otherwise.
  static func expectedRowCount(required: AccessTier, member: AccessTier) -> Int {
    switch floor(required: required, member: member) {
    case .free, .supporter: return 3
    case .premium: return 2
    case nil: return 0
    }
  }

  private static func step(above member: AccessTier) -> AccessTier? {
    switch member {
    case .free: return .supporter
    case .supporter: return .premium
    case .premium: return nil
    }
  }
}
