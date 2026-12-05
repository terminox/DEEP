package io.appbeyond.freelance.deep.feature.premium.model

/**
 * An entitlement the purchasing store reports active: the product behind it,
 * in the store's own id shape, and the store it was bought in (RevenueCat's
 * spelling, e.g. `PLAY_STORE`).
 */
data class ActiveEntitlement(val productId: String, val store: String?)

/**
 * Whether buying a plan must replace a subscription the member already pays
 * for on Google Play.
 *
 * The App Store keeps DEEP Supporter and DEEP Premium in one subscription
 * group, so buying Premium there upgrades Supporter by itself. Play has no
 * groups: bought plainly, Premium starts a second subscription beside
 * Supporter, and the member is billed for both. So a Premium purchase over a
 * Supporter membership bought on Play names the Supporter subscription it
 * replaces. The app charges the prorated price, so the upgrade happens now
 * and the unused Supporter time is credited against it.
 */
object PlanReplacement {

  /**
   * The Play subscription id (the part before ':') that a purchase of [plan]
   * replaces, or null to buy it plainly. Only a Premium plan bought over an
   * active Supporter membership that is not already Premium, and that came
   * from Play, replaces anything: Play can't replace a subscription bought on
   * the App Store or granted by RevenueCat.
   *
   * @param premium the active `deep_premium` entitlement, if any.
   * @param supporter the active `deep_supporter` entitlement, if any.
   */
  fun replacedPlaySubscription(
    plan: SubscriptionPlan,
    premium: ActiveEntitlement?,
    supporter: ActiveEntitlement?,
  ): String? {
    if (plan.tier != AccessTier.Premium || premium != null) return null
    val current = supporter?.takeIf { it.store == SubscriptionManagement.PLAY_STORE } ?: return null
    return DeepProduct.subscriptionId(current.productId)
  }
}
