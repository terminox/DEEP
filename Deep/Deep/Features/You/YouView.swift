import SwiftUI

/// The leaf screen, so it owns the screen-level styling and each subtab is
/// content only. One scroll for both, so the header's edge effect and the pull to
/// refresh behave the same whichever pill is chosen; the pull refreshes the
/// subtab on screen. `.heroRefreshable` keeps its refresh in its own box, so
/// switching pills mid-refresh doesn't cancel it.
struct YouView: View {
  /// Extra bottom space so content clears the docked mini player.
  var bottomInset: CGFloat

  @Environment(\.moodStore) private var moodStore
  @Environment(\.playlistStore) private var playlistStore
  @Environment(\.inviteStore) private var inviteStore
  @Environment(\.premiumAccess) private var premiumAccess
  @Environment(\.openSettings) private var openSettings

  @State private var subtab: YouSubtab = .mood
  /// The tab stays mounted once visited, so news of a friend waits until
  /// someone is here to read it.
  @State private var isOnScreen = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: .rhythm) {
        YouSubtabPicker(selection: $subtab)
          .padding(.horizontal, .edge)
          .padding(.bottom, 9)

        Group {
          switch subtab {
          case .mood:
            MoodView()
          case .playlist:
            PlaylistView()
          case .friends:
            FriendsView()
          }
        }
        .transition(.opacity)

        Color.clear.frame(height: bottomInset)
      }
      .padding(.top, 3.5)
    }
    .scrollIndicators(.hidden)
    .scrollBounceBehavior(.always)
    // The header is a bar, so a card reaching it gets the system's edge effect.
    // Named rather than left to `.automatic`: `.hard` draws the separator line
    // this design language rules out.
    .scrollEdgeEffectStyle(.soft, for: .top)
    .background { AtmosphereBackground() }
    .overlay(alignment: .bottom) { keepFailureNotice }
    .overlay(alignment: .bottom) { inviteNotice }
    .onAppear {
      isOnScreen = true
      // A practice just finished may have brought hearts from an invite.
      Task { await inviteStore.refresh() }
    }
    .onDisappear { isOnScreen = false }
    // Before the header inset, so the pull cue measures the true safe-area top
    // and parks where it does on every other tab.
    .heroRefreshable { await refreshVisible() }
    // Saved sounds carry the server's withheld-audio verdicts too, so a change
    // in the premium answer re-fetches them. Here rather than in `PlaylistView`,
    // which is only mounted while its pill is chosen. Not a `.task(id:)`: its
    // first run would turn the once-per-visit `refreshIfNeeded` into a fetch on
    // every visit.
    .onChange(of: premiumAccess.contentEpoch) {
      Task { await playlistStore.refresh() }
    }
    .pinnedHomeHeader(title: "You", subtitle: "Notice how you are") {
      HeaderIconButton(systemName: "gearshape", accessibilityLabel: "Settings") {
        openSettings()
      }
    }
  }

  private func refreshVisible() async {
    switch subtab {
    case .mood: await moodStore.refresh()
    case .playlist: await playlistStore.refresh()
    case .friends: await inviteStore.refresh()
    }
  }

  @ViewBuilder
  private var keepFailureNotice: some View {
    let failure = moodStore.keepFailure
    ZStack {
      if failure != nil {
        QuietNoticePill(text: "We couldn't keep that just now. Please try again.")
          .padding(.horizontal, .edge)
          .padding(.bottom, .rhythm)
          .transition(.opacity.combined(with: .offset(y: 8)))
      }
    }
    .animation(.exhale, value: failure)
    .task(id: failure) {
      guard failure != nil else { return }
      try? await Task.sleep(for: .seconds(3))
      guard !Task.isCancelled else { return }
      moodStore.acknowledgeKeepFailure()
    }
  }

  /// DEEP sends no push for this, so the member hears it here, once.
  @ViewBuilder
  private var inviteNotice: some View {
    let news = isOnScreen ? inviteStore.news : nil
    ZStack {
      if let news {
        Group {
          switch news {
          case .joined(let friends):
            QuietNoticePill(
              text: friends.count == 1
                ? "\(friends[0].displayName) joined you on DEEP."
                : "\(friends.count) friends joined you on DEEP.",
              systemImage: "person.2.fill"
            )
          case .hearts(let count):
            QuietNoticePill(text: "Your invite brought you \(count) hearts.", systemImage: "heart.fill")
          }
        }
        .padding(.horizontal, .edge)
        .padding(.bottom, .rhythm)
        .transition(.opacity.combined(with: .offset(y: 8)))
      }
    }
    .animation(.exhale, value: news)
    .task(id: news) {
      guard news != nil else { return }
      try? await Task.sleep(for: .seconds(5))
      guard !Task.isCancelled else { return }
      inviteStore.acknowledgeNews()
    }
  }
}

#if DEBUG
#Preview("You — mood") {
  YouView(bottomInset: .rhythm)
    .environment(\.moodStore, .sample)
    .environment(\.playlistStore, .sample)
    .environment(\.soundPlayer, MockSoundPlayer.idle)
}

#Preview("You — mood, nothing kept") {
  YouView(bottomInset: .rhythm)
    .environment(\.moodStore, .empty)
    .environment(\.playlistStore, .empty)
    .environment(\.soundPlayer, MockSoundPlayer.idle)
}

#Preview("You — loading") {
  YouView(bottomInset: .rhythm)
    .environment(\.moodStore, .loading)
    .environment(\.playlistStore, .loading)
    .environment(\.soundPlayer, MockSoundPlayer.idle)
}
#endif
