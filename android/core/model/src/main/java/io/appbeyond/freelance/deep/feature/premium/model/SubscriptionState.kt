package io.appbeyond.freelance.deep.feature.premium.model

/**
 * What the purchasing store says about this member's DEEP membership.
 * [Unknown] until the store has been asked; anything other than [Subscribed]
 * reads as "not yet a member" to the store.
 *
 * Ported from `SubscriptionState` in
 * Deep/Deep/Features/Premium/Models/SubscriptionPlan.swift. Store-only on
 * purpose: the server's answer lives in [io.appbeyond.freelance.deep.feature.premium.store.PremiumAccess],
 * and only there do the two meet.
 */
sealed interface SubscriptionState {
  data object Unknown : SubscriptionState

  data object None : SubscriptionState

  /**
   * An active membership. [tier] is the highest entitlement active
   * (`deep_premium` beats `deep_supporter`), and [productId] is the product
   * behind it: the store's own identifier, `deep.pro.yearly` from the Test
   * Store or Play's `subscriptionId:basePlanId` shape. [DeepProduct.planOf]
   * reads either.
   */
  data class Subscribed(val productId: String, override val tier: AccessTier) : SubscriptionState

  val isSubscribed: Boolean get() = this is Subscribed

  /** The tier the store grants: [AccessTier.Free] unless [Subscribed]. */
  val tier: AccessTier get() = AccessTier.Free

  companion object {
    private const val NONE = "none"
    private const val SUBSCRIBED_PREFIX = "subscribed:"
    private const val SUPPORTER_PREFIX = "supporter:"

    /**
     * The remembered state: `subscribed:<productId>` for DEEP Premium (the
     * spelling iOS's `SubscriptionStatusCache` and earlier builds use, so a
     * Premium member's cache survives the update), `supporter:<productId>`
     * for DEEP Supporter, or `none`. [Unknown] is transient and never encoded
     * (null).
     */
    fun encode(state: SubscriptionState): String? = when (state) {
      is Subscribed -> when (state.tier) {
        AccessTier.Supporter -> SUPPORTER_PREFIX + state.productId
        else -> SUBSCRIBED_PREFIX + state.productId
      }
      None -> NONE
      Unknown -> null
    }

    /** The inverse of [encode]; null for anything it never wrote. */
    fun decode(raw: String?): SubscriptionState? = when {
      raw == null -> null
      raw == NONE -> None
      raw.startsWith(SUBSCRIBED_PREFIX) -> Subscribed(raw.removePrefix(SUBSCRIBED_PREFIX), AccessTier.Premium)
      raw.startsWith(SUPPORTER_PREFIX) -> Subscribed(raw.removePrefix(SUPPORTER_PREFIX), AccessTier.Supporter)
      else -> null
    }
  }
}

/**
 * Product identifiers for DEEP's plans, the same ids in the RevenueCat Test
 * Store, App Store Connect and Play Console. The Premium ids keep the
 * product's former name: a store product id can never be reused.
 *
 * Ported from `DeepProduct` in Deep/Deep/Features/Premium/Store/SubscriptionStore.swift.
 */
object DeepProduct {
  const val MONTHLY = "deep.pro.monthly"
  const val YEARLY = "deep.pro.yearly"
  const val SUPPORTER_MONTHLY = "deep.supporter.monthly"

  /**
   * The billing period a product id names, or null for any other product.
   * Play spells a subscription product `subscriptionId:basePlanId`; only the
   * part before the colon names the plan.
   */
  fun planOf(productId: String): SubscriptionPlan.Period? = when (subscriptionId(productId)) {
    YEARLY -> SubscriptionPlan.Period.Yearly
    MONTHLY, SUPPORTER_MONTHLY -> SubscriptionPlan.Period.Monthly
    else -> null
  }

  /** The tier a product id sells, or null for any other product. */
  fun tierOf(productId: String): AccessTier? = when (subscriptionId(productId)) {
    YEARLY, MONTHLY -> AccessTier.Premium
    SUPPORTER_MONTHLY -> AccessTier.Supporter
    else -> null
  }

  /** The subscription half of a Play product id; the whole id anywhere else. */
  fun subscriptionId(productId: String): String = productId.substringBefore(':')
}

/**
 * The RevenueCat entitlements, as the DEEP project names them and deep-api's
 * webhook reads them (`REVENUECAT_ENTITLEMENT_ID`,
 * `REVENUECAT_SUPPORTER_ENTITLEMENT_ID`). [PREMIUM] is on the two Premium
 * products only; [SUPPORTER] is on every product, Premium included.
 */
object DeepEntitlement {
  const val PREMIUM = "deep_premium"
  const val SUPPORTER = "deep_supporter"
}
