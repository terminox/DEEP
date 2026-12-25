import SwiftUI

/// Asks a new member, already signed in, whether to join the friend whose link
/// they opened. Closing it any way but the button is a no; tapping the link
/// again asks again.
struct InviteOfferSheet: View {
  let code: InviteCode
  let onClose: () -> Void

  @Environment(\.inviteStore) private var store

  @State private var isJoining = false
  @State private var hasJoined = false
  @State private var refusal: InviteRefusal?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: .rhythm) {
        VStack(alignment: .leading, spacing: 8) {
          Text("A friend invited you")
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
          InviteConsentLines(mentionsHearts: (store.circle?.giftHearts ?? 0) > 0)
        }
        if let refusal {
          Text(refusal.message)
            .font(DeepType.caption)
            .foregroundStyle(.deepPlum)
            .transition(.opacity)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, .edge)
      .padding(.top, .rhythm * 1.5)
    }
    .scrollBounceBehavior(.basedOnSize)
    .safeAreaInset(edge: .bottom) { actions }
    .background { AtmosphereBackground().ignoresSafeArea() }
    .onDisappear {
      if !hasJoined { store.decline() }
    }
  }

  private var actions: some View {
    VStack(spacing: 8) {
      RewardContinueButton(
        "Join my friend",
        isBusy: isJoining,
        accessibilityHint: "Shares your name with the friend who invited you",
        action: join
      )
      Button(action: onClose) {
        Text("Not right now")
          .font(DeepType.body)
          .foregroundStyle(.driftGrey)
          .frame(maxWidth: .infinity, minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.softPress)
    }
    .padding(.horizontal, .edge)
    .padding(.bottom, 12)
  }

  private func join() {
    guard !isJoining else { return }
    isJoining = true
    Task {
      let refusal = await store.accept(code)
      isJoining = false
      withAnimation(.exhale) { self.refusal = refusal }
      guard refusal == nil else { return }
      hasJoined = true
      onClose()
    }
  }
}

#Preview("Invite offer") {
  InviteOfferSheet(code: InviteCode("K7M2Q9XH")!) {}
    .environment(\.inviteStore, .preview(.newcomer))
}
