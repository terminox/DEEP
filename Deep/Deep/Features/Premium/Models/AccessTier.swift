import Foundation

/// How far a piece of content is open: to everyone, to DEEP Supporter members,
/// or to DEEP Premium members only.
///
/// A member's own reach is spoken in the same ordered type — `.free` is someone
/// with no membership — so every lock is one comparison, `member >= content`,
/// and DEEP Premium includes everything DEEP Supporter opens without anyone
/// having to say so.
///
/// The raw values are the wire's spelling (`accessTier` on content).
nonisolated enum AccessTier: String, Codable, CaseIterable, Comparable, Hashable {
  case free = "FREE"
  case supporter = "SUPPORTER"
  case premium = "PREMIUM"

  private var rank: Int {
    switch self {
    case .free: return 0
    case .supporter: return 1
    case .premium: return 2
    }
  }

  static func < (lhs: AccessTier, rhs: AccessTier) -> Bool {
    lhs.rank < rhs.rank
  }

  /// What a membership opens. No membership opens only free content.
  init(_ membership: MembershipTier?) {
    switch membership {
    case .supporter: self = .supporter
    case .premium: self = .premium
    case nil: self = .free
    }
  }

  /// Content's tier as the server sends it: `accessTier` when present, else
  /// an older server's `isPremium` — which only ever meant DEEP Premium. An
  /// unrecognised spelling falls back the same way rather than failing the
  /// whole response.
  init(wire: String?, isPremium: Bool?) {
    if let wire, let tier = AccessTier(rawValue: wire) {
      self = tier
    } else {
      self = isPremium == true ? .premium : .free
    }
  }

  /// Whether a member with this reach may open content of `content`'s tier.
  func unlocks(_ content: AccessTier) -> Bool {
    self >= content
  }
}

/// The one key earlier builds cached where `accessTier` now stands.
private enum LegacyTierKey: String, CodingKey {
  case isPremium
}

nonisolated extension Decoder {
  /// The `isPremium` an earlier build cached, if this blob has one — so a
  /// track, collection or plant persisted before memberships had tiers decodes
  /// as the DEEP Premium it meant.
  func legacyIsPremium() throws -> Bool? {
    try container(keyedBy: LegacyTierKey.self).decodeIfPresent(Bool.self, forKey: .isPremium)
  }
}

/// The two memberships DEEP sells. Ordered: DEEP Premium includes everything
/// DEEP Supporter opens, so a member's tier is the highest one active.
///
/// The raw values are the wire's spelling (`entitlement.tier`).
nonisolated enum MembershipTier: String, Codable, CaseIterable, Comparable, Hashable {
  case supporter = "SUPPORTER"
  case premium = "PREMIUM"

  static func < (lhs: MembershipTier, rhs: MembershipTier) -> Bool {
    AccessTier(lhs) < AccessTier(rhs)
  }
}
