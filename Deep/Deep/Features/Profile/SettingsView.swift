import SwiftUI
import StoreKit

/// The system settings, pushed from the gear in the You tab's header —
/// identity (with the non-actionable plan chip) up top, then Calm-inspired
/// cards of purely actionable rows: subscription (manage / restore) and
/// account (log out / delete), closing on a quiet version footer.
///
/// It reads the *shared* stores (threaded down from `AppRootView` through the
/// tab shell), so resetting onboarding here flips the gate `AppRootView`
/// watches and crossfades back to onboarding.
///
/// The back button is the system's on purpose: a custom close control on a
/// pushed screen silently costs the interactive edge-swipe pop.
struct SettingsView: View {
  @Environment(\.accountStore) private var accountStore
  @Environment(\.onboardingStore) private var onboardingStore
  @Environment(\.subscriptionStore) private var subscriptionStore
  @Environment(\.premiumAccess) private var premiumAccess
  @Environment(\.openURL) private var openURL
  @Environment(\.practiceStore) private var practiceStore
  @Environment(\.listenReporter) private var listenReporter
  @Environment(\.gardenStore) private var gardenStore
  @Environment(\.heartLedger) private var heartLedger
  @Environment(\.continuityWitness) private var continuityWitness
  @Environment(\.playlistStore) private var playlistStore
  @Environment(\.moodStore) private var moodStore
  @Environment(\.languageStore) private var languageStore
  @Environment(\.reminderStore) private var reminderStore
  @Environment(\.openLanguage) private var openLanguage
  @Environment(\.openDailyReminder) private var openDailyReminder
  @Environment(\.openPaywall) private var openPaywall
  @Environment(\.openBlockedMembers) private var openBlockedMembers
  @Environment(\.moderationStore) private var moderationStore
  @Environment(\.inviteStore) private var inviteStore
  @Environment(\.legalLinks) private var legalLinks

  @State private var showLogoutConfirm = false
  @State private var showDeleteConfirm = false
  @State private var showManageSubscriptions = false
  @State private var restorePhase: RestorePhase = .idle
  @State private var isDeletingAccount = false
  @State private var deleteFailed = false
  @State private var isLoggingOut = false
  @State private var showUnsyncedConfirm = false
  #if EXPERIMENTS
  @State private var experiment: ExperimentLaunch?
  #endif

  private enum RestorePhase: Equatable {
    case idle, working, restored, failed
  }

  private var account: Account? { accountStore.account }

  var body: some View {
    ZStack {
      AtmosphereBackground()

      ScrollView {
        VStack(spacing: .rhythm) {
          identityHeader
          preferencesSection
          #if EXPERIMENTS
          experimentsSection
          #endif
          membershipSection
          communitySection
          accountSection
          footer
        }
        .padding(.horizontal, .edge)
        .padding(.top, .rhythm)
        .padding(.bottom, 40)
      }
      .scrollIndicators(.hidden)
    }
    .navigationTitle("Settings")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(.hidden, for: .navigationBar)
    .task { await subscriptionStore.loadPlans() }
    .manageSubscriptionsSheet(isPresented: $showManageSubscriptions)
    #if EXPERIMENTS
    .fullScreenCover(item: $experiment) { launch in launch.destination }
    #endif
    .confirmationDialog(
      "Log out of DEEP?",
      isPresented: $showLogoutConfirm,
      titleVisibility: .visible
    ) {
      Button("Log out", role: .destructive, action: logOut)
      Button("Stay", role: .cancel) {}
    } message: {
      Text("You'll start fresh from the welcome flow. What you've shared stays safe.")
    }
    .alert("Delete your account?", isPresented: $showDeleteConfirm) {
      Button("Delete", role: .destructive, action: deleteAccount)
      Button("Cancel", role: .cancel) {}
    } message: {
      // One literal, not a `+` chain: concatenation yields a plain `String`,
      // which `Text` renders verbatim instead of looking it up.
      Text("""
        This permanently erases your account and everything you've shared. \
        If you have a DEEP Premium subscription, cancel it separately in your \
        App Store settings — deleting your account doesn't cancel billing.
        """)
    }
    .alert("Something went wrong", isPresented: $deleteFailed) {
      Button("OK", role: .cancel) {}
    } message: {
      Text("We couldn't delete your account. Please try again in a moment.")
    }
    // Logging out empties this phone's journal, so practice the server hasn't
    // received yet would be lost — the member decides, knowing that.
    .alert("Some practice hasn't synced yet", isPresented: $showUnsyncedConfirm) {
      Button("Log out anyway", role: .destructive) {
        Task { await completeLogOut() }
      }
      Button("Stay", role: .cancel) {}
    }
  }

  // MARK: - Identity

  private var identityHeader: some View {
    VStack(spacing: 6) {
      avatar
        .padding(.bottom, 6)
      Text(displayName)
        .font(DeepType.displayTitle)
        .foregroundStyle(.deepPlum)
      if let email = account?.email {
        Text(email)
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
      } else if account?.method == .apple {
        Text("Signed in with Apple")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
      }
      planChip
    }
    .frame(maxWidth: .infinity)
    .padding(.top, .rhythm)
    .padding(.bottom, 8)
  }

  private var avatar: some View {
    Circle()
      .fill(
        LinearGradient(
          colors: ArtworkPalette.dusk.colors,
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      )
      .frame(width: 64, height: 64)
      .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
      .overlay(
        Text(initials)
          .font(.system(.title3, design: .serif, weight: .light))
          .foregroundStyle(.white)
      )
      .shadow(color: Color.lavenderMist.opacity(0.4), radius: 18, y: 8)
  }

  /// The non-actionable membership status, worn as part of the identity —
  /// the cards below stay purely actionable.
  private var planChip: some View {
    Label(planLabel, systemImage: "sparkles")
      .font(DeepType.micro)
      .foregroundStyle(.driftGrey)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
      .background(Capsule().fill(.white.opacity(0.5)))
      .padding(.top, 4)
  }

  /// Resolved here rather than in the view: `Label` renders a `String`
  /// verbatim, so the copy has to arrive already in the reading language.
  private var planLabel: String {
    switch subscriptionStore.status {
    case .subscribed(_, .supporter) where !premiumAccess.hasPremium:
      return String(localized: "DEEP Supporter", bundle: .app, locale: .app)
    case .subscribed(let productID, .premium):
      switch DeepProduct.baseID(productID) {
      case DeepProduct.yearly: return String(localized: "DEEP Premium, yearly", bundle: .app, locale: .app)
      case DeepProduct.monthly: return String(localized: "DEEP Premium, monthly", bundle: .app, locale: .app)
      default: return String(localized: "DEEP Premium", bundle: .app, locale: .app)
      }
    case .subscribed, .none, .unknown:
      // A membership the store can't see — granted by the server, or carried
      // by the server's last answer while RevenueCat checks — is still one.
      switch premiumAccess.tier {
      case .premium: return String(localized: "DEEP Premium", bundle: .app, locale: .app)
      case .supporter: return String(localized: "DEEP Supporter", bundle: .app, locale: .app)
      case .free: break
      }
      return subscriptionStore.status == .none
        ? String(localized: "Free plan", bundle: .app, locale: .app)
        : String(localized: "Checking…", bundle: .app, locale: .app)
    }
  }

  /// The member's own name, or a warm stand-in in the reading language.
  private var displayName: String {
    account?.displayName ?? String(localized: "Friend", bundle: .app, locale: .app)
  }

  private var initials: String {
    let letters = displayName.split(separator: " ").compactMap(\.first).prefix(2)
    return letters.isEmpty ? "·" : String(letters).uppercased()
  }

  // MARK: - Preferences

  /// How DEEP behaves for this member on this phone — as opposed to what their
  /// account is. Both rows push their own screen: a language list and a
  /// permission-bearing toggle are each too much to sit inline.
  private var preferencesSection: some View {
    SettingsSection(title: "Preferences") {
      SettingsRow(
        icon: "globe",
        title: "Language",
        accessory: .value(languageStore.selection.endonym),
        action: openLanguage
      )
      SettingsRow(
        icon: "bell",
        title: "Daily reminder",
        accessory: reminderStore.reminder.isEnabled ? .value(reminderTimeLabel) : .chevron,
        action: openDailyReminder
      )
    }
  }

  /// The reminder's time in the member's own clock convention — 24-hour in
  /// Thai, am/pm in US English — via the app locale rather than the device's.
  private var reminderTimeLabel: String {
    reminderStore.reminder
      .pickerDate()
      .formatted(.dateTime.hour().minute().locale(.app))
  }

  // MARK: - Experiments

  #if EXPERIMENTS
  /// Work in progress shown to Dev, Staging and the TestFlight lab build only;
  /// Prod and App Store builds compile it out. The EEG art, as live demos on a
  /// simulated headband and as real sits on a Muse 2. Its sky scenes are the only
  /// screens in DEEP that turn landscape.
  private var experimentsSection: some View {
    ExperimentsSettingsSection(launch: $experiment)
  }
  #endif

  // MARK: - Membership

  private var membershipSection: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingsSection(title: "Membership") {
        // The first door to the paywall. Shown only once we actually know
        // there is something to sell — `.unknown` would put "Upgrade" directly
        // above a chip still reading "Checking…", and offer a paying member
        // what they already have. A DEEP Supporter member keeps it: DEEP
        // Premium is still a step up, and the paywall offers only that —
        // unless another store bills their membership, where the upgrade has
        // to happen (Manage below takes them there).
        if subscriptionStore.status != .unknown, !premiumAccess.hasPremium, !upgradeIsElsewhere {
          SettingsRow(icon: "sparkles", title: "Upgrade to DEEP Premium", accessory: .chevron) {
            openPaywall(.settings)
          }
        }
        // Members only: there is nothing to manage on the free plan, and the
        // way in to buying is the row above.
        if premiumAccess.tier != .free {
          SettingsRow(icon: "creditcard", title: "Manage subscription", accessory: .chevron) {
            manageSubscription()
          }
        }
        SettingsRow(
          icon: "arrow.clockwise",
          title: "Restore purchases",
          accessory: restoreAccessory,
          action: restorePurchases
        )
      }
      if restorePhase == .failed {
        Text("Couldn't reach the App Store. Please try again in a moment.")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .padding(.horizontal, 8)
      }
    }
  }

  private var upgradeIsElsewhere: Bool {
    PaywallOffer.upgradeIsElsewhere(
      member: premiumAccess.tier,
      storeState: subscriptionStore.status,
      storeBilling: subscriptionStore.billing,
      server: premiumAccess.entitlement
    )
  }

  /// Apple's own sheet for an App Store purchase; the page the purchasing
  /// service names for anything bought elsewhere.
  private func manageSubscription() {
    switch subscriptionStore.management {
    case .appStore:
      showManageSubscriptions = true
    case .web(let url):
      openURL(url)
    }
  }

  private var restoreAccessory: SettingsRow.Accessory {
    switch restorePhase {
    case .idle, .failed: return .none
    case .working: return .progress
    case .restored: return .value(String(localized: "Restored", bundle: .app, locale: .app))
    }
  }

  private func restorePurchases() {
    guard restorePhase != .working else { return }
    restorePhase = .working
    Task {
      do {
        try await subscriptionStore.restore()
        restorePhase = .restored
        // Confirmed with the server the way a purchase is, so the audio it
        // withholds is released without waiting for the next foreground.
        if let tier = subscriptionStore.status.tier { premiumAccess.didPurchase(tier) }
      } catch is CancellationError {
        // Backing out of the App Store prompt — nothing happened, say nothing.
        restorePhase = .idle
        return
      } catch {
        restorePhase = .failed
      }
      try? await Task.sleep(for: .seconds(2.5))
      withAnimation(.settle) { restorePhase = .idle }
    }
  }

  // MARK: - Community

  /// Living alongside other members: who this member has blocked, how to reach
  /// a person at DEEP, and the two documents the community runs on.
  private var communitySection: some View {
    SettingsSection(title: "Community") {
      // Blocks belong to an account; signed out there are none to list.
      if accountStore.isSignedIn {
        SettingsRow(
          icon: "hand.raised",
          title: "Blocked members",
          accessory: .chevron,
          action: openBlockedMembers
        )
      }
      SettingsRow(icon: "envelope", title: "Contact us") {
        openURL(Self.supportMail)
      }
      SettingsRow(icon: "doc.text", title: "Terms of Service") {
        openURL(legalLinks.terms)
      }
      SettingsRow(icon: "lock.shield", title: "Privacy Policy") {
        openURL(legalLinks.privacy)
      }
    }
  }

  /// Where a member reaches a person at DEEP.
  private static let supportMail = URL(string: "mailto:support@deeppeace.space")!

  // MARK: - Account

  private var accountSection: some View {
    SettingsSection(title: "Account") {
      SettingsRow(
        icon: "rectangle.portrait.and.arrow.right",
        title: "Log out",
        accessory: isLoggingOut ? .progress : .none,
        role: .destructive
      ) {
        guard !isLoggingOut else { return }
        showLogoutConfirm = true
      }
      SettingsRow(
        icon: "trash",
        title: "Delete account",
        accessory: isDeletingAccount ? .progress : .none,
        role: .destructive,
        tint: .duskRose
      ) {
        guard !isDeletingAccount else { return }
        showDeleteConfirm = true
      }
    }
  }

  /// Gives unsynced practice one last chance to reach the server while the
  /// session's tokens still work — the journal leaves with the account. If
  /// it still can't land, the member is asked before anything is lost.
  private func logOut() {
    guard !isLoggingOut else { return }
    isLoggingOut = true
    Task {
      // Both queues get the same three seconds, side by side.
      async let practiceSynced = practiceStore.flushPending(timeout: .seconds(3))
      async let listensSynced = listenReporter.flush(timeout: .seconds(3))
      let (practiceDone, listensDone) = await (practiceSynced, listensSynced)
      guard practiceDone && listensDone else {
        isLoggingOut = false
        showUnsyncedConfirm = true
        return
      }
      await completeLogOut()
    }
  }

  private func completeLogOut() async {
    isLoggingOut = true
    defer { isLoggingOut = false }
    await accountStore.logOut()
    // Resetting onboarding flips `hasCompletedOnboarding`, which `AppRootView`
    // observes — together with the now-signed-out state it crossfades back to
    // the welcome flow. The practice journal, garden, and wallet belong to
    // the account, so they leave with it — a later sign-up must never open
    // on this user's plants, balance, or saved sounds.
    onboardingStore.reset()
    practiceStore.reset()
    listenReporter.reset()
    gardenStore.resetLocalState()
    heartLedger.resetLocalState()
    continuityWitness.resetLocalState()
    playlistStore.resetLocalState()
    moodStore.resetLocalState()
    moderationStore.resetLocalState()
    inviteStore.resetLocalState()
    // The nudge is about practice, and practice leaves with the account —
    // so the queue goes too. The *language* stays: what you read in
    // belongs to the phone, not to whoever is signed into it.
    await reminderStore.disable()
  }

  /// No flush first, unlike log out: the account and everything it practised
  /// is being erased, so there is nothing for unsynced practice to reach.
  private func deleteAccount() {
    isDeletingAccount = true
    Task {
      do {
        try await accountStore.deleteAccount()
        // Same exit as log out; the shell crossfades to the welcome flow, so
        // the in-flight state never needs resetting on success.
        onboardingStore.reset()
        practiceStore.reset()
        listenReporter.reset()
        gardenStore.resetLocalState()
        heartLedger.resetLocalState()
        continuityWitness.resetLocalState()
        playlistStore.resetLocalState()
        moodStore.resetLocalState()
        moderationStore.resetLocalState()
        inviteStore.resetLocalState()
        // The nudge is about practice, and practice leaves with the account —
        // so the queue goes too. The *language* stays: what you read in
        // belongs to the phone, not to whoever is signed into it.
        await reminderStore.disable()
      } catch {
        isDeletingAccount = false
        deleteFailed = true
      }
    }
  }

  // MARK: - Footer

  private var footer: some View {
    Text(versionLine)
      .font(DeepType.micro)
      .foregroundStyle(.driftGrey.opacity(0.8))
      .frame(maxWidth: .infinity)
      .padding(.top, 8)
  }

  private var versionLine: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "—"
    let build = info?["CFBundleVersion"] as? String ?? "—"
    // The TestFlight lab build says so, so nobody mistakes it for a store build.
    let lab = info?["DeepBuildFlavor"] as? String == "lab" ? " · Lab build" : ""
    return "DEEP v\(version) (\(build))\(lab)"
  }
}

#if DEBUG
#Preview("Settings — email user, subscribed") {
  NavigationStack {
    SettingsView()
      .environment(\.accountStore, MockAccountStore.emailUser)
      .environment(\.onboardingStore, MockOnboardingStore.fresh)
      .environment(\.subscriptionStore, MockSubscriptionStore.subscribed)
  }
}

#Preview("Settings — apple user, free") {
  NavigationStack {
    SettingsView()
      .environment(\.accountStore, MockAccountStore.appleUser)
      .environment(\.onboardingStore, MockOnboardingStore.fresh)
      .environment(\.subscriptionStore, MockSubscriptionStore.free)
  }
}
#endif
