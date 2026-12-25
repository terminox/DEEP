import SwiftUI
import UIKit

/// The invite card, held up before it is sent: what the friend will see, one way
/// to share it, and the bare link for anywhere else.
struct ShareCardSheet: View {
  let destination: InviteDestination

  @Environment(\.inviteStore) private var store
  @Environment(\.gardenStore) private var gardenStore
  @Environment(\.fullScreenImageLoader) private var imageLoader
  @Environment(\.locale) private var locale

  @State private var scene: UIImage?
  @State private var shared: SharedInvite?
  @State private var didCopy = false

  var body: some View {
    card
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(.top, .rhythm * 1.5)
      .safeAreaInset(edge: .bottom) { actions }
      .background { AtmosphereBackground().ignoresSafeArea() }
      .presentationDragIndicator(.visible)
      // The code usually arrived at launch. If not, this has until the tap.
      .task { await store.refreshIfNeeded() }
      .task(id: sceneURL) { await loadScene() }
      .sheet(item: $shared) { invite in
        InviteShareSheet(invite: invite)
          .presentationDetents([.medium, .large])
          .ignoresSafeArea()
      }
  }

  private var card: some View {
    GeometryReader { proxy in
      let scale = min(
        1,
        (proxy.size.width - 2 * .edge) / destination.cardSize.width,
        (proxy.size.height - 2 * .edge) / destination.cardSize.height
      )
      ShareCardView(destination: destination, scene: scene)
        .clipShape(RoundedRectangle(cornerRadius: .card, style: .continuous))
        .shadow(color: .lavenderMist.opacity(0.35), radius: 24, x: 0, y: 12)
        .scaleEffect(scale)
        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        .animation(.bloom, value: scene)
    }
  }

  private var actions: some View {
    VStack(spacing: 8) {
      if let hearts = store.circle?.giftHearts, hearts > 0 {
        Text("You both receive \(hearts) hearts after their first practice.")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .multilineTextAlignment(.center)
          .padding(.bottom, 8)
          .transition(.opacity)
      }
      RewardContinueButton("Share", accessibilityHint: "Opens the share sheet", action: share)
      Button(action: copyLink) {
        HStack(spacing: 8) {
          Image(systemName: didCopy ? "checkmark" : "link")
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
          Text("Copy link")
        }
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.softPress)
      .sensoryFeedback(.success, trigger: didCopy) { _, copied in copied }
    }
    .padding(.horizontal, .edge)
    .padding(.bottom, 12)
    .animation(.bloom, value: store.circle?.giftHearts)
    .task(id: didCopy) {
      guard didCopy else { return }
      try? await Task.sleep(for: .seconds(2))
      guard !Task.isCancelled else { return }
      withAnimation(.exhale) { didCopy = false }
    }
  }

  private func share() {
    shared = SharedInvite(
      title: destination.title,
      url: store.url(to: destination),
      card: ShareCardView.image(for: destination, scene: scene, locale: locale)
    )
  }

  private func copyLink() {
    UIPasteboard.general.url = store.url(to: destination)
    withAnimation(.exhale) { didCopy = true }
    AccessibilityNotification.Announcement(
      String(localized: "Link copied", bundle: .app, locale: .app)
    ).post()
  }

  /// The plant as it stands today, in its scene. A garden still loading, or a
  /// stage with no scene, leaves the breathing orb instead.
  private var sceneURL: URL? {
    destination == .garden ? gardenStore.growth?.stage.mascotBgURL : nil
  }

  private func loadScene() async {
    guard let sceneURL else { return }
    scene = try? await imageLoader.image(for: sceneURL)
  }
}

#Preview("Share — a session") {
  ShareCardSheet(destination: .session)
}

#Preview("Share — hearts switched off") {
  ShareCardSheet(destination: .home)
    .environment(\.inviteStore, .preview(FriendCircle(code: InviteCode("K7M2Q9XH"))))
}

#Preview("Share — large type") {
  ShareCardSheet(destination: .garden)
    .environment(\.gardenStore, .sample)
    .environment(\.dynamicTypeSize, .accessibility2)
}
