import SwiftUI

/// Returning-user log-in, reachable from the welcome screen. On success
/// `SignInResume` takes the member on: into the app, or back to the first
/// question if their onboarding is unfinished. "Forgot password?" leads to the
/// emailed-code reset, and shows only while the remote config turns it on.
struct LogInView: View {
  @Environment(\.accountStore) private var accountStore
  @Environment(\.onboardingStore) private var onboardingStore
  @Environment(\.onboardingRemote) private var onboardingRemote
  @Environment(\.onboardingAdvance) private var advance
  @Environment(\.onboardingConfig) private var config

  @State private var email = ""
  @State private var password = ""
  @State private var errorMessage: String?
  @State private var isSubmitting = false

  private var canSubmit: Bool {
    !email.isEmpty && !password.isEmpty && !isSubmitting
  }

  var body: some View {
    ZStack {
      AtmosphereBackground()

      VStack(alignment: .leading, spacing: .rhythm) {
        VStack(alignment: .leading, spacing: .rhythm) {
          VStack(alignment: .leading, spacing: 6) {
            Text("Welcome back")
              .font(DeepType.displayTitle)
              .foregroundStyle(.deepPlum)
            Text("Pick up right where you left off.")
              .font(DeepType.caption)
              .foregroundStyle(.driftGrey)
          }
          .padding(.top, 8)

          VStack(spacing: 14) {
            AuthField(
              placeholder: "Email", text: $email, icon: "envelope",
              keyboard: .emailAddress, textContentType: .emailAddress
            )
            AuthField(
              placeholder: "Password", text: $password, icon: "lock",
              isSecure: true, textContentType: .password,
              submitLabel: .go, onSubmit: submit
            )
          }

          if config.showsForgotPassword {
            Button {
              advance(.forgotPassword(email: email))
            } label: {
              Text("Forgot password?")
                .underline()
                .font(DeepType.caption)
                .foregroundStyle(.deepPlum)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.vertical, -10)
          }

          if let errorMessage {
            Text(errorMessage)
              .font(DeepType.caption)
              .foregroundStyle(.deepPlum)
              .frame(maxWidth: .infinity, alignment: .leading)
              .transition(.opacity)
          }
        }
        .onboardingContentDrift()

        Spacer()

        OnboardingPrimaryButton(title: "Log in", isEnabled: canSubmit, action: submit)
      }
      .padding(.horizontal, .edge)
      .padding(.bottom, .rhythm)
      .frame(maxWidth: .infinity, alignment: .leading)

      if isSubmitting {
        BreatheLoadingView(
          line: String(localized: "Take a deep breath.\nWe're signing you in.", bundle: .app, locale: .app)
        )
        .transition(.opacity)
      }
    }
    .animation(.exhale, value: isSubmitting)
  }

  private func submit() {
    guard canSubmit else { return }
    isSubmitting = true
    errorMessage = nil
    Task {
      // The breathing beat stays up at least this long, however fast the
      // network answers — a flash of it reads as a glitch, not a breath.
      let floor = Task { try? await Task.sleep(for: .breatheFloor) }
      do {
        try await accountStore.logIn(email: email, password: password)
        // Waits out the beat before the gate can open and cut it short.
        await resume { await floor.value }
      } catch {
        await floor.value
        withAnimation(.exhale) { errorMessage = message(for: error) }
      }
      isSubmitting = false
    }
  }

  private var resume: SignInResume {
    SignInResume(onboardingStore: onboardingStore, onboardingRemote: onboardingRemote, advance: advance)
  }

  private func message(for error: Error) -> String {
    (error as? LocalizedError)?.errorDescription
      ?? String(localized: "We couldn't sign you in just now. Please try again.", bundle: .app, locale: .app)
  }
}

#Preview("Log in") {
  LogInView()
    .environment(\.accountStore, PreviewAccountStore())
}

#Preview("Log in, forgot password on") {
  LogInView()
    .environment(\.accountStore, PreviewAccountStore())
    .environment(\.onboardingConfig, OnboardingConfig(questions: [], mindTrees: [], showsForgotPassword: true))
}
