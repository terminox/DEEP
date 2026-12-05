package io.appbeyond.freelance.deep.feature.premium.model

import io.appbeyond.freelance.deep.feature.premium.store.SubscriptionStatusCache
import io.appbeyond.freelance.deep.shared.persistence.InMemoryBlobStore
import kotlinx.coroutines.test.runTest
import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The plan chip's words, where Settings sends a member to manage DEEP
 * Premium (SubscriptionManagementTests.swift, with Google Play in the App
 * Store's place), and the store cache's iOS spelling.
 */
class MembershipTest {

  // MARK: - Plan chip

  @Test
  @DisplayName("The store's product names the plan, in either id shape")
  fun planFromProduct() {
    assertEquals(PlanLabel.PremiumYearly, PlanLabel.of(SubscriptionState.Subscribed("deep.pro.yearly", AccessTier.Premium), member = AccessTier.Premium))
    assertEquals(PlanLabel.PremiumMonthly, PlanLabel.of(SubscriptionState.Subscribed("deep.pro.monthly:monthly", AccessTier.Premium), member = AccessTier.Premium))
    assertEquals(PlanLabel.Premium, PlanLabel.of(SubscriptionState.Subscribed("deep.lifetime", AccessTier.Premium), member = AccessTier.Premium))
  }

  @Test
  @DisplayName("A membership the store can't see still reads as DEEP Premium")
  fun serverOnlyMembership() {
    assertEquals(PlanLabel.Premium, PlanLabel.of(SubscriptionState.None, member = AccessTier.Premium))
    assertEquals(PlanLabel.Premium, PlanLabel.of(SubscriptionState.Unknown, member = AccessTier.Premium))
  }

  @Test
  @DisplayName("No membership reads Free once the store has answered, Checking until then")
  fun freeOrChecking() {
    assertEquals(PlanLabel.Free, PlanLabel.of(SubscriptionState.None, member = AccessTier.Free))
    assertEquals(PlanLabel.Checking, PlanLabel.of(SubscriptionState.Unknown, member = AccessTier.Free))
  }

  // MARK: - Manage subscription

  @Test
  @DisplayName("A Play purchase is managed on Play's page for that subscription")
  fun playStore() {
    val management = SubscriptionManagement.of(
      store = "PLAY_STORE",
      productId = "deep.pro.yearly:yearly",
      managementUrl = "https://billing.example.test/manage",
    )
    assertEquals(SubscriptionManagement.GooglePlay("deep.pro.yearly"), management)
    assertEquals(
      "https://play.google.com/store/account/subscriptions?sku=deep.pro.yearly&package=io.appbeyond.freelance.deep",
      management?.url("io.appbeyond.freelance.deep"),
    )
  }

  @Test
  @DisplayName("An App Store purchase is managed on Apple's page, whatever RevenueCat names")
  fun appStore() {
    val management = SubscriptionManagement.of(
      store = "APP_STORE",
      productId = "deep.pro.yearly",
      managementUrl = "https://billing.example.test/manage",
    )
    assertEquals(SubscriptionManagement.APP_STORE_SUBSCRIPTIONS, management?.url("io.appbeyond.freelance.deep"))
  }

  @Test
  @DisplayName("A granted membership has nothing to manage")
  fun promotional() {
    assertNull(SubscriptionManagement.of(store = "PROMOTIONAL", productId = "deep.pro.yearly", managementUrl = null))
  }

  @Test
  @DisplayName("Any other store goes to the page RevenueCat names, else Play's subscriptions")
  fun elsewhere() {
    val named = SubscriptionManagement.of(store = "STRIPE", productId = "x", managementUrl = "https://billing.example.test/manage")
    assertEquals("https://billing.example.test/manage", named?.url("io.appbeyond.freelance.deep"))
    val unnamed = SubscriptionManagement.of(store = "STRIPE", productId = "x", managementUrl = null)
    assertEquals(SubscriptionManagement.PLAY_SUBSCRIPTIONS, unnamed?.url("io.appbeyond.freelance.deep"))
  }

  @Test
  @DisplayName("A membership the store can't see is managed where the server says it was bought")
  fun serverOnlyMembershipManagement() {
    val play = SubscriptionManagement.forMember(
      store = SubscriptionState.None,
      storeManagement = SubscriptionManagement.GooglePlay(null),
      server = ServerEntitlement(tier = AccessTier.Premium, productId = "deep.pro.monthly", store = "PLAY_STORE"),
    )
    assertEquals(SubscriptionManagement.GooglePlay("deep.pro.monthly"), play)

    val storeSees = SubscriptionManagement.forMember(
      store = SubscriptionState.Subscribed("deep.pro.yearly", AccessTier.Premium),
      storeManagement = SubscriptionManagement.GooglePlay("deep.pro.yearly"),
      server = ServerEntitlement(tier = AccessTier.Premium, store = "PROMOTIONAL"),
    )
    assertEquals(SubscriptionManagement.GooglePlay("deep.pro.yearly"), storeSees)

    val granted = SubscriptionManagement.forMember(
      store = SubscriptionState.None,
      storeManagement = SubscriptionManagement.GooglePlay(null),
      server = ServerEntitlement(tier = AccessTier.Premium, store = "PROMOTIONAL"),
    )
    assertNull(granted)

    // A build with no store: the server's word is all there is.
    val iPhone = SubscriptionManagement.forMember(
      store = SubscriptionState.None,
      storeManagement = null,
      server = ServerEntitlement(tier = AccessTier.Premium, store = "APP_STORE"),
    )
    assertEquals(SubscriptionManagement.Web(SubscriptionManagement.APP_STORE_SUBSCRIPTIONS), iPhone)
  }

  // MARK: - Store cache

  @Test
  @DisplayName("The store cache speaks iOS's spelling")
  fun cacheSpelling() = runTest {
    val blob = InMemoryBlobStore()
    val cache = SubscriptionStatusCache(blob)
    assertNull(cache.load())

    cache.save(SubscriptionState.Subscribed(DeepProduct.YEARLY, AccessTier.Premium))
    assertEquals("subscribed:deep.pro.yearly", blob.value)
    assertEquals(SubscriptionState.Subscribed(DeepProduct.YEARLY, AccessTier.Premium), cache.load())

    cache.save(SubscriptionState.None)
    assertEquals("none", blob.value)
    assertEquals(SubscriptionState.None, cache.load())

    // The transient state is never remembered.
    cache.save(SubscriptionState.Unknown)
    assertEquals("none", blob.value)
  }

  @Test
  @DisplayName("A value the cache never wrote reads as nothing remembered")
  fun cacheIgnoresStrangers() = runTest {
    assertNull(SubscriptionStatusCache(InMemoryBlobStore("pro")).load())
  }

  // MARK: - DEEP Supporter

  @Test
  @DisplayName("A Supporter membership reads DEEP Supporter, from the store or the server alone")
  fun supporterChip() {
    val store = SubscriptionState.Subscribed("deep.supporter.monthly:monthly", AccessTier.Supporter)
    assertEquals(PlanLabel.Supporter, PlanLabel.of(store, member = AccessTier.Supporter))
    assertEquals(PlanLabel.Supporter, PlanLabel.of(SubscriptionState.None, member = AccessTier.Supporter))
    assertEquals(PlanLabel.Supporter, PlanLabel.of(SubscriptionState.Unknown, member = AccessTier.Supporter))
  }

  @Test
  @DisplayName("A Premium grant over a store-seen Supporter purchase reads DEEP Premium")
  fun premiumOverSupporterStore() {
    val store = SubscriptionState.Subscribed(DeepProduct.SUPPORTER_MONTHLY, AccessTier.Supporter)
    assertEquals(PlanLabel.Premium, PlanLabel.of(store, member = AccessTier.Premium))
  }

  @Test
  @DisplayName("The store cache keeps a Supporter membership apart, and old Premium entries still read")
  fun cacheSupporterSpelling() = runTest {
    val blob = InMemoryBlobStore()
    val cache = SubscriptionStatusCache(blob)
    val supporter = SubscriptionState.Subscribed("deep.supporter.monthly:monthly", AccessTier.Supporter)
    cache.save(supporter)
    assertEquals("supporter:deep.supporter.monthly:monthly", blob.value)
    assertEquals(supporter, cache.load())
    assertEquals(
      SubscriptionState.Subscribed("deep.pro.monthly:monthly", AccessTier.Premium),
      SubscriptionStatusCache(InMemoryBlobStore("subscribed:deep.pro.monthly:monthly")).load(),
    )
  }

  @Test
  @DisplayName("Product ids name their tier and period, in either shape")
  fun productTiers() {
    assertEquals(AccessTier.Supporter, DeepProduct.tierOf("deep.supporter.monthly:monthly"))
    assertEquals(AccessTier.Premium, DeepProduct.tierOf("deep.pro.yearly"))
    assertEquals(AccessTier.Premium, DeepProduct.tierOf("deep.pro.monthly:monthly"))
    assertNull(DeepProduct.tierOf("deep.lifetime"))
    assertEquals(SubscriptionPlan.Period.Monthly, DeepProduct.planOf("deep.supporter.monthly:monthly"))
  }

  @Test
  @DisplayName("A Supporter member manages their membership like any other")
  fun supporterManagement() {
    val management = SubscriptionManagement.forMember(
      store = SubscriptionState.None,
      storeManagement = null,
      server = ServerEntitlement(tier = AccessTier.Supporter, productId = "deep.supporter.monthly:monthly", store = "PLAY_STORE"),
    )
    assertEquals(SubscriptionManagement.GooglePlay("deep.supporter.monthly"), management)
  }

  // MARK: - Wire fallbacks

  @Test
  @DisplayName("Content tier: accessTier when sent, else isPremium as DEEP Premium")
  fun contentTierFallback() {
    assertEquals(AccessTier.Supporter, AccessTier.ofContent("SUPPORTER", isPremium = true))
    assertEquals(AccessTier.Free, AccessTier.ofContent("FREE", isPremium = false))
    assertEquals(AccessTier.Premium, AccessTier.ofContent(null, isPremium = true))
    assertEquals(AccessTier.Free, AccessTier.ofContent(null, isPremium = false))
    // A tier this build doesn't know falls back like an absent one.
    assertEquals(AccessTier.Premium, AccessTier.ofContent("PLATINUM", isPremium = true))
  }

  @Test
  @DisplayName("Entitlement tier: tier when sent, else active as DEEP Premium")
  fun entitlementTierFallback() {
    assertEquals(AccessTier.Supporter, AccessTier.ofEntitlement("SUPPORTER", active = false))
    assertEquals(AccessTier.Premium, AccessTier.ofEntitlement("PREMIUM", active = true))
    assertEquals(AccessTier.Free, AccessTier.ofEntitlement(null, active = false))
    assertEquals(AccessTier.Premium, AccessTier.ofEntitlement(null, active = true))
  }

  @Test
  @DisplayName("The tiers climb Free, Supporter, Premium, each opening everything below it")
  fun tierLadder() {
    assertEquals(AccessTier.Supporter, AccessTier.Free.next)
    assertEquals(AccessTier.Premium, AccessTier.Supporter.next)
    assertNull(AccessTier.Premium.next)
    assertTrue(AccessTier.Premium.unlocks(AccessTier.Supporter))
    assertTrue(AccessTier.Supporter.unlocks(AccessTier.Free))
    assertFalse(AccessTier.Supporter.unlocks(AccessTier.Premium))
    assertFalse(AccessTier.Free.unlocks(AccessTier.Supporter))
  }
}
