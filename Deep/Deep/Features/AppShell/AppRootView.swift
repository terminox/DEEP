import SwiftUI

/// The app's SwiftUI root and composition point. It owns `AppDependencies`
/// (the API client + all app-lifetime stores) and decides among three phases:
///
///  - **restoring** — a calm, breathing launch beat while any saved session is
///    confirmed with the backend, so a returning user never flashes the welcome
///    screen.
///  - **flow** — the onboarding + auth flow (welcome → quiz → mind tree →
///    sign-up → shaping, or welcome → log in).
///  - **main** — the UIKit tab shell, once the user is authenticated *and* their
///    onboarding is complete.
///
/// One moonCream + atmosphere backdrop persists beneath every phase, so
/// hand-offs crossfade atmosphere-to-atmosphere and the soft drift's veil blur
/// only ever touches the loading text — never `AtmosphereBackground`, whose
/// internally blurred orbs would rasterize into hard-edged discs under an
/// animated outer blur. Leaving the loading beat is a staged exhale that
/// `bootstrap()` conducts explicitly — never a removal transition, which
/// SwiftUI skips outright on the beat's self-updating breath timeline: the
/// text exhales away in place, the destination surfaces beneath its tail
/// after a beat of stillness (the flow rising in on an unveiled soft drift,
/// the main shell as a plain crossfade — blurring the onboarding's live video
/// or the hosted UIKit tab shell would force an offscreen pass every frame),
/// and the by-then invisible beat is unmounted once everything settles.
/// Dependencies are injected into the environment for all branches.
struct AppRootView: View {
  @State private var deps = AppDependencies()
  @State private var didRestore = false
  /// Sends the launch beat's breathing text away; the beat itself stays
  /// mounted (transparent) until `beatDismissed`, so its exhale is a plain
  /// state animation rather than a skippable exit transition.
  @State private var beatExhaled = false
  @State private var beatDismissed = false
  @Environment(\.scenePhase) private var scenePhase

  private enum Phase: Equatable { case restoring, flow, main }

  /// The staged hand-off's single source of truth. Private — these values
  /// choreograph only this screen's launch send-off; the exhale itself keeps
  /// the `.exhale` motion token's tempo.
  private enum Handoff {
    /// The quiet between the text beginning its exhale and the destination
    /// starting to surface beneath it.
    static let stillness: TimeInterval = 0.55
    /// Margin after the destination starts arriving before the by-then
    /// invisible beat is unmounted.
    static let settle: TimeInterval = 0.3
  }

  private var phase: Phase {
    guard didRestore else { return .restoring }
    return (deps.accountStore.isSignedIn && deps.onboardingStore.hasCompletedOnboarding)
      ? .main : .flow
  }

  var body: some View {
    ZStack {
      // The one persistent backdrop: every phase renders over this identical
      // moonCream + atmosphere, so crossfades never dip and no transition ever
      // blurs the atmosphere itself. Behind the opaque main shell the drift
      // settles, so the resting orbs cost nothing per frame.
      Color.moonCream.ignoresSafeArea()
      AtmosphereBackground(animated: phase != .main)

      switch phase {
      case .restoring:
        Color.clear
      case .main:
        RootTabView(
          onboardingStore: deps.onboardingStore,
          accountStore: deps.accountStore,
          subscriptionStore: deps.subscriptionStore,
          premiumAccess: deps.premiumAccess,
          legalLinks: deps.config.legal,
          soundRepository: deps.soundRepository,
          soundPlayer: deps.soundPlayer,
          listenReporter: deps.listenReporter,
          practiceStore: deps.practiceStore,
          heartLedger: deps.heartLedger,
          gardenStore: deps.gardenStore,
          playlistStore: deps.playlistStore,
          moodStore: deps.moodStore,
          passportStore: deps.passportStore,
          continuityWitness: deps.continuityWitness,
          languageStore: deps.languageStore,
          reminderStore: deps.reminderStore,
          pauseSession: deps.pauseSession,
          pauseRepository: deps.pauseRepository,
          moderationStore: deps.moderationStore,
          inviteStore: deps.inviteStore,
          imageLoader: deps.imageLoader,
          fullScreenImageLoader: deps.fullScreenImageLoader,
          videoCache: deps.videoCache,
          deepLinks: deps.deepLinks
        )
        .ignoresSafeArea()
        .transition(.opacity)
      case .flow:
        OnboardingCoordinatorView()
          .transition(.softDrift(veils: false))
      }

      // Above the destination, so the exhaling text finishes over whatever
      // surfaces beneath it.
      if !beatDismissed {
        BreatheLoadingView(drawsBackdrop: false, exhaled: beatExhaled)
      }
    }
    .animation(.hush, value: phase)
    // Re-key the whole tree on the language choice. SwiftUI caches resolved
    // copy per view identity, so a picked language only reaches every screen
    // if those identities are replaced. The stores live on `deps`, above this
    // `.id`, so nothing stateful — audio, the pause session, the ledger — is
    // torn down by the swap; only the views that render the copy are.
    .id(deps.languageStore.selection)
    // Every localized `Text` in the tree resolves its String Catalog entry
    // through this locale, so the in-app picker reaches screens that know
    // nothing about it. Copy resolved outside a view body reads the ambient
    // twin, `Locale.app` / `Bundle.app`.
    .environment(\.locale, deps.languageStore.locale)
    .environment(\.languageStore, deps.languageStore)
    .environment(\.reminderStore, deps.reminderStore)
    .environment(\.accountStore, deps.accountStore)
    .environment(\.onboardingStore, deps.onboardingStore)
    .environment(\.onboardingRemote, deps.onboardingRemote)
    .environment(\.subscriptionStore, deps.subscriptionStore)
    .environment(\.premiumAccess, deps.premiumAccess)
    .environment(\.legalLinks, deps.config.legal)
    .environment(\.soundContentRepository, deps.soundRepository)
    .environment(\.practiceStore, deps.practiceStore)
    .environment(\.listenReporter, deps.listenReporter)
    .environment(\.heartLedger, deps.heartLedger)
    .environment(\.gardenStore, deps.gardenStore)
    .environment(\.playlistStore, deps.playlistStore)
    .environment(\.moodStore, deps.moodStore)
    .environment(\.inviteStore, deps.inviteStore)
    .environment(\.imageLoader, deps.imageLoader)
    .environment(\.videoCache, deps.videoCache)
    .task { await bootstrap() }
    // Universal links (`deeppeace.space/lounge`, `/invite/…`) arrive here, warm
    // or cold. The signed-in shell follows a waiting link. Onboarding has nowhere
    // to take one, so it keeps an invite for afterwards and any other link just
    // opens the app. While the session is still restoring it waits for the answer.
    .onOpenURL { url in
      deps.deepLinks.receive(url)
      if phase == .flow { setLinkAside() }
    }
    // Returning to the foreground retries the practice journal's and the
    // listen reporter's offline queues, picks up sessions recorded on other
    // installs, and re-pulls the garden (plant + sunlight + wallet) and the
    // saved sounds from the server.
    .onChange(of: scenePhase) { _, phase in
      // A suspended app misses the midnight and time zone notifications.
      if phase == .active { deps.moodStore.refreshToday() }
      guard phase == .active, didRestore else { return }
      // The reminder queue is a rolling eight-week window of individually
      // dated requests, so coming forward is what rolls it on. It also
      // re-reads the permission (which can be switched off in iOS Settings
      // while the app sleeps) and drops today's nudge if the day's practice
      // has since been done — a DEEP Session goal or a Global Pause. Outside
      // the signed-in guard: a queue left pointing at yesterday should be
      // corrected either way.
      Task { await rescheduleReminder() }
      guard deps.accountStore.isSignedIn else { return }
      // The server is the authority on DEEP Premium, and a membership can
      // start, lapse or be refunded while the app sleeps. A flip re-fetches
      // the content whose withheld audio was baked in (see `PremiumAccess.contentEpoch`).
      Task { await deps.premiumAccess.refresh() }
      Task {
        async let garden: Void = deps.gardenStore.refresh()
        async let playlist: Void = deps.playlistStore.refresh()
        async let mood: Void = deps.moodStore.refresh()
        async let friends: Void = deps.inviteStore.refresh()
        async let listens: Void = deps.listenReporter.flush()
        await deps.practiceStore.refresh()
        await garden
        await playlist
        await mood
        await friends
        await listens
        // Practice may have arrived from another install, settling whether
        // today's goal is met — so the window is rebuilt on the fresh answer.
        await rescheduleReminder()
      }
    }
    // An in-app sign-in or sign-up completing (flow → main) pulls the fresh
    // account's garden (plant + sunlight + wallet) and practice journal the
    // moment the shell opens — bootstrap only covers launch, so without this
    // the garden sits on its skeleton until a manual pull. Runs after the
    // onboarding sync (the gate opens once `completeOnboarding()` lands), so
    // a just-picked Mind Tree is already the server's selected plant. Launch
    // itself arrives restoring → main and is refreshed by `bootstrap()`.
    .onChange(of: phase) { old, new in
      if new == .flow { setLinkAside() }
      guard old == .flow, new == .main else { return }
      if let landing = deps.inviteStore.takeLanding() {
        deps.deepLinks.open(.invite(InviteLink(destination: landing)))
      }
      Task {
        async let garden: Void = deps.gardenStore.refresh()
        async let playlist: Void = deps.playlistStore.refresh()
        async let mood: Void = deps.moodStore.refresh()
        async let friends: Void = deps.inviteStore.refresh()
        async let listens: Void = deps.listenReporter.flush()
        await deps.practiceStore.refresh()
        await garden
        await playlist
        await mood
        await friends
        await listens
      }
    }
  }

  /// Takes the waiting link out while onboarding is on screen. An invite is
  /// kept for sign-up to ask about, and for where to land afterwards.
  private func setLinkAside() {
    if case .invite(let link) = deps.deepLinks.take() { deps.inviteStore.keepForLater(link) }
  }

  /// Rebuilds the reminder window against today's practice. The store owns the
  /// rules; the shell only supplies the one fact the store deliberately
  /// doesn't know — whether today is already practised (the goal's minutes
  /// met, or a Global Pause sat).
  private func rescheduleReminder() async {
    await deps.reminderStore.reschedule(
      practisedToday: deps.practiceStore.reminderRestsToday
    )
  }

  private func bootstrap() async {
    // Hold the breathing beat at least this long, however fast restore runs —
    // a flash of the loading screen reads as a glitch, not a breath.
    async let floor: Void? = try? Task.sleep(for: .breatheFloor)
    await deps.accountStore.restore()
    if deps.accountStore.isSignedIn {
      // Concurrent: none depends on another, and against an unreachable
      // dev host their timeouts overlap instead of stacking. The garden pull
      // also hydrates the heart ledger (the wallet rides the same response).
      async let refreshed: Void = deps.practiceStore.refresh()
      async let gardenRefreshed: Void = deps.gardenStore.refresh()
      async let playlistRefreshed: Void = deps.playlistStore.refresh()
      async let moodRefreshed: Void = deps.moodStore.refresh()
      async let friendsRefreshed: Void = deps.inviteStore.refresh()
      // Listens finished offline (or cut off by a kill) go out on launch.
      async let listensFlushed: Void = deps.listenReporter.flush()
      // The session restore's `/me` usually carried the DEEP Premium answer
      // already; ask only if it didn't (an older server, or offline).
      async let premiumAnswered: Void = deps.premiumAccess.refreshIfUnanswered()
      if let profile = try? await deps.onboardingRemote.fetchProfile() {
        deps.onboardingStore.hydrate(
          quizAnswers: profile.quizAnswers,
          mindTree: profile.mindTree,
          completed: profile.completed
        )
      }
      await refreshed
      await gardenRefreshed
      await playlistRefreshed
      await moodRefreshed
      await friendsRefreshed
      await listensFlushed
      await premiumAnswered
    }
    _ = await floor
    // The staged send-off: text exhales in place, the destination surfaces
    // through its tail after a beat of stillness, and the transparent shell
    // is dismissed once settled. Conducted here because a removal transition
    // would be skipped over the beat's self-updating breath timeline.
    withAnimation(.exhale) { beatExhaled = true }
    try? await Task.sleep(for: .seconds(Handoff.stillness))
    withAnimation(.hush) { didRestore = true }
    try? await Task.sleep(for: .seconds(Handoff.settle))
    beatDismissed = true
  }
}

#Preview("App root") {
  AppRootView()
}
