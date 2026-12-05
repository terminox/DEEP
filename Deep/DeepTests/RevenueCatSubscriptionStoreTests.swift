import Testing
import Foundation
@testable import Deep

/// The rules the RevenueCat adapter applies to what the SDK hands it, tested
/// without the SDK: which plan leads, which package is which plan, and what
/// the two entitlements mean.
@MainActor
@Suite("RevenueCat adapter")
struct RevenueCatSubscriptionStoreTests {
  private static let usd = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))

  private static func plan(
    _ id: String,
    _ period: SubscriptionPlan.Period,
    tier: MembershipTier = .premium
  ) -> SubscriptionPlan {
    SubscriptionPlan(id: id, period: period, tier: tier, displayPrice: "$1.00", price: 1, currency: usd)
  }

  private typealias Reading = RevenueCatSubscriptionStore.EntitlementReading

  // MARK: - Order

  @Test("Yearly leads whatever order the offering lists its packages in")
  func yearlyFirst() {
    let monthly = Self.plan(DeepProduct.monthly, .monthly)
    let yearly = Self.plan(DeepProduct.yearly, .yearly)
    // The DEEP Premium offering lists monthly first.
    #expect(RevenueCatSubscriptionStore.canonicalOrder([monthly, yearly]) == [yearly, monthly])
    #expect(RevenueCatSubscriptionStore.canonicalOrder([yearly, monthly]) == [yearly, monthly])
  }

  @Test("DEEP Premium yearly, DEEP Premium monthly, then DEEP Supporter — from any order")
  func supporterLast() {
    let monthly = Self.plan(DeepProduct.monthly, .monthly)
    let yearly = Self.plan(DeepProduct.yearly, .yearly)
    let supporter = Self.plan(DeepProduct.supporterMonthly, .monthly, tier: .supporter)
    let expected = [yearly, monthly, supporter]
    #expect(RevenueCatSubscriptionStore.canonicalOrder([supporter, monthly, yearly]) == expected)
    #expect(RevenueCatSubscriptionStore.canonicalOrder([monthly, supporter, yearly]) == expected)
    #expect(RevenueCatSubscriptionStore.canonicalOrder([supporter]) == [supporter])
  }

  @Test("A missing plan leaves the other standing alone")
  func onePlanOnly() {
    let monthly = Self.plan(DeepProduct.monthly, .monthly)
    #expect(RevenueCatSubscriptionStore.canonicalOrder([monthly]) == [monthly])
    #expect(RevenueCatSubscriptionStore.canonicalOrder([]).isEmpty)
  }

  // MARK: - Which package is which plan

  @Test("Plans are known by product id, including Play's base-plan spelling")
  func planKindByProductID() {
    let supporter = RevenueCatSubscriptionStore.planKind(productID: DeepProduct.supporterMonthly)
    #expect(supporter?.period == .monthly)
    #expect(supporter?.tier == .supporter)
    let play = RevenueCatSubscriptionStore.planKind(productID: "deep.supporter.monthly:monthly")
    #expect(play?.tier == .supporter)
    let yearly = RevenueCatSubscriptionStore.planKind(productID: DeepProduct.yearly)
    #expect(yearly?.period == .yearly)
    #expect(yearly?.tier == .premium)
    let monthly = RevenueCatSubscriptionStore.planKind(productID: DeepProduct.monthly)
    #expect(monthly?.period == .monthly)
    #expect(monthly?.tier == .premium)
  }

  @Test("An unrecognised product is dropped, whatever package it sits in")
  func unrecognisedProductDropped() {
    #expect(RevenueCatSubscriptionStore.planKind(productID: "deep.pro.yearly.v2") == nil)
    #expect(RevenueCatSubscriptionStore.planKind(productID: "deep.lifetime") == nil)
  }

  // MARK: - Entitlements

  @Test("An active entitlement subscribes to the product that granted it")
  func activeEntitlement() {
    #expect(
      RevenueCatSubscriptionStore.state(premium: Reading(isActive: true, productID: DeepProduct.yearly), supporter: nil)
        == .subscribed(productID: DeepProduct.yearly, tier: .premium)
    )
  }

  @Test("DEEP Supporter alone reads as a DEEP Supporter membership")
  func supporterEntitlement() {
    #expect(
      RevenueCatSubscriptionStore.state(
        premium: Reading(isActive: false, productID: DeepProduct.yearly),
        supporter: Reading(isActive: true, productID: DeepProduct.supporterMonthly)
      ) == .subscribed(productID: DeepProduct.supporterMonthly, tier: .supporter)
    )
  }

  @Test("DEEP Premium beats DEEP Supporter — every Premium product carries both")
  func premiumBeatsSupporter() {
    #expect(
      RevenueCatSubscriptionStore.state(
        premium: Reading(isActive: true, productID: DeepProduct.monthly),
        supporter: Reading(isActive: true, productID: DeepProduct.monthly)
      ) == .subscribed(productID: DeepProduct.monthly, tier: .premium)
    )
  }

  @Test("An inactive or missing entitlement is not subscribed — never unknown")
  func inactiveEntitlement() {
    #expect(RevenueCatSubscriptionStore.state(premium: Reading(isActive: false, productID: DeepProduct.yearly), supporter: nil) == SubscriptionState.none)
    #expect(RevenueCatSubscriptionStore.state(premium: nil, supporter: nil) == SubscriptionState.none)
    #expect(RevenueCatSubscriptionStore.state(premium: nil, supporter: Reading(isActive: false, productID: DeepProduct.supporterMonthly)) == SubscriptionState.none)
    // Active with no product to name can't drive the plan chip; treat as none
    // rather than invent one.
    #expect(RevenueCatSubscriptionStore.state(premium: Reading(isActive: true, productID: nil), supporter: nil) == SubscriptionState.none)
  }

  @Test("With no API key the store reads as not subscribed and offers nothing")
  func noKeyDegrades() async throws {
    let defaults = try #require(UserDefaults(suiteName: "RevenueCatSubscriptionStoreTests.noKey"))
    defaults.removePersistentDomain(forName: "RevenueCatSubscriptionStoreTests.noKey")
    // Even a cached entitlement can't stand without a store to confirm it.
    let cache = SubscriptionStatusCache(defaults: defaults)
    cache.save(.subscribed(productID: DeepProduct.yearly, tier: .premium))

    let store = RevenueCatSubscriptionStore(apiKey: nil, cache: cache)
    #expect(store.status == SubscriptionState.none)
    await store.loadPlans()
    #expect(store.plans.isEmpty)
    let outcome = try await store.purchase(Self.plan(DeepProduct.yearly, .yearly))
    #expect(outcome == .cancelled)
  }
}

@Suite("Account identity")
struct AccountIdentityTests {
  @Test("An identity cached before the user id existed still decodes")
  func legacyCacheDecodes() throws {
    let legacy = Data(#"{"displayName":"Mali","email":"mali@deep.test","method":"email"}"#.utf8)
    let account = try JSONDecoder().decode(Account.self, from: legacy)
    #expect(account.displayName == "Mali")
    #expect(account.userID == nil)
  }

  @Test("The user id survives the cache round trip")
  func userIDRoundTrips() throws {
    let account = Account(displayName: "Mali", email: nil, method: .email, appleUserID: nil, userID: "6f1c0e1a-0000-4000-8000-000000000001")
    let decoded = try JSONDecoder().decode(Account.self, from: JSONEncoder().encode(account))
    #expect(decoded == account)
  }
}
