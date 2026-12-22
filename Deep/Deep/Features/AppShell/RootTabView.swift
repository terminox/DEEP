import SwiftUI

/// Bridges the UIKit `MainTabController` into the SwiftUI app entry point.
///
/// The shared stores + DEEP Sound dependencies are passed down explicitly: the
/// tab shell's hosting controllers don't inherit the SwiftUI environment across
/// the UIKit boundary, so the Profile tab (sign-out / onboarding reset) and the
/// Sounds tab (content + player) act on the same instances `AppRootView` owns.
struct RootTabView: UIViewControllerRepresentable {
  let onboardingStore: any OnboardingProgressStore
  let accountStore: any AccountStore
  let subscriptionStore: any SubscriptionStore
  /// The premium answer every lock reads — threaded beside the store it wraps.
  let premiumAccess: PremiumAccess
  /// Rides along with the subscription store: the paywall opens from inside the
  /// You tab and its footer has to link somewhere real.
  let legalLinks: LegalLinks
  let soundRepository: any SoundContentRepository
  let soundPlayer: any SoundPlaying
  let listenReporter: any ListenReporting
  let practiceStore: any PracticeStore
  let heartLedger: HeartLedger
  let gardenStore: GardenStore
  let playlistStore: PlaylistStore
  let moodStore: MoodStore
  let passportStore: PassportStore
  let continuityWitness: ContinuityWitness
  let languageStore: LanguageStore
  let reminderStore: ReminderStore
  let pauseSession: GlobalPauseSession
  let pauseRepository: any PauseEventRepository
  let moderationStore: ModerationStore
  let inviteStore: InviteStore
  let imageLoader: any ImageLoading
  let fullScreenImageLoader: any ImageLoading
  let videoCache: VideoCache?
  let deepLinks: DeepLinkInbox

  func makeUIViewController(context: Context) -> MainTabController {
    MainTabController(
      onboardingStore: onboardingStore,
      accountStore: accountStore,
      subscriptionStore: subscriptionStore,
      premiumAccess: premiumAccess,
      legalLinks: legalLinks,
      soundRepository: soundRepository,
      soundPlayer: soundPlayer,
      listenReporter: listenReporter,
      practiceStore: practiceStore,
      heartLedger: heartLedger,
      gardenStore: gardenStore,
      playlistStore: playlistStore,
      moodStore: moodStore,
      passportStore: passportStore,
      continuityWitness: continuityWitness,
      languageStore: languageStore,
      reminderStore: reminderStore,
      pauseSession: pauseSession,
      pauseRepository: pauseRepository,
      moderationStore: moderationStore,
      inviteStore: inviteStore,
      imageLoader: imageLoader,
      fullScreenImageLoader: fullScreenImageLoader,
      videoCache: videoCache,
      deepLinks: deepLinks
    )
  }

  func updateUIViewController(_ controller: MainTabController, context: Context) {}
}

#Preview {
  RootTabView(
    onboardingStore: OnboardingProgressDefaultsStore(),
    accountStore: PreviewAccountStore(),
    subscriptionStore: PreviewSubscriptionStore(),
    premiumAccess: PremiumAccess(store: PreviewSubscriptionStore()),
    legalLinks: .placeholder,
    soundRepository: FixtureSoundContentRepository(),
    soundPlayer: SoundPlayer(),
    listenReporter: MockListenReporter(),
    practiceStore: MockPracticeStore(),
    heartLedger: .sample,
    gardenStore: .sample,
    playlistStore: .sample,
    moodStore: .sample,
    passportStore: PassportStore(remote: nil),
    continuityWitness: .unwitnessed,
    languageStore: .preview,
    reminderStore: .previewOff,
    pauseSession: GlobalPauseSession(
      clock: SyncedClock(),
      repository: FixturePauseEventRepository()
    ),
    pauseRepository: FixturePauseEventRepository(),
    moderationStore: ModerationStore(remote: MockModerationRemote()),
    inviteStore: .preview(),
    imageLoader: FixtureImageLoader(),
    fullScreenImageLoader: FixtureImageLoader(),
    videoCache: nil,
    deepLinks: DeepLinkInbox(
      loungeURL: DeepLink.loungePlaceholder,
      inviteURL: InviteLink.basePlaceholder
    )
  )
  .ignoresSafeArea()
}
