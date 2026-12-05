package io.appbeyond.freelance.deep.feature.premium.model

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/**
 * The ladder DEEP's paid plans climb: Free < Supporter < Premium.
 *
 * One ladder serves both sides of every lock. Content carries the tier that
 * opens it (deep-api's `accessTier`), and a member holds the tier their
 * membership grants, [Free] being no membership at all. Content opens when
 * the member's tier reaches the content's ([unlocks]). Premium members open
 * Supporter content too, because every paid product also carries the
 * `deep_supporter` entitlement.
 *
 * Declared lowest first: the comparisons lean on that order. Serialized under
 * deep-api's names, so a remembered blob and the wire spell it the same way.
 */
@Serializable
enum class AccessTier {
  @SerialName("FREE")
  Free,

  @SerialName("SUPPORTER")
  Supporter,

  @SerialName("PREMIUM")
  Premium,
  ;

  /** Whether a member of this tier may open [content]. Free content opens for everyone. */
  fun unlocks(content: AccessTier): Boolean = this >= content

  /** The tier above this one, or null at the top. */
  val next: AccessTier? get() = entries.getOrNull(ordinal + 1)

  companion object {
    /** deep-api's spelling, or null for anything else (absent, or a tier this build doesn't know). */
    fun fromServer(raw: String?): AccessTier? = entries.firstOrNull { it.wireName == raw }

    /**
     * A content object's tier: `accessTier` when the server sends one. An
     * older server sends only `isPremium`, and everything it marked premium
     * is Premium.
     */
    fun ofContent(accessTier: String?, isPremium: Boolean): AccessTier =
      fromServer(accessTier) ?: if (isPremium) Premium else Free

    /**
     * The tier an `entitlement` object grants: `tier` when the server sends
     * one, else `active`. An older server's `active` means DEEP Premium,
     * because Premium was the only plan it knew. A newer server keeps `active`
     * for Premium alone and sends `tier: null` for no membership.
     */
    fun ofEntitlement(tier: String?, active: Boolean): AccessTier =
      fromServer(tier) ?: if (active) Premium else Free

    /** The highest of [tiers]; [Free] when there are none. */
    fun highest(vararg tiers: AccessTier): AccessTier = tiers.maxOrNull() ?: Free
  }

  private val wireName: String get() = name.uppercase()
}
