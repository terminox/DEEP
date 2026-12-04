import SwiftUI

/// Which door the paywall was opened from.
///
/// It tailors the subhead, and nothing else. The headline is the product's
/// name on every door, and what DEEP Premium includes doesn't change with
/// where you were standing when you asked. One screen, several ways in.
enum PaywallSource: String, Identifiable, Hashable {
  /// The "Upgrade to DEEP Premium" row in Settings.
  case settings
  /// A locked sound, reached from a collection or the playlist.
  case lockedSound
  /// A locked plant, tapped in the Garden's plant picker.
  case lockedPlant
  /// The premium step during onboarding.
  case onboarding
  /// The Growth Passport card on the Mind Garden home.
  case growthPassport

  var id: String { rawValue }

  /// `offersTrial` is whether a plan on sale gives this member the seven-day
  /// free trial the onboarding line names — eligibility included — so that door
  /// never promises a trial the store won't honour.
  func subhead(offersTrial: Bool) -> LocalizedStringKey {
    switch self {
    case .settings:
      return "Every sound, every session — yours whenever you need them."
    case .lockedSound:
      return "It's part of DEEP Premium, along with everything else in the library."
    case .lockedPlant:
      return "This plant is part of DEEP Premium, along with every sound in the library."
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
