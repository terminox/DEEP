import SwiftUI

/// Create-account step, placed after the Mind Tree choice. When it succeeds the
/// flow moves to `CraftingSpaceView`, whose loader also syncs the gathered
/// onboarding answers to the backend. Styled to match the onboarding surfaces —
/// a gentle invitation, never a wall.
struct SignUpView: View {
  @Environment(\.accountStore) private var accountStore
  @Environment(\.onboardingStore) private var onboardingStore
  @Environment(\.onboardingAdvance) private var advance
  @Environment(\.legalLinks) private var legalLinks
  @Environment(\.inviteStore) private var inviteStore
  @Environment(\.locale) private var locale

  @State private var name = ""
  @State private var email = ""
  @State private var password = ""
  @State private var errorMessage: String?
  @State private var isSubmitting = false
  @State private var isEnteringInviteCode = false

  private static let nameLimit = 40

  private var canSubmit: Bool {
    !name.trimmingCharacters(in: .whitespaces).isEmpty
      && !email.isEmpty
      && !password.isEmpty
      && !isSubmitting
  }

  /// Mirrors the submit-time check so the trailing checkmark never lies.
  private var emailLooksValid: Bool {
    email.contains("@") && email.contains(".")
  }

  private var passwordIsLongEnough: Bool {
    password.count >= 8
  }

  var body: some View {
    ZStack {
      AtmosphereBackground()

      // Scrolls only when it has to: an invite above the form, large text or
      // the keyboard can each make it taller than the screen.
      ScrollView {
        form
          .padding(.horizontal, .edge)
          .onboardingContentDrift()
      }
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.interactively)
      // The keyboard brings a field's text into view, not the pill around it.
      .contentMargins(.bottom, .rhythm, for: .scrollContent)
      .mask { belowHeader }
      .safeAreaBar(edge: .bottom) { footer }
      .scrollEdgeEffectStyle(.soft, for: .bottom)

      if isSubmitting {
        BreatheLoadingView(
          line: String(localized: "Take a deep breath.\nWe're creating your space.", bundle: .app, locale: .app)
        )
        .transition(.opacity)
      }
    }
    .animation(.exhale, value: isSubmitting)
    .sheet(isPresented: $isEnteringInviteCode) {
      // Nothing can check a code before there is an account, so it is kept and
      // the card above the form says what it shares.
      InviteCodeSheet(buttonTitle: "Use this code") { code in
        inviteStore.keep(code)
        return nil
      }
    }
  }

  /// Fades the scrolled form out before the clock and the back button, which
  /// float over it.
  private var belowHeader: some View {
    VStack(spacing: 0) {
      LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
        .frame(height: 8)
      Color.black
    }
    .ignoresSafeArea(edges: .bottom)
  }

  private var footer: some View {
    VStack(spacing: 14) {
      OnboardingPrimaryButton(title: "Create account", isEnabled: canSubmit, action: submit)

      // The same footer recipe as `CreateAccountView`, worded for the tap
      // that actually creates the account.
      Text(LegalCopy.accountCreation(legalLinks, locale: locale))
        .font(DeepType.micro)
        .foregroundStyle(.driftGrey)
        .tint(.deepPlum)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
    .padding(.horizontal, .edge)
    .padding(.bottom, .rhythm)
  }

  private var form: some View {
    VStack(alignment: .leading, spacing: .rhythm) {
      VStack(alignment: .leading, spacing: 0) {
        VStack(alignment: .leading, spacing: 6) {
          Text("Create your space")
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
          Text("So your practice stays with you.")
            .font(DeepType.caption)
            .foregroundStyle(.driftGrey)
        }
        SignUpInviteCard()
      }
      .padding(.top, 8)

      VStack(spacing: 14) {
        AuthField(
          placeholder: "Your name", text: $name, icon: "person",
          textContentType: .name, autocapitalization: .words
        )
        .onChange(of: name) { _, updated in
          // The server caps display names at 40 UTF-16 units (JavaScript's
          // length), which Thai tone marks reach before 40 characters do.
          // Drop whole characters until it fits.
          guard updated.utf16.count > Self.nameLimit else { return }
          var capped = Substring(updated)
          while capped.utf16.count > Self.nameLimit { capped = capped.dropLast() }
          name = String(capped)
        }
        AuthField(
          placeholder: "Email", text: $email, icon: "envelope",
          isValid: emailLooksValid ? true : nil,
          keyboard: .emailAddress, textContentType: .emailAddress
        )
        AuthField(
          placeholder: "Password", text: $password, icon: "lock",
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

      if inviteStore.invitation == nil {
        Button {
          isEnteringInviteCode = true
        } label: {
          Text("I have an invite code")
            .font(DeepType.caption.weight(.medium))
            .foregroundStyle(.deepPlum)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.softPress)
        .padding(.leading, 18)
        .padding(.top, -.rhythm / 2)
        .transition(.opacity)
      }

      if let errorMessage {
        Text(errorMessage)
          .font(DeepType.caption)
          .foregroundStyle(.deepPlum)
          .frame(maxWidth: .infinity, alignment: .leading)
          .transition(.opacity)
      }
    }
    .animation(.exhale, value: inviteStore.invitation)
  }

  private func submit() {
    guard canSubmit else { return }
    // Gentle client-side validation, mirroring the backend's own checks.
    let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedName.isEmpty else { return show(AccountError.emptyName) }
    guard email.contains("@"), email.contains(".") else { return show(AccountError.invalidEmail) }
    guard password.count >= 8 else { return show(AccountError.weakPassword) }

    isSubmitting = true
    errorMessage = nil
    Task {
      // The breathing beat stays up at least this long, however fast the
      // network answers — a flash of it reads as a glitch, not a breath.
      async let floor: Void? = try? Task.sleep(for: .breatheFloor)
      do {
        try await accountStore.signUp(name: trimmedName, email: email, password: password)
        // A brand-new account cannot have completed onboarding — but a stale
        // local flag (left by a previous account on this install) would open
        // `AppRootView`'s gate the instant the account lands, unmounting this
        // flow before the crafting space can sync the answers (its cancelled
        // task would skip the PUT entirely). Re-assert the gathered answers
        // with `completed: false` so the crafting beat always runs and syncs.
        onboardingStore.hydrate(
          quizAnswers: onboardingStore.state.quizAnswers,
          mindTree: onboardingStore.state.mindTree,
          completed: false
        )
        // They signed up with the invite's card in front of them. Not awaited:
        // the store sends it again later if this attempt can't get through.
        inviteStore.agree()
        Task { await inviteStore.acceptAgreed() }
        // Awaited before advancing: routing on would cut the beat short.
        _ = await floor
        // The account now exists, so there is something to attach a membership
        // to. The coordinator shows the invitation only when the remote config
        // turns it on, and routes on to the crafting beat either way.
        advance(.premium)
      } catch {
        _ = await floor
        withAnimation(.exhale) { errorMessage = message(for: error) }
      }
      isSubmitting = false
    }
  }

  private func show(_ error: AccountError) {
    withAnimation(.exhale) { errorMessage = error.errorDescription }
  }

  private func message(for error: Error) -> String {
    if case APIError.http(422, "display_name_rejected", _) = error {
      return String(
        localized: "Please choose a different name.",
        bundle: .app,
        locale: .app,
        comment: "Sign-up error when the server's content filter turns the display name away."
      )
    }
    return (error as? LocalizedError)?.errorDescription
      ?? String(localized: "We couldn't create your space just now. Please try again.", bundle: .app, locale: .app)
  }
}

#Preview("Sign up") {
  SignUpView()
    .environment(\.accountStore, PreviewAccountStore())
}

#Preview("Sign up — invited") {
  SignUpView()
    .environment(\.accountStore, PreviewAccountStore())
    .environment(\.inviteStore, .preview(invitation: InviteCode("K7M2Q9XH")))
}
