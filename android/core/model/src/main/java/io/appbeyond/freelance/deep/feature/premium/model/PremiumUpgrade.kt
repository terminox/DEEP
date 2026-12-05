package io.appbeyond.freelance.deep.feature.premium.model

/**
 * Whether DEEP Premium can be sold to this member here, on Google Play.
 *
 * A DEEP Supporter membership billed by another store (bought on an iPhone,
 * or anywhere that isn't Play) can't be upgraded from this app: Play can't
 * replace a subscription it doesn't bill, so selling Premium here would
 * start a second subscription and bill the member twice. That member is
 * acknowledged instead, and told to upgrade where they subscribed. A
 * Supporter billed by Play is upgraded in place ([PlanReplacement]); a
 * granted one has nothing to replace, so it is offered Premium as anyone is.
 */
object PremiumUpgrade {

  /**
   * The stores a Supporter membership may come from and still be upgraded
   * here. RevenueCat's Test Store is the sandbox that stands in for Play in a
   * development build, so it counts as this store.
   */
  private val upgradableHere = setOf(
    SubscriptionManagement.PLAY_STORE,
    SubscriptionManagement.PROMOTIONAL,
    SubscriptionManagement.TEST_STORE,
  )

  /**
   * Whether [member] is a DEEP Supporter whose subscription another store
   * bills, so DEEP Premium must not be sold here. The billing store is read
   * from the purchasing store's own active Supporter entitlement when it has
   * one (RevenueCat knows it offline), else from the server's entitlement
   * when that is the Supporter one. With neither, nothing is known against
   * the sale, and Premium is offered.
   *
   * @param storeSupporter the active `deep_supporter` entitlement the
   *   purchasing store sees, if any.
   * @param server the server's entitlement, if it has answered.
   */
  fun isBilledElsewhere(
    member: AccessTier,
    storeSupporter: ActiveEntitlement?,
    server: ServerEntitlement?,
  ): Boolean {
    if (member != AccessTier.Supporter) return false
    val store = storeSupporter?.store
      ?: server?.takeIf { it.tier == AccessTier.Supporter }?.store
      ?: return false
    return store !in upgradableHere
  }
}
