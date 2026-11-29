import Foundation

/// The ordered steps of the first-run onboarding flow.
///
/// The welcome screen is the coordinator's resting state (an empty route
/// stack) and is *not* a case here; every other screen is appended to the
/// coordinator's route stack. Leaf screens advance by calling the injected
/// `onboardingAdvance` action with the next route — routing never leaves the
/// coordinator.
enum OnboardingRoute: Hashable {
  /// Single-select quiz question at `index` (0-based). The Mind Tree picker
  /// follows the last question.
  case quiz(index: Int)
  /// Choose a Mind Tree — the last choice before creating an account.
  case mindTree
  /// Account gateway after the Mind Tree — presents the available sign-up
  /// methods (email today; room for more later) plus the log-in escape.
  case createAccount
  /// Email/password sign-up form, reached from `.createAccount`.
  case signUp
  /// Log in — returning users, reached from the welcome screen.
  case logIn
  /// The DEEP Premium invitation, offered once the account exists and there is
  /// something to attach a membership to. Off unless the server's remote
  /// config turns it on (`OnboardingConfig.showsPaywall`); skippable when
  /// shown, and never reached by a returning member logging back in.
  case premium
  /// Gentle "shaping your space" loader; syncs onboarding to the backend and
  /// finishes when its checklist fills.
  case craftingSpace
}

extension OnboardingRoute {
  /// Where a leaf screen's requested route actually leads. Screens ask for the
  /// next step in the full flow; the coordinator skips the steps that don't
  /// apply right now.
  ///
  /// - `.createAccount` while already signed in (a member who logged in
  ///   mid-onboarding and resumed at the quiz) has nothing left to create, so
  ///   it goes straight to crafting rather than dead-ending at "log in again".
  /// - `.premium` with the paywall switched off goes straight to crafting too.
  func resolved(isSignedIn: Bool, showsPaywall: Bool) -> OnboardingRoute {
    switch self {
    case .createAccount where isSignedIn: .craftingSpace
    case .premium where !showsPaywall: .craftingSpace
    default: self
    }
  }
}
