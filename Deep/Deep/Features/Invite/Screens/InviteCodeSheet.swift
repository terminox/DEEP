import SwiftUI

/// Typing an invite code by hand, for when neither the link nor the clipboard
/// made it through the App Store.
struct InviteCodeSheet: View {
  let buttonTitle: LocalizedStringKey
  /// Takes the code. Returns why it didn't work, or nil once it has.
  let submit: (InviteCode) async -> InviteRefusal?

  @Environment(\.dismiss) private var dismiss

  @State private var typed = ""
  @State private var message: String?
  @State private var isSubmitting = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: .rhythm) {
        VStack(alignment: .leading, spacing: 6) {
          Text("Enter your invite code")
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
          Text("It's the eight letters and numbers on your friend's invite page. They'll see your name when you join.")
            .font(DeepType.caption)
            .foregroundStyle(.driftGrey)
            .fixedSize(horizontal: false, vertical: true)
        }
        AuthField(
          placeholder: "Invite code",
          text: $typed,
          icon: "envelope.open",
          isValid: InviteCode(typed) == nil ? nil : true,
          keyboard: .asciiCapable,
          autocapitalization: .characters,
          submitLabel: .go,
          onSubmit: send
        )
        if let message {
          Text(message)
            .font(DeepType.caption)
            .foregroundStyle(.deepPlum)
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity)
        }
        RewardContinueButton(
          buttonTitle,
          isBusy: isSubmitting,
          accessibilityHint: "Uses this invite code",
          action: send
        )
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, .edge)
      .padding(.top, .rhythm * 1.5)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background { AtmosphereBackground().ignoresSafeArea() }
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
  }

  private func send() {
    guard !isSubmitting else { return }
    guard let code = InviteCode(typed) else {
      let help = String(localized: "That code doesn't look right. It has eight letters and numbers.", bundle: .app, locale: .app)
      withAnimation(.exhale) { message = help }
      return
    }
    isSubmitting = true
    Task {
      let refusal = await submit(code)
      isSubmitting = false
      withAnimation(.exhale) { message = refusal?.message }
      if refusal == nil { dismiss() }
    }
  }
}

#Preview("Invite code") {
  InviteCodeSheet(buttonTitle: "Join my friend") { _ in .unknownCode }
}
