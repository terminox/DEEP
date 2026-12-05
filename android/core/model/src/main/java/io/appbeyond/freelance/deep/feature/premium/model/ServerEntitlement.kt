package io.appbeyond.freelance.deep.feature.premium.model

import java.time.Instant

/**
 * The server's answer about this member's DEEP membership, narrowed to plain values.
 *
 * deep-api is the authority on access — it hears RevenueCat's webhooks and
 * withholds premium audio from anyone it doesn't count as a member — so its
 * answer is one of the two inputs [io.appbeyond.freelance.deep.feature.premium.store.ReconciledPremiumAccess]
 * reconciles. Ported from `ServerEntitlement` in
 * Deep/Deep/Features/Premium/Store/EntitlementFetching.swift; the wire shape
 * and its defaults live with the DTOs in `:app`.
 *
 * @property tier the highest tier the server counts this member for;
 *   [AccessTier.Free] when none. The DTO mapping falls back to `active`
 *   (DEEP Premium) for an older server that sends no tier.
 * @property periodType NORMAL | TRIAL | INTRO …, as RevenueCat names it.
 * @property store APP_STORE | PLAY_STORE | PROMOTIONAL …, as RevenueCat names it.
 */
data class ServerEntitlement(
  val tier: AccessTier,
  val productId: String? = null,
  val expiresAt: Instant? = null,
  val willRenew: Boolean = false,
  val periodType: String? = null,
  val inGracePeriod: Boolean = false,
  val store: String? = null,
) {
  /** Whether the server counts any membership at all, Supporter or Premium. */
  val isActive: Boolean get() = tier != AccessTier.Free

  companion object {
    /** A DEEP Premium member, for previews and tests. */
    val member = ServerEntitlement(
      tier = AccessTier.Premium,
      productId = DeepProduct.YEARLY,
      willRenew = true,
      store = "PLAY_STORE",
    )

    /** A DEEP Supporter member, for previews and tests. */
    val supporter = ServerEntitlement(
      tier = AccessTier.Supporter,
      productId = DeepProduct.SUPPORTER_MONTHLY,
      willRenew = true,
      store = "PLAY_STORE",
    )

    /** No membership, for previews and tests. */
    val lapsed = ServerEntitlement(tier = AccessTier.Free)
  }
}
