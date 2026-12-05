package io.appbeyond.freelance.deep.feature.premium.model

import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * What the paywall is, and which plan it offers — `PaywallView`'s `stage`,
 * `selectedPlan` and `sharedTrialDays`, which iOS keeps inside the view.
 */
class PaywallStageTest {

  private fun plan(period: SubscriptionPlan.Period, trialDays: Int?) = SubscriptionPlan(
    id = if (period == SubscriptionPlan.Period.Yearly) DeepProduct.YEARLY else DeepProduct.MONTHLY,
    period = period,
    tier = AccessTier.Premium,
    displayPrice = "",
    priceMicros = 1_000_000L,
    currencyCode = "USD",
    freeTrialDays = trialDays,
  )

  private val yearly = plan(SubscriptionPlan.Period.Yearly, trialDays = 7)
  private val monthly = plan(SubscriptionPlan.Period.Monthly, trialDays = 7)

  // MARK: - Stage

  @Test
  @DisplayName("The welcome beat outranks the membership the purchase just made")
  fun welcomingBeatsMember() {
    assertEquals(
      PaywallStage.Welcoming,
      PaywallStage.of(isWelcoming = true, isMember = true, hasPlans = true, hasAttemptedLoad = true),
    )
  }

  @Test
  @DisplayName("A member is acknowledged, plans or not")
  fun memberBeatsPlans() {
    assertEquals(PaywallStage.Member, PaywallStage.of(false, isMember = true, hasPlans = true, hasAttemptedLoad = true))
    assertEquals(PaywallStage.Member, PaywallStage.of(false, isMember = true, hasPlans = false, hasAttemptedLoad = false))
  }

  @Test
  @DisplayName("Plans make it ready; none after a load is unreachable; none before one is loading")
  fun plansThenLoad() {
    assertEquals(PaywallStage.Ready, PaywallStage.of(false, false, hasPlans = true, hasAttemptedLoad = false))
    assertEquals(PaywallStage.Unreachable, PaywallStage.of(false, false, hasPlans = false, hasAttemptedLoad = true))
    assertEquals(PaywallStage.Loading, PaywallStage.of(false, false, hasPlans = false, hasAttemptedLoad = false))
  }

  // MARK: - Selection

  @Test
  @DisplayName("Untouched, the selection resolves to the yearly plan wherever it is listed")
  fun yearlyIsPreselected() {
    assertEquals(yearly, PaywallPlans.selected(listOf(monthly, yearly), selectedId = null))
  }

  @Test
  @DisplayName("A chosen plan wins; a stale choice falls back to yearly")
  fun choiceWins() {
    assertEquals(monthly, PaywallPlans.selected(listOf(yearly, monthly), selectedId = DeepProduct.MONTHLY))
    assertEquals(yearly, PaywallPlans.selected(listOf(yearly, monthly), selectedId = "deep.gone"))
  }

  @Test
  @DisplayName("Without a yearly plan the first one stands; without plans, nothing")
  fun fallbacks() {
    assertEquals(monthly, PaywallPlans.selected(listOf(monthly), selectedId = null))
    assertNull(PaywallPlans.selected(emptyList(), selectedId = null))
  }

  // MARK: - Shared trial

  @Test
  @DisplayName("A trial every plan offers is said once over the group")
  fun sharedTrial() {
    assertEquals(7, PaywallPlans.sharedTrialDays(listOf(yearly, monthly)))
  }

  @Test
  @DisplayName("Trials that differ — or only one plan's — belong to their rows")
  fun mixedTrials() {
    assertNull(PaywallPlans.sharedTrialDays(listOf(yearly, plan(SubscriptionPlan.Period.Monthly, trialDays = null))))
    assertNull(PaywallPlans.sharedTrialDays(listOf(yearly, plan(SubscriptionPlan.Period.Monthly, trialDays = 3))))
    assertNull(PaywallPlans.sharedTrialDays(emptyList()))
  }

  // MARK: - Tiers

  private val supporter = SubscriptionPlan(
    id = DeepProduct.SUPPORTER_MONTHLY,
    period = SubscriptionPlan.Period.Monthly,
    tier = AccessTier.Supporter,
    displayPrice = "",
    priceMicros = 1_000_000L,
    currencyCode = "USD",
  )
  private val all = listOf(yearly, monthly, supporter)

  @Test
  @DisplayName("A free member at a Supporter item sees all three plans; at a Premium item, Premium only")
  fun freeMemberPlans() {
    assertEquals(all, PaywallPlans.offered(all, PaywallSource.LockedSound(AccessTier.Supporter), AccessTier.Free))
    assertEquals(all, PaywallPlans.offered(all, PaywallSource.LockedPlant(AccessTier.Supporter), AccessTier.Free))
    assertEquals(listOf(yearly, monthly), PaywallPlans.offered(all, PaywallSource.LockedSound(AccessTier.Premium), AccessTier.Free))
    assertEquals(listOf(yearly, monthly), PaywallPlans.offered(all, PaywallSource.LockedPlant(AccessTier.Premium), AccessTier.Free))
  }

  @Test
  @DisplayName("Settings and onboarding show all three plans to a free member")
  fun genericDoorsShowAll() {
    assertEquals(all, PaywallPlans.offered(all, PaywallSource.Settings, AccessTier.Free))
    assertEquals(all, PaywallPlans.offered(all, PaywallSource.Onboarding, AccessTier.Free))
  }

  @Test
  @DisplayName("A Supporter member is offered the Premium plans only, from any door")
  fun supporterSeesPremiumOnly() {
    for (source in listOf(PaywallSource.Settings, PaywallSource.Onboarding, PaywallSource.LockedSound(AccessTier.Premium))) {
      assertEquals(listOf(yearly, monthly), PaywallPlans.offered(all, source, AccessTier.Supporter), "$source")
    }
  }

  @Test
  @DisplayName("A Premium member is offered nothing and is acknowledged everywhere")
  fun premiumMemberOffersNothing() {
    assertEquals(emptyList(), PaywallPlans.offered(all, PaywallSource.Settings, AccessTier.Premium))
    assertTrue(PaywallPlans.isMember(PaywallSource.Settings, AccessTier.Premium, isBilledElsewhere = false))
    assertTrue(PaywallPlans.isMember(PaywallSource.LockedSound(AccessTier.Premium), AccessTier.Premium, isBilledElsewhere = false))
  }

  @Test
  @DisplayName("An item the member's tier already opens is acknowledged; a generic door offers the next tier")
  fun memberAcknowledgement() {
    assertTrue(PaywallPlans.isMember(PaywallSource.LockedSound(AccessTier.Supporter), AccessTier.Supporter, isBilledElsewhere = false))
    assertFalse(PaywallPlans.isMember(PaywallSource.LockedSound(AccessTier.Premium), AccessTier.Supporter, isBilledElsewhere = false))
    assertFalse(PaywallPlans.isMember(PaywallSource.Settings, AccessTier.Supporter, isBilledElsewhere = false))
    assertFalse(PaywallPlans.isMember(PaywallSource.Onboarding, AccessTier.Free, isBilledElsewhere = false))
  }

  @Test
  @DisplayName("A Supporter another store bills is acknowledged at every door, never sold Premium")
  fun billedElsewhereIsAcknowledgedEverywhere() {
    val doors = listOf(
      PaywallSource.Settings,
      PaywallSource.Onboarding,
      PaywallSource.LockedSound(AccessTier.Premium),
      PaywallSource.LockedPlant(AccessTier.Premium),
      PaywallSource.LockedSound(AccessTier.Supporter),
    )
    for (door in doors) assertTrue(PaywallPlans.isMember(door, AccessTier.Supporter, isBilledElsewhere = true), "$door")
  }

  @Test
  @DisplayName("Yearly stays preselected when DEEP Supporter is listed too")
  fun yearlyPreselectedOverSupporter() {
    assertEquals(yearly, PaywallPlans.selected(listOf(supporter, monthly, yearly), selectedId = null))
    assertEquals(supporter, PaywallPlans.selected(all, selectedId = DeepProduct.SUPPORTER_MONTHLY))
  }

  @Test
  @DisplayName("The skeleton draws three rows where DEEP Supporter can show, two otherwise")
  fun skeletonRowCount() {
    assertEquals(3, PaywallPlans.skeletonRows(PaywallSource.Settings, AccessTier.Free))
    assertEquals(3, PaywallPlans.skeletonRows(PaywallSource.LockedSound(AccessTier.Supporter), AccessTier.Free))
    assertEquals(2, PaywallPlans.skeletonRows(PaywallSource.LockedPlant(AccessTier.Premium), AccessTier.Free))
    assertEquals(2, PaywallPlans.skeletonRows(PaywallSource.Settings, AccessTier.Supporter))
  }

  @Test
  @DisplayName("Without a shared trial across all three plans, each row carries its own")
  fun supporterBreaksSharedTrial() {
    assertNull(PaywallPlans.sharedTrialDays(all))
    assertEquals(7, PaywallPlans.sharedTrialDays(all.filter { it.tier == AccessTier.Premium }))
  }

  @Test
  @DisplayName("A door survives the back stack's spelling, tier included")
  fun sourceRoundTrips() {
    val doors = listOf(
      PaywallSource.Settings,
      PaywallSource.Onboarding,
      PaywallSource.LockedSound(AccessTier.Supporter),
      PaywallSource.LockedSound(AccessTier.Premium),
      PaywallSource.LockedPlant(AccessTier.Supporter),
      PaywallSource.LockedPlant(AccessTier.Premium),
    )
    for (door in doors) assertEquals(door, PaywallSource.decode(PaywallSource.encode(door)))
    assertEquals("LockedSound:Supporter", PaywallSource.encode(PaywallSource.LockedSound(AccessTier.Supporter)))
    assertEquals("LockedPlant:Premium", PaywallSource.encode(PaywallSource.LockedPlant(AccessTier.Premium)))
    assertEquals("Settings", PaywallSource.encode(PaywallSource.Settings))
    assertNull(PaywallSource.decode("LockedSound"))
    assertNull(PaywallSource.decode("Elsewhere"))
  }
}
