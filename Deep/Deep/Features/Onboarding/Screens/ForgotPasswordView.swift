import SwiftUI

/// First step of a password reset, reached from log in: the member confirms
/// their email and DEEP mails them a six-digit code. The server answers the same
/// whether or not the address has an account, so this screen always moves on to
/// `ResetPasswordView` after a successful send.
struct ForgotPasswordView: View {
  @Environment(\.accountStore) private var accountStore
  @Environment(\.onboardingAdvance) private var advance

  @State private var email: String
  @State private var errorMessage: String?
  @State private var isSending = false

  init(initialEmail: String = "") {
    _email = State(initialValue: initialEmail)
  }

  private var trimmedEmail: String {
    email.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private var canSubmit: Bool {
    trimmedEmail.contains("@") && !isSending
  }

  var body: some View {
    ZStack {
      AtmosphereBackground()

      VStack(alignment: .leading, spacing: .rhythm) {
        VStack(alignment: .leading, spacing: .rhythm) {
          VStack(alignment: .leading, spacing: 6) {
            Text("Forgot password")
              .font(DeepType.displayTitle)
              .foregroundStyle(.deepPlum)
            Text("Enter your email and we'll send you a code to reset your password.")
              .font(DeepType.caption)
              .foregroundStyle(.driftGrey)
              // Never truncated when the keyboard squeezes the screen.
              .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.top, 8)

          AuthField(
            placeholder: "Email", text: $email, icon: "envelope",
            keyboard: .emailAddress, textContentType: .emailAddress,
            submitLabel: .send, onSubmit: submit
          )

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

        OnboardingPrimaryButton(title: "Send code", isEnabled: canSubmit, action: submit)
      }
      .padding(.horizontal, .edge)
      .padding(.bottom, .rhythm)
      .frame(maxWidth: .infinity, alignment: .leading)

      if isSending {
        BreatheLoadingView(
          line: String(localized: "Take a deep breath.\nWe're sending your code.", bundle: .app, locale: .app)
        )
        .transition(.opacity)
      }
    }
    .animation(.exhale, value: isSending)
  }

  private func submit() {
    guard canSubmit else { return }
    let address = trimmedEmail
    isSending = true
    errorMessage = nil
    Task {
      let floor = Task { try? await Task.sleep(for: .breatheFloor) }
      do {
        try await accountStore.requestPasswordReset(email: address)
        await floor.value
        advance(.resetPassword(email: address))
      } catch {
        await floor.value
        withAnimation(.exhale) { errorMessage = PasswordResetCopy.message(for: error) }
      }
      isSending = false
    }
  }
}

/// The reset screens' wording for a failed request. Kept beside them because
/// `not_configured` means "email isn't set up" only here; elsewhere the same
/// code is about DEEP Premium.
enum PasswordResetCopy {
  static func message(for error: Error) -> String {
    if case APIError.http(_, "not_configured", _) = error {
      return String(localized: "We can't send email just now. Please try again later.", bundle: .app, locale: .app)
    }
    return (error as? LocalizedError)?.errorDescription
      ?? String(localized: "Something went wrong. Please try again.", bundle: .app, locale: .app)
  }
}

#if DEBUG
#Preview("Forgot password") {
  ForgotPasswordView(initialEmail: "alex@deep.app")
    .environment(\.accountStore, MockAccountStore.signedOut)
}
#endif

#Preview("Forgot password — empty") {
  ForgotPasswordView()
    .environment(\.accountStore, PreviewAccountStore())
}
