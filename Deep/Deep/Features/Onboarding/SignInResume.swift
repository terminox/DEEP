import Foundation

/// Where a returning member goes once they are signed in, shared by log in and
/// password reset. It pulls their onboarding profile and hydrates the local
/// store: a completed profile lets `AppRootView`'s gate open straight into the
/// app, and an unfinished one resumes at the first question.
@MainActor
struct SignInResume {
  let onboardingStore: any OnboardingProgressStore
  let onboardingRemote: any OnboardingRemote
  let advance: (OnboardingRoute) -> Void

  /// `beforeOpening` runs after the profile is fetched and before the gate can
  /// open, so a screen can hold its breathing beat to its minimum length.
  func callAsFunction(beforeOpening: () async -> Void) async {
    let profile = try? await onboardingRemote.fetchProfile()
    await beforeOpening()
    guard let profile else {
      // Couldn't read onboarding: send them through it to be safe.
      advance(.quiz(index: 0))
      return
    }
    onboardingStore.hydrate(
      quizAnswers: profile.quizAnswers,
      mindTree: profile.mindTree,
      completed: profile.completed
    )
    if !profile.completed {
      advance(.quiz(index: 0))
    }
  }
}
