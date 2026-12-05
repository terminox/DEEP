import SwiftUI

/// Which door the paywall was opened from.
///
/// It tailors the subhead, and says which membership the door asks for — the
/// paywall offers only the plans that open it. The headline is the product's
/// name on every door. One screen, several ways in.
enum PaywallSource: Identifiable, Hashable {
  /// The "Upgrade to DEEP Premium" row in Settings.
  case settings
  /// A locked sound, reached from a collection or the playlist, with the
  /// membership it needs.
  case lockedSound(AccessTier)
  /// A locked plant, tapped in the Garden's plant picker, with the membership
  /// it needs.
  case lockedPlant(AccessTier)
  /// The premium step during onboarding.
  case onboarding
  /// The Growth Passport — its card on the Mind Garden home, or its export.
  case growthPassport

  var id: String {
    switch self {
    case .settings: return "settings"
    case .lockedSound(let tier): return "lockedSound-\(tier.rawValue)"
    case .lockedPlant(let tier): return "lockedPlant-\(tier.rawValue)"
    case .onboarding: return "onboarding"
    case .growthPassport: return "growthPassport"
    }
  }

  /// The least membership that answers this door. Doors that don't name an
  /// item — Settings, onboarding — offer everything from DEEP Supporter up.
  var requiredTier: AccessTier {
    switch self {
    case .settings, .onboarding: return .supporter
    case .lockedSound(let tier), .lockedPlant(let tier): return max(tier, .supporter)
    case .growthPassport: return .premium
    }
  }

  /// Whether this door names one thing — a sound, a plant, the Growth
  /// Passport — rather than offering the step up in general. A member who
  /// already opens that thing has nothing to buy here; at a general door
  /// (Settings, onboarding) the next membership up is always on offer.
  var namesAnItem: Bool {
    switch self {
    case .settings, .onboarding: return false
    case .lockedSound, .lockedPlant, .growthPassport: return true
    }
  }

  /// `offersTrial` is whether a plan on sale gives this member the seven-day
  /// free trial the onboarding line names — eligibility included — so that door
  /// never promises a trial the store won't honour.
  func subhead(offersTrial: Bool) -> LocalizedStringKey {
    switch self {
    case .settings:
      return "Every sound, every session — yours whenever you need them."
    case .lockedSound(let tier):
      return tier == .supporter
        ? "It's part of DEEP Supporter and DEEP Premium."
        : "It's part of DEEP Premium, along with everything else in the library."
    case .lockedPlant(let tier):
      return tier == .supporter
        ? "This plant is part of DEEP Supporter and DEEP Premium."
        : "This plant is part of DEEP Premium, along with every sound in the library."
    case .growthPassport:
      return "Your Growth Passport is part of DEEP Premium, along with every sound in the library."
    case .onboarding:
      return offersTrial
        ? "Try DEEP Premium free for seven days. Nothing to decide today."
        : "Every sound, every session — yours whenever you need them."
    }
  }
}

extension EnvironmentValues {
  /// Raises the paywall from whichever door was opened. The coordinator injects
  /// the real presentation; a leaf screen calls it from a plain `Button`, so
  /// routing stays in one place. The default is a no-op that keeps previews
  /// hermetic.
  @Entry var openPaywall: (PaywallSource) -> Void = { _ in }
}
