import Foundation
import Observation
import RevenueCat

/// `SubscriptionStore` backed by RevenueCat — the app's one live purchase path.
///
/// RevenueCat owns purchase truth (it is StoreKit underneath, plus receipt
/// validation and the webhook that tells deep-api). This adapter only projects
/// it into the SDK-free types the paywall speaks: offerings become
/// `SubscriptionPlan`s, the `deep_premium` and `deep_supporter` entitlements
/// become `SubscriptionState`.
///
/// **Identity is the DEEP user id, never the email.** The account store hands
/// it over through `identify(userID:)` on sign-up, login and launch, and clears
/// it on logout. A purchase is refused rather than attached to an anonymous
/// RevenueCat id — re-homing anonymous purchases later is manual surgery.
///
/// With no API key (a build configured without one) the store never configures
/// the SDK and simply reads as "not subscribed".
///
/// Where a member manages their subscription is projected too, as a plain
/// `SubscriptionManagement`, so Settings never imports the SDK.
@MainActor
@Observable
final class RevenueCatSubscriptionStore: SubscriptionStore {
  /// The member tried to buy before the account's id reached RevenueCat — a
  /// purchase now would land on an anonymous customer.
  struct IdentityUnavailable: Error {}

  @ObservationIgnored private let cache: SubscriptionStatusCache

  private(set) var status: SubscriptionState {
    didSet { cache.save(status) }
  }
  private(set) var plans: [SubscriptionPlan] = []
  /// Where the active entitlement is managed, from the latest customer info.
  private(set) var management: SubscriptionManagement = .appStore
  /// Who bills the active entitlement, from the latest customer info.
  private(set) var billing: MembershipBilling = .appStore

  /// The SDK's packages, keyed by `SubscriptionPlan.id`, so a plan can be
  /// mapped back to the thing we actually purchase.
  @ObservationIgnored private var packages: [String: Package] = [:]
  /// The DEEP user id RevenueCat should be speaking for, as last reported by
  /// the account store. `nil` means signed out.
  @ObservationIgnored private var expectedUserID: String?
  @ObservationIgnored private let isConfigured: Bool
  @ObservationIgnored private var updatesTask: Task<Void, Never>?

  /// - Parameters:
  ///   - apiKey: RevenueCat's public SDK key; `nil` leaves the SDK unconfigured.
  ///   - appUserID: the last signed-in DEEP user id, if any, so a returning
  ///     member's launch never creates an anonymous customer first.
  init(apiKey: String?, appUserID: String? = nil, cache: SubscriptionStatusCache? = nil) {
    let cache = cache ?? SubscriptionStatusCache()
    self.cache = cache
    self.expectedUserID = appUserID
    // The local binding, not `self.cache`: nothing may touch `self` until every
    // stored property is initialised.
    let cached = cache.load()

    guard let apiKey else {
      isConfigured = false
      // No store at all can never resolve `.unknown`, so a status chip would
      // read "Checking…" forever. No key = not subscribed.
      status = .none
      return
    }
    isConfigured = true
    status = cached ?? .unknown

    var configuration = Configuration.Builder(withAPIKey: apiKey).with(appUserID: appUserID)
    #if DEBUG
    Purchases.logLevel = .info
    // RevenueCat crashes a "release" build carrying a Test Store key — and it
    // judges that by *its own* `DEBUG` flag. Xcode compiles Swift packages
    // under a custom configuration like `Dev` as release, so without this the
    // Dev build trips the guard. Our own `DEBUG` is the truthful signal, and no
    // shipping environment both compiles it in and carries a test key.
    configuration = configuration.with(
      dangerousSettings: DangerousSettings(autoSyncPurchases: true, forceAllowTestStoreInReleaseBuilds: true)
    )
    #endif
    Purchases.configure(with: configuration.build())

    // Renewals, refunds, expiries and purchases made on another device all
    // arrive here — the role StoreKit's `Transaction.updates` listener played.
    // The stream also yields the current info straight away.
    updatesTask = Task { [weak self] in
      for await info in Purchases.shared.customerInfoStream {
        guard let self else { return }
        self.apply(info)
      }
    }
  }

  // No `deinit` cancellation: this store is built once in `AppDependencies` and
  // lives for the app's lifetime. The `[weak self]` listener ends on its own if
  // the store is ever released.

  // MARK: - SubscriptionStore

  func loadPlans() async {
    guard isConfigured else { return }
    do {
      let offerings = try await Purchases.shared.offerings()
      let available = offerings.current?.availablePackages ?? []
      var loaded: [SubscriptionPlan] = []
      var byID: [String: Package] = [:]
      for package in available {
        guard let kind = Self.planKind(productID: package.storeProduct.productIdentifier) else { continue }
        let plan = await Self.plan(from: package.storeProduct, period: kind.period, tier: kind.tier)
        loaded.append(plan)
        byID[plan.id] = package
      }
      packages = byID
      plans = Self.canonicalOrder(loaded)
      apply(try await Purchases.shared.customerInfo())
    } catch {
      // Walking away is not the store being unreachable. `loadPlans()` is
      // driven from `.task`, so popping Settings or swiping the paywall away
      // mid-query cancels it — and clearing below would then cache `.none` for
      // a real subscriber.
      if Task.isCancelled || error is CancellationError { return }
      // Offline or misconfigured — leave plans empty; the paywall shows its
      // gentle fallback and "Not right now" still works.
      plans = []
      // With the store unreachable `.unknown` would never resolve. No cached
      // entitlement + no store = not subscribed; a real entitlement corrects it
      // on the next successful load or customer-info update.
      if status == .unknown { status = .none }
    }
  }

  func purchase(_ plan: SubscriptionPlan) async throws -> PurchaseOutcome {
    // Nothing loaded to buy. Nothing happened, so say nothing — the same
    // standing-down the member's own "cancel" produces.
    guard isConfigured, let package = packages[plan.id] else { return .cancelled }
    try await ensureIdentified()
    do {
      let result = try await Purchases.shared.purchase(package: package)
      if result.userCancelled { return .cancelled }
      apply(result.customerInfo)
      return .purchased
    } catch let error as RevenueCat.ErrorCode {
      switch error {
      case .purchaseCancelledError: return .cancelled
      case .paymentPendingError: return .pending
      default: throw error
      }
    }
  }

  func restore() async throws {
    guard isConfigured else { return }
    try await ensureIdentified()
    do {
      apply(try await Purchases.shared.restorePurchases())
    } catch RevenueCat.ErrorCode.purchaseCancelledError {
      // Dismissing the App Store sign-in prompt is neither success nor
      // failure — surface it as the SDK-agnostic cancellation so callers can
      // stand down quietly without importing RevenueCat.
      throw CancellationError()
    }
  }

  // MARK: - Identity

  /// Point RevenueCat at this DEEP user, or back to anonymous on sign-out.
  ///
  /// Failures are quiet: the id is remembered, and `purchase` / `restore`
  /// retry the login before they act, so a flaky network at sign-up can delay
  /// identification but never let a purchase land anonymously.
  func identify(userID: String?) async {
    expectedUserID = userID
    guard isConfigured else { return }
    if let userID {
      guard Purchases.shared.appUserID != userID else { return }
      if let (info, _) = try? await Purchases.shared.logIn(userID) {
        apply(info)
      }
    } else {
      // Already anonymous is the one expected "failure" here; either way the
      // previous member's entitlement must not linger on this device.
      if !Purchases.shared.isAnonymous, let info = try? await Purchases.shared.logOut() {
        apply(info)
      } else {
        status = .none
      }
    }
  }

  /// Make sure RevenueCat speaks for the signed-in member before money moves.
  private func ensureIdentified() async throws {
    guard let expectedUserID else { throw IdentityUnavailable() }
    guard Purchases.shared.appUserID != expectedUserID else { return }
    apply(try await Purchases.shared.logIn(expectedUserID).customerInfo)
  }

  // MARK: - Mapping

  private func apply(_ info: CustomerInfo) {
    let premium = info.entitlements[DeepEntitlement.premium]
    let supporter = info.entitlements[DeepEntitlement.supporter]
    status = Self.state(
      premium: premium.map { EntitlementReading(isActive: $0.isActive, productID: $0.productIdentifier) },
      supporter: supporter.map { EntitlementReading(isActive: $0.isActive, productID: $0.productIdentifier) }
    )
    // Managed wherever the membership in force was bought.
    let inForce = premium?.isActive == true ? premium : supporter?.isActive == true ? supporter : premium
    management = Self.management(
      isAppStore: inForce.map { $0.store == .appStore || $0.store == .macAppStore } ?? true,
      managementURL: info.managementURL
    )
    billing = inForce.map { Self.billing(of: $0.store) } ?? .appStore
  }

  /// RevenueCat's store, narrowed to who bills it.
  private static func billing(of store: Store) -> MembershipBilling {
    switch store {
    case .appStore, .macAppStore, .testStore: return .appStore
    case .promotional: return .granted
    default: return .elsewhere
    }
  }

  /// One entitlement as the customer info reports it, narrowed to plain values.
  struct EntitlementReading: Equatable {
    var isActive: Bool
    var productID: String?
  }

  /// An App Store purchase is managed in Apple's sheet; anything else at the
  /// URL RevenueCat names for it, when it names one. Internal so the rule is
  /// reachable from the tests without the SDK.
  nonisolated static func management(isAppStore: Bool, managementURL: URL?) -> SubscriptionManagement {
    if !isAppStore, let managementURL { return .web(managementURL) }
    return .appStore
  }

  /// The two entitlements, narrowed to our state: DEEP Premium whenever
  /// `deep_premium` is active, else DEEP Supporter when `deep_supporter` is
  /// (every product carries it). Internal so the rule is reachable from the
  /// tests without the SDK.
  nonisolated static func state(premium: EntitlementReading?, supporter: EntitlementReading?) -> SubscriptionState {
    if let premium, premium.isActive, let productID = premium.productID {
      return .subscribed(productID: productID, tier: .premium)
    }
    if let supporter, supporter.isActive, let productID = supporter.productID {
      return .subscribed(productID: productID, tier: .supporter)
    }
    return .none
  }

  /// Which plan a package is, known by its product id — a custom package
  /// like `supporter` has no package type to go on, and a package type alone
  /// can't say which membership an unfamiliar product grants. Anything else
  /// is not ours to sell. Internal so the rule is reachable from the tests
  /// without the SDK.
  nonisolated static func planKind(productID: String) -> (period: SubscriptionPlan.Period, tier: MembershipTier)? {
    switch DeepProduct.baseID(productID) {
    case DeepProduct.yearly: return (.yearly, .premium)
    case DeepProduct.monthly: return (.monthly, .premium)
    case DeepProduct.supporterMonthly: return (.monthly, .supporter)
    default: return nil
    }
  }

  /// DEEP Premium yearly, DEEP Premium monthly, then DEEP Supporter, whatever
  /// order the offering lists its packages in — the paywall preselects the
  /// yearly plan and reads top to bottom from the fullest membership.
  static func canonicalOrder(_ plans: [SubscriptionPlan]) -> [SubscriptionPlan] {
    let premium = plans.filter { $0.tier == .premium }
    return premium.filter { $0.period == .yearly }
      + premium.filter { $0.period == .monthly }
      + plans.filter { $0.tier == .supporter }
  }

  private static func plan(
    from product: StoreProduct,
    period: SubscriptionPlan.Period,
    tier: MembershipTier
  ) async -> SubscriptionPlan {
    let currency = Self.currency(of: product)
    let trial = await trial(for: product)
    return SubscriptionPlan(
      id: product.productIdentifier,
      period: period,
      tier: tier,
      displayPrice: product.localizedPriceString,
      price: product.price,
      currency: currency,
      perMonthLabel: SubscriptionPlanFormatting.perMonthLabel(
        period: period,
        displayPrice: product.localizedPriceString,
        price: product.price,
        currency: currency
      ),
      trial: trial.map { SubscriptionPlanFormatting.Trial(count: $0.count, unit: $0.unit) },
      freeTrialDays: trial.flatMap {
        SubscriptionPlanFormatting.trialDays(count: $0.count, unit: $0.unit)
      }
    )
  }

  /// The storefront's currency and locale as a Foundation format style — the
  /// same type StoreKit's `priceFormatStyle` is, so every derived figure is
  /// spelled exactly like the price beside it.
  private static func currency(of product: StoreProduct) -> Decimal.FormatStyle.Currency {
    let locale = product.priceFormatter?.locale ?? .current
    let code = product.currencyCode
      ?? product.priceFormatter?.currencyCode
      ?? locale.currency?.identifier
      ?? "USD"
    return Decimal.FormatStyle.Currency(code: code, locale: locale)
  }

  /// The free trial this member can still take, narrowed to plain values.
  ///
  /// The intro offer exists whether or not this member has already used it, so
  /// eligibility is asked for explicitly: promising free days to someone who
  /// cannot have them is both a lie and an App Review rejection.
  private static func trial(for product: StoreProduct) async -> (count: Int, unit: SubscriptionPlanFormatting.PeriodUnit)? {
    guard let offer = product.introductoryDiscount, offer.paymentMode == .freeTrial else { return nil }
    let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(product: product)
    guard eligibility == .eligible else { return nil }
    return (offer.subscriptionPeriod.value, unit(offer.subscriptionPeriod.unit))
  }

  private static func unit(_ unit: SubscriptionPeriod.Unit) -> SubscriptionPlanFormatting.PeriodUnit {
    switch unit {
    case .day: return .day
    case .week: return .week
    case .month: return .month
    case .year: return .year
    @unknown default: return .day
    }
  }
}
