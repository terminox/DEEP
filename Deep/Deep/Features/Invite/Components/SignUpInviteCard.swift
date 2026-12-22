import SwiftUI
import UIKit

/// The invite's place on the sign-up form. An invite already on this phone shows
/// what it shares. Otherwise, a clipboard that seems to hold a link offers the
/// system's Paste button: the web page copies the invite on the way to the App
/// Store, because the store itself passes nothing on to the app.
///
/// It carries its own space above, so a form with no invite has no gap for one.
///
/// The clipboard is only asked whether it holds a link, which iOS answers
/// without showing its contents. Reading it takes the person's own tap.
struct SignUpInviteCard: View {
  @Environment(\.inviteStore) private var store
  @Environment(\.onboardingConfig) private var config
  @Environment(\.scenePhase) private var scenePhase

  @State private var clipboardHoldsLink = false
  @State private var pasteFailed = false

  var body: some View {
    ZStack {
      if store.invitation != nil {
        InviteConsentCard(mentionsHearts: config.giftsInviteHearts, onDecline: decline)
          .padding(.top, .rhythm)
          .transition(.opacity)
      } else if clipboardHoldsLink {
        SignUpPasteCard(didFail: pasteFailed, onPaste: paste)
          .padding(.top, .rhythm)
          .transition(.opacity)
      }
    }
    .animation(.exhale, value: store.invitation)
    .animation(.exhale, value: clipboardHoldsLink)
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      let patterns = try? await UIPasteboard.general.detectedPatterns(for: [\.probableWebURL])
      clipboardHoldsLink = patterns?.contains(\.probableWebURL) ?? false
    }
  }

  private func paste(_ texts: [String]) {
    let link = texts.lazy
      .compactMap { InviteLink(pasted: $0, baseURL: store.baseURL) }
      .first { $0.code != nil }
    guard let link else {
      withAnimation(.exhale) { pasteFailed = true }
      return
    }
    pasteFailed = false
    store.keepForLater(link)
  }

  private func decline() {
    // Having said no, they shouldn't be asked again about the same link.
    clipboardHoldsLink = false
    store.decline()
  }
}

struct SignUpPasteCard: View {
  let didFail: Bool
  let onPaste: ([String]) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        Text("Did a friend invite you?")
          .font(DeepType.sectionTitle)
          .foregroundStyle(.deepPlum)
        Text(didFail ? "That isn't a DEEP invite. You can carry on without one." : "Paste their invite to join them here.")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .fixedSize(horizontal: false, vertical: true)
      }
      PasteButton(payloadType: String.self) { texts in
        Task { @MainActor in onPaste(texts) }
      }
      .buttonBorderShape(.capsule)
      .tint(.irisDusk)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(18)
    .frostedCard(cornerRadius: .tile)
  }
}

#Preview("Sign-up invite") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: .rhythm) {
      SignUpInviteCard()
        .environment(\.inviteStore, .preview(invitation: InviteCode("K7M2Q9XH")))
      SignUpPasteCard(didFail: false) { _ in }
      SignUpPasteCard(didFail: true) { _ in }
    }
    .padding(.edge)
  }
}
