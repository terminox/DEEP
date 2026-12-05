package io.appbeyond.freelance.deep.feature.premium.model

import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** When a purchase must replace a Play subscription instead of billing beside it. */
class PlanReplacementTest {

  private fun plan(id: String, tier: AccessTier, period: SubscriptionPlan.Period = SubscriptionPlan.Period.Monthly) =
    SubscriptionPlan(
      id = id,
      period = period,
      tier = tier,
      displayPrice = "",
      priceMicros = 1_000_000L,
      currencyCode = "THB",
    )

  private val premiumYearly = plan("deep.pro.yearly:yearly", AccessTier.Premium, SubscriptionPlan.Period.Yearly)
  private val premiumMonthly = plan("deep.pro.monthly:monthly", AccessTier.Premium)
  private val supporterPlan = plan("deep.supporter.monthly:monthly", AccessTier.Supporter)

  private val playSupporter = ActiveEntitlement("deep.supporter.monthly:monthly", SubscriptionManagement.PLAY_STORE)

  @Test
  @DisplayName("Premium over a Play Supporter subscription replaces it, named without its base plan")
  fun premiumReplacesPlaySupporter() {
    assertEquals("deep.supporter.monthly", PlanReplacement.replacedPlaySubscription(premiumYearly, null, playSupporter))
    assertEquals("deep.supporter.monthly", PlanReplacement.replacedPlaySubscription(premiumMonthly, null, playSupporter))
  }

  @Test
  @DisplayName("A Supporter membership from another store, or granted, is bought over plainly")
  fun otherStoresBuyPlainly() {
    val appStore = ActiveEntitlement("deep.supporter.monthly", SubscriptionManagement.APP_STORE)
    val granted = ActiveEntitlement("rc_promo_deep_supporter_monthly", SubscriptionManagement.PROMOTIONAL)
    assertNull(PlanReplacement.replacedPlaySubscription(premiumYearly, null, appStore))
    assertNull(PlanReplacement.replacedPlaySubscription(premiumYearly, null, granted))
    assertNull(PlanReplacement.replacedPlaySubscription(premiumYearly, null, playSupporter.copy(store = null)))
  }

  @Test
  @DisplayName("Nothing active, an active Premium, or a Supporter plan replaces nothing")
  fun nothingToReplace() {
    assertNull(PlanReplacement.replacedPlaySubscription(premiumYearly, null, null))
    val playPremium = ActiveEntitlement("deep.pro.monthly:monthly", SubscriptionManagement.PLAY_STORE)
    assertNull(PlanReplacement.replacedPlaySubscription(premiumYearly, playPremium, playSupporter))
    assertNull(PlanReplacement.replacedPlaySubscription(supporterPlan, null, null))
    assertNull(PlanReplacement.replacedPlaySubscription(supporterPlan, null, playSupporter))
  }
}
