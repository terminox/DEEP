import SwiftUI
import UIKit

/// Composition root for the Global Pause tab, in UIKit. Owns the navigation
/// controller, the shared Earth scene, and the ONE `GlobalPauseCardView`
/// (which the card-lift transition re-parents between Fuku's Lounge and the
/// presented session). Leaf content stays SwiftUI and routes back through the injected
/// environment actions (`openCollection`, `openCollectionList`), so no leaf
/// ever hosts a navigation container. The mini player is not this tab's
/// concern: it lives in the tab bar's bottom accessory, owned by
/// `MainTabController`, and extends the bottom safe area here automatically.
final class GlobalPauseCoordinatorController: UIViewController {
  private let player: any SoundPlaying
  private let soundRepository: any SoundContentRepository
  /// The premium answer and the stores behind it, injected into every hosted
  /// screen: the SwiftUI environment doesn't cross into this UIKit tab, and on
  /// its defaults a paying member would be told premium content is locked.
  /// `legalLinks` and `playlistStore` ride along for the same reason — the
  /// paywall's footer and a collection's save-to-playlist menu.
  private let subscriptionStore: any SubscriptionStore
  private let premiumAccess: PremiumAccess
  private let legalLinks: LegalLinks
  private let playlistStore: PlaylistStore
  /// The picked language. Its locale is re-applied to every hosted screen for
  /// the same reason as the rest: without it they resolve their copy against
  /// the device language instead.
  private let languageStore: LanguageStore
  /// Threaded through for the home feed's DEEP Session doorway — a session
  /// launched from this tab must credit the shared journal, ledger and garden.
  private let practiceStore: any PracticeStore
  private let heartLedger: HeartLedger
  private let gardenStore: GardenStore
  private let continuityWitness: ContinuityWitness
  private let accountStore: any AccountStore
  private let pauseSession: GlobalPauseSession
  private let pauseRepository: any PauseEventRepository
  private let moderationStore: ModerationStore
  private let inviteStore: InviteStore
  private let imageLoader: any ImageLoading
  /// What the lounge's share pill sends.
  private let loungeURL: URL
  private let scene = GlobalPauseEarthScene()
  private let navigation = UINavigationController()
  /// Pushed screens that draw their own top (the paywall), so the system bar
  /// stays hidden over them as it does over the root feed. Weak, so a popped
  /// screen leaves on its own.
  private let barlessScreens = NSHashTable<UIViewController>.weakObjects()
  /// The lounge while it is on the stack, so a link into it can tell it is
  /// already there.
  private weak var lobbyHost: UIViewController?
  /// The DEEP Session start screen while it is on the stack, on the same terms.
  private weak var sessionHost: UIViewController?

  /// The session audio, alive only while the experience is presented.
  private var sessionAudio: GlobalPauseAudioPlayer?
  /// Fuku's radio, owned here rather than by the lounge so the meditation can
  /// silence it on its way in — a pushed screen is still on the stack while a
  /// session is presented over it, so its own teardown never runs.
  private let loungeRadio = LoungeRadioPlayer()

  /// The single shared card — lounge hero and session content in one instance.
  private lazy var card: GlobalPauseCardView = {
    let card = GlobalPauseCardView(scene: scene)
    card.onTap = { [weak self] in self?.presentSession() }
    // The countdown must tick on server time — dev time travel moves serverNow
    // far from the wall clock, and the boundary flips follow the same clock.
    card.chrome.now = { [clock = pauseSession.clock] in clock.now }
    return card
  }()

  // UIKit does not retain transitioning delegates; the coordinator must.
  private lazy var cardLiftTransition = GlobalPauseCardLiftTransition(
    card: { [weak self] in self?.card }
  )

  /// True for the beat between the card tap and the actual presentation,
  /// while the chrome pre-fade plays — guards against a stacked second tap.
  private var isPreparingSession = false

  init(
    soundPlayer: any SoundPlaying,
    soundRepository: any SoundContentRepository,
    subscriptionStore: any SubscriptionStore,
    premiumAccess: PremiumAccess,
    legalLinks: LegalLinks,
    playlistStore: PlaylistStore,
    languageStore: LanguageStore,
    practiceStore: any PracticeStore,
    heartLedger: HeartLedger,
    gardenStore: GardenStore,
    continuityWitness: ContinuityWitness,
    accountStore: any AccountStore,
    pauseSession: GlobalPauseSession,
    pauseRepository: any PauseEventRepository,
    moderationStore: ModerationStore,
    inviteStore: InviteStore,
    imageLoader: any ImageLoading,
    loungeURL: URL
  ) {
    self.player = soundPlayer
    self.soundRepository = soundRepository
    self.subscriptionStore = subscriptionStore
    self.premiumAccess = premiumAccess
    self.legalLinks = legalLinks
    self.playlistStore = playlistStore
    self.languageStore = languageStore
    self.practiceStore = practiceStore
    self.heartLedger = heartLedger
    self.gardenStore = gardenStore
    self.continuityWitness = continuityWitness
    self.accountStore = accountStore
    self.pauseSession = pauseSession
    self.pauseRepository = pauseRepository
    self.moderationStore = moderationStore
    self.inviteStore = inviteStore
    self.imageLoader = imageLoader
    self.loungeURL = loungeURL
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    overrideUserInterfaceStyle = .light

    navigation.setViewControllers([makeHomeController()], animated: false)
    navigation.setNavigationBarHidden(true, animated: false)
    navigation.navigationBar.tintColor = .deepPlum
    navigation.delegate = self

    embedNavigation()

    // Hiding the bar kills the edge-swipe pop: UIKit clears the recognizer's
    // delegate-driven activation and re-disables it around every transition.
    // Own the delegate here and re-arm in `didShow` (below) so pushed detail
    // screens can always swipe back.
    navigation.interactivePopGestureRecognizer?.delegate = self
    navigation.interactivePopGestureRecognizer?.isEnabled = true

    // Resolve tonight's schedule immediately: the feed countdown needs it
    // long before the lobby is ever opened.
    Task { await pauseSession.start() }
    observeLiveForChrome()
  }

  /// Keeps the card honest about the nightly meditation — the session computes
  /// the state (schedule line, countdown, live), the card renders it — via the
  /// `observeHasTrack` re-arming pattern.
  private func observeLiveForChrome() {
    let state = withObservationTracking {
      pauseSession.cardState
    } onChange: { [weak self] in
      Task { @MainActor [weak self] in self?.observeLiveForChrome() }
    }
    card.setChromeState(state, animated: viewIfLoaded?.window != nil)
  }

  // MARK: - Children

  private func embedNavigation() {
    addChild(navigation)
    navigation.view.frame = view.bounds
    navigation.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(navigation.view)
    navigation.didMove(toParent: self)
  }

  private func makeHomeController() -> UIViewController {
    let root = GlobalPauseHomeView()
      .environment(\.soundContentRepository, soundRepository)
      .environment(\.openCollection) { [weak self] collection in self?.showCollection(collection) }
      .environment(\.openCollectionList) { [weak self] title, collections in
        self?.showCollectionList(title: title, collections: collections)
      }
      .environment(\.openFukuLounge) { [weak self] in self?.showLobby() }
      .environment(\.openDeepSession) { [weak self] session in self?.showDeepSession(session) }
      .environment(\.soundPlayer, player)
      .environment(\.practiceStore, practiceStore)
      .environment(\.heartLedger, heartLedger)
      .environment(\.gardenStore, gardenStore)
      .environment(\.continuityWitness, continuityWitness)
      .environment(\.accountStore, accountStore)
      .environment(\.globalPauseSession, pauseSession)
      .environment(\.pauseEventRepository, pauseRepository)
      .environment(\.imageLoader, imageLoader)
      .modifier(hostedEnvironment)
      .preferredColorScheme(.light)
    let host = UIHostingController(rootView: root)
    host.view.backgroundColor = .clear
    // Screens pushed from the (title-less) home get a chevron-only system
    // back button instead of a "Back" label.
    host.navigationItem.backButtonDisplayMode = .minimal
    return host
  }

  // MARK: - Routing

  /// The premium answer, the stores behind it, the paywall's legal links and
  /// door, the saved sounds and the picked language — re-applied to every
  /// screen this tab hosts, because the SwiftUI environment can't cross the
  /// UIKit boundary. Without it a hosted screen reads the hermetic defaults: a
  /// paying member sees locks, and the copy follows the device language.
  private var hostedEnvironment: HostedEnvironment {
    HostedEnvironment(
      locale: languageStore.locale,
      subscriptionStore: subscriptionStore,
      premiumAccess: premiumAccess,
      legalLinks: legalLinks,
      playlistStore: playlistStore,
      openPaywall: { [weak self] source in self?.showPaywall(source) }
    )
  }

  /// Pushes the real DEEP Sound collection detail, asking the real premium
  /// answer rather than the environment's "not subscribed" default.
  private func showCollection(_ collection: SoundCollection) {
    push(
      CollectionDetailView(collection: collection, bottomInset: .rhythm)
        .environment(\.soundPlayer, player)
        .environment(\.soundContentRepository, soundRepository)
        .environment(\.imageLoader, imageLoader)
        .environment(\.openTeacher) { [weak self] page in self?.showTeacher(page) }
        .modifier(hostedEnvironment)
    )
  }

  /// One teacher's page inside a collection, hosted like the collection.
  private func showTeacher(_ page: TeacherPage) {
    push(
      TeacherDetailView(page: page, bottomInset: .rhythm)
        .environment(\.soundPlayer, player)
        .environment(\.soundContentRepository, soundRepository)
        .environment(\.imageLoader, imageLoader)
        .modifier(hostedEnvironment)
    )
  }

  private func showCollectionList(title: String, collections: [SoundCollection]) {
    push(
      CollectionListView(title: title, collections: collections)
        .environment(\.soundPlayer, player)
        .environment(\.openCollection) { [weak self] collection in
          self?.showCollection(collection)
        }
        .environment(\.imageLoader, imageLoader)
        .modifier(hostedEnvironment)
    )
  }

  /// - Parameter showsNavigationBar: `false` for a screen that draws its own
  ///   top, like the paywall; the delegate keeps the bar hidden over it.
  @discardableResult
  private func push(
    _ leaf: some View,
    showsNavigationBar: Bool = true,
    animated: Bool = true
  ) -> UIViewController {
    let host = UIHostingController(rootView: leaf.preferredColorScheme(.light))
    host.view.backgroundColor = .clear
    // Before the push: the delegate's `willShow` runs inside it.
    if !showsNavigationBar { barlessScreens.add(host) }
    navigation.pushViewController(host, animated: animated)
    return host
  }

  /// The DEEP Premium invitation, pushed like the Sounds and You tabs push it.
  /// It draws its own atmosphere — a SwiftUI presentation background would
  /// never reach a hosting controller — and hides the bar; "Not right now" and
  /// a finished purchase both step back to whatever opened it.
  private func showPaywall(_ source: PaywallSource) {
    // A second tap during the push must not stack another one.
    if let top = navigation.topViewController, barlessScreens.contains(top) { return }
    push(
      PaywallView(source: source) { [weak self] in self?.finishPaywall() }
        .modifier(hostedEnvironment),
      showsNavigationBar: false
    )
  }

  private func finishPaywall() {
    guard let top = navigation.topViewController, barlessScreens.contains(top) else { return }
    navigation.popViewController(animated: true)
  }

  /// Fuku's Lounge rides the system push (the card-lift into the session is
  /// the tab's one hero transition). The lounge is the card's only seat now,
  /// so pushing here adopts it directly.
  private func showLobby(animated: Bool = true) {
    lobbyHost = push(
      GlobalPauseLobbyView(card: card)
        .environment(\.loungeURL, loungeURL)
        .environment(\.globalPauseSession, pauseSession)
        .environment(\.pauseEventRepository, pauseRepository)
        // Report and Block are offered only to a signed-in member.
        .environment(\.accountStore, accountStore)
        .environment(\.moderationStore, moderationStore)
        .environment(\.loungeRadio, loungeRadio)
        .environment(\.soundPlayer, player)
        .modifier(hostedEnvironment),
      animated: animated
    )
  }

  /// Opens Fuku's Lounge from a link: straight from the root, whatever this
  /// tab had open, unless the lounge is already what the member sees. Without
  /// a window (a cold launch, before the shell is on screen) it is simply
  /// there when the tab first appears.
  func openLounge() {
    loadViewIfNeeded()
    if let lobbyHost, navigation.topViewController === lobbyHost { return }
    navigation.popToRootViewController(animated: false)
    showLobby(animated: view.window != nil)
  }

  /// The DEEP Session threshold rides the system push like any other leaf, so
  /// the tab bar, mini player and back chevron stay with it; the practice
  /// itself lifts up over the whole shell from there. The environment is
  /// re-injected because SwiftUI's can't cross the UIKit boundary.
  private func showDeepSession(_ session: DeepSession, animated: Bool = true) {
    sessionHost = push(
      DeepSessionIntroView(session: session)
        .environment(\.soundPlayer, player)
        .environment(\.practiceStore, practiceStore)
        .environment(\.heartLedger, heartLedger)
        .environment(\.gardenStore, gardenStore)
        .environment(\.continuityWitness, continuityWitness)
        .environment(\.accountStore, accountStore)
        .environment(\.inviteStore, inviteStore)
        .modifier(hostedEnvironment),
      animated: animated
    )
  }

  /// Opens the DEEP Session start screen from a link, the way `openLounge`
  /// opens the lounge. The practice waits for the member to begin it.
  func openDeepSession() {
    loadViewIfNeeded()
    if let sessionHost, navigation.topViewController === sessionHost { return }
    navigation.popToRootViewController(animated: false)
    showDeepSession(DeepSessionLibrary.balancingBreath, animated: view.window != nil)
  }

  /// Returns to the feed, whatever this tab had open.
  func openHome() {
    loadViewIfNeeded()
    navigation.popToRootViewController(animated: view.window != nil)
  }

  private func presentSession() {
    // The session is the live meditation only — outside the nightly window
    // the card's tap rests (its caption already carries the countdown).
    guard pauseSession.isMeditationLive, !isPreparingSession else { return }

    // The card can summon the session from a screen presented over the feed
    // (Fuku's Lounge borrows the card). Always lift from — and stack onto —
    // whatever is frontmost, so the flight lands above the summoning screen;
    // the close must then dismiss from that same presenter, because
    // dismissing from the coordinator would tear down the whole stack.
    var presenter: UIViewController = self
    while let next = presenter.presentedViewController { presenter = next }
    guard !(presenter is GlobalPauseSessionController) else { return }

    // The beat before the lift: title, caption, pill and hairline vanish
    // completely while the card still rests in its slot, hold a breath, then
    // fly. Disabling the card keeps a second tap from stacking a present.
    isPreparingSession = true
    card.isEnabled = false
    UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) { [card] in
      card.chrome.alpha = 0
      card.borderView.alpha = 0
    } completion: { [weak self, weak presenter] _ in
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
        self?.performSessionPresentation(from: presenter)
      }
    }
  }

  private func performSessionPresentation(from presenter: UIViewController?) {
    isPreparingSession = false

    // The live window can close during the beat — restore the card to rest
    // instead of presenting a session that is already over.
    guard pauseSession.isMeditationLive, let presenter else {
      UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) { [card] in
        card.chrome.alpha = 1
        card.borderView.alpha = 1
      }
      card.isEnabled = true
      return
    }

    // The session owns its own audio, so the shared player pauses (its track
    // stays loaded — the mini player resumes where it left off, the DEEP
    // Session precedent). A fresh engine per presentation keeps teardown
    // trivially complete.
    player.yieldAudio()
    // Fuku hands the room over: the lounge may still be on the stack underneath
    // this presentation, and its set must not play under the meditation.
    loungeRadio.stop()
    let audio = GlobalPauseAudioPlayer()
    sessionAudio = audio

    let controller = GlobalPauseSessionController(
      session: pauseSession,
      scene: scene,
      audio: audio,
      practiceStore: practiceStore,
      heartLedger: heartLedger,
      gardenStore: gardenStore,
      continuityWitness: continuityWitness,
      accountStore: accountStore,
      inviteStore: inviteStore,
      imageLoader: imageLoader,
      locale: languageStore.locale
    ) { [weak self, weak presenter] in
      presenter?.dismiss(animated: true)
      self?.sessionAudio = nil
    }
    controller.modalPresentationStyle = .custom
    controller.transitioningDelegate = cardLiftTransition
    // Catch any dismissal that bypasses the close button, so the card can
    // always be handed back to the feed.
    controller.presentationController?.delegate = self

    presenter.present(controller, animated: true)
  }
}

extension GlobalPauseCoordinatorController: UIAdaptivePresentationControllerDelegate {
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    // Safety net: if a dismissal bypassed the animator's handoff, return the
    // orphaned card to its feed slot.
    guard !(card.superview is GlobalPauseCardSlotView), let slot = card.homeSlot else { return }
    card.removeFromSuperview()
    slot.adopt(card)
    card.endGlobeFlight(isLobby: false)
    card.applyRestState(isLobby: false)
  }
}

extension GlobalPauseCoordinatorController: UIGestureRecognizerDelegate {
  /// Allows the edge-swipe pop only when there is something to pop — beginning
  /// it on the root screen freezes the navigation controller.
  func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    navigation.viewControllers.count > 1
  }
}

extension GlobalPauseCoordinatorController: UINavigationControllerDelegate {
  /// The root feed owns its chrome (no bar); pushed leaves need the system bar
  /// for the back button and their inline title, so visibility follows depth —
  /// except over a screen that draws its own top (the paywall).
  func navigationController(
    _ navigationController: UINavigationController,
    willShow viewController: UIViewController,
    animated: Bool
  ) {
    navigationController.setNavigationBarHidden(hidesBar(over: viewController), animated: animated)
    // An abandoned edge-swipe leaves the screen it started on in place, but
    // the bar has already been set for the one it was heading to.
    navigationController.transitionCoordinator?.notifyWhenInteractionChanges {
      [weak self, weak navigationController] context in
      guard context.isCancelled,
            let self,
            let navigationController,
            let staying = context.viewController(forKey: .from)
      else { return }
      navigationController.setNavigationBarHidden(self.hidesBar(over: staying), animated: false)
    }
  }

  /// The root feed and the screens that draw their own top go without a bar.
  private func hidesBar(over viewController: UIViewController) -> Bool {
    viewController === navigation.viewControllers.first || barlessScreens.contains(viewController)
  }

  func navigationController(
    _ navigationController: UINavigationController,
    didShow viewController: UIViewController,
    animated: Bool
  ) {
    // With the bar hidden, UIKit re-disables the pop gesture on every
    // transition — re-arm it whenever a pushed screen is on top.
    navigationController.interactivePopGestureRecognizer?.isEnabled =
      navigationController.viewControllers.count > 1
  }
}

/// The environment the Global Pause tab re-applies to each hosted screen. One
/// modifier, so no push site can forget a piece of it.
private struct HostedEnvironment: ViewModifier {
  let locale: Locale
  let subscriptionStore: any SubscriptionStore
  let premiumAccess: PremiumAccess
  let legalLinks: LegalLinks
  let playlistStore: PlaylistStore
  /// Pushes the paywall onto this tab's stack — the door a locked sound opens.
  let openPaywall: (PaywallSource) -> Void

  func body(content: Content) -> some View {
    content
      .environment(\.locale, locale)
      .environment(\.subscriptionStore, subscriptionStore)
      .environment(\.premiumAccess, premiumAccess)
      .environment(\.legalLinks, legalLinks)
      .environment(\.playlistStore, playlistStore)
      .environment(\.openPaywall, openPaywall)
  }
}
