import SwiftUI

/// Second step of a password reset: the six-digit code from the email and a new
/// password. Success signs the member in, and `SignInResume` takes them on
/// exactly as a log in would. The code can be re-sent once a minute, which is
/// the server's own limit.
struct ResetPasswordView: View {
  let email: String

  @Environment(\.accountStore) private var accountStore
  @Environment(\.onboardingStore) private var onboardingStore
  @Environment(\.onboardingRemote) private var onboardingRemote
  @Environment(\.onboardingAdvance) private var advance

  @State private var code = ""
  @State private var password = ""
  @State private var errorMessage: String?
  @State private var isSubmitting = false
  @State private var isResending = false
  @State private var resentNotice = false
  /// Seconds until "Resend code" is available. The screen arrives straight
  /// after a send, so it starts counting down.
  @State private var resendCountdown = Self.resendInterval

  private static let codeLength = 6
  private static let resendInterval = 60

  private var passwordIsLongEnough: Bool { password.count >= 8 }

  private var canSubmit: Bool {
    code.count == Self.codeLength && passwordIsLongEnough && !isSubmitting
  }

  var body: some View {
    ZStack {
      AtmosphereBackground()

      VStack(alignment: .leading, spacing: .rhythm) {
        VStack(alignment: .leading, spacing: .rhythm) {
          VStack(alignment: .leading, spacing: 6) {
            Text("Check your email")
              .font(DeepType.displayTitle)
              .foregroundStyle(.deepPlum)
            Text("If an account uses \(email), a 6-digit code is on its way. Enter it below with a new password.")
              .font(DeepType.caption)
              .foregroundStyle(.driftGrey)
              // Never truncated when the keyboard squeezes the screen.
              .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.top, 8)

          VStack(spacing: 14) {
            AuthField(
              placeholder: "6-digit code", text: $code, icon: "number",
              keyboard: .numberPad, textContentType: .oneTimeCode
            )
            .onChange(of: code) { _, typed in
              let digits = String(typed.filter { ("0"..."9").contains($0) }.prefix(Self.codeLength))
              if digits != typed { code = digits }
              // A new code clears the old one's error.
              if errorMessage != nil { withAnimation(.exhale) { errorMessage = nil } }
            }
            AuthField(
              placeholder: "New password", text: $password, icon: "lock",
              isSecure: true, textContentType: .newPassword,
              submitLabel: .go, onSubmit: submit
            )

            HStack(spacing: 8) {
              Image(systemName: passwordIsLongEnough ? "checkmark.circle.fill" : "circle")
                .font(DeepType.caption)
                .foregroundStyle(passwordIsLongEnough ? Color.lavenderMist : Color.driftGrey)
              Text("At least 8 characters")
                .font(DeepType.caption)
                .foregroundStyle(.driftGrey)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 18)
            .animation(.exhale, value: passwordIsLongEnough)
          }

          resendRow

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

        OnboardingPrimaryButton(title: "Reset password", isEnabled: canSubmit, action: submit)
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
    .task(id: resendCountdown) {
      guard resendCountdown > 0, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
      resendCountdown -= 1
    }
  }

  private var resendRow: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button(action: resend) {
        Group {
          if resendCountdown > 0 {
            Text("Resend code in \(resendCountdown) s")
          } else {
            Text("Resend code").underline()
          }
        }
        .font(DeepType.caption)
        .foregroundStyle(resendCountdown > 0 ? Color.driftGrey : Color.deepPlum)
        .monospacedDigit()
        .frame(minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(resendCountdown > 0 || isResending)

      if resentNotice {
        Text("A new code is on its way.")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .transition(.opacity)
      }
    }
    .padding(.vertical, -10)
  }

  private func resend() {
    guard resendCountdown == 0, !isResending else { return }
    isResending = true
    errorMessage = nil
    Task {
      do {
        try await accountStore.requestPasswordReset(email: email)
        withAnimation(.exhale) {
          resentNotice = true
          resendCountdown = Self.resendInterval
        }
      } catch {
        withAnimation(.exhale) { errorMessage = PasswordResetCopy.message(for: error) }
      }
      isResending = false
    }
  }

  private func submit() {
    guard canSubmit else { return }
    isSubmitting = true
    errorMessage = nil
    Task {
      let floor = Task { try? await Task.sleep(for: .breatheFloor) }
      do {
        try await accountStore.resetPassword(email: email, code: code, newPassword: password)
        let resume = SignInResume(
          onboardingStore: onboardingStore,
          onboardingRemote: onboardingRemote,
          advance: advance
        )
        await resume { await floor.value }
      } catch {
        await floor.value
        withAnimation(.exhale) { errorMessage = PasswordResetCopy.message(for: error) }
      }
      isSubmitting = false
    }
  }
}

#Preview("Reset password") {
  ResetPasswordView(email: "alex@deep.app")
    .environment(\.accountStore, PreviewAccountStore())
}

#if DEBUG
#Preview("Reset password — wrong code") {
  let store = MockAccountStore.signedOut
  store.resetCodeShouldFail = true
  return ResetPasswordView(email: "alex@deep.app")
    .environment(\.accountStore, store)
}
#endif
