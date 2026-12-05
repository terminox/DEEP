package io.appbeyond.freelance.deep.feature.premium.model

/**
 * Which door the paywall was opened from, and the tier that door asks for.
 *
 * The door tailors the subhead. [requiredTier] decides which plans are shown
 * ([PaywallPlans.offered]): a locked Supporter item shows every plan that
 * opens it, and a locked Premium item shows only the Premium plans. The
 * generic doors ask for Supporter, the lowest paid tier, so a free member
 * sees every plan.
 *
 * Ported from Deep/Deep/Features/Premium/Models/PaywallSource.swift; the
 * subheads themselves are string resources the paywall picks by this value.
 */
sealed interface PaywallSource {

  /** The lowest tier that opens what was tapped. */
  val requiredTier: AccessTier

  /**
   * Whether the door asks for one item, rather than for a membership in
   * general. An item door that the member's tier already opens has nothing
   * left to sell ([PaywallPlans.isMember]); a generic door always offers the
   * next tier up.
   */
  val isItem: Boolean get() = this is LockedSound || this is LockedPlant

  /** The "Upgrade to DEEP Premium" row in Settings. */
  data object Settings : PaywallSource {
    override val requiredTier: AccessTier get() = AccessTier.Supporter
  }

  /** The premium step during onboarding, after the account is made. */
  data object Onboarding : PaywallSource {
    override val requiredTier: AccessTier get() = AccessTier.Supporter
  }

  /** A locked sound, reached from a collection, the playlist or a Home play button. */
  data class LockedSound(override val requiredTier: AccessTier) : PaywallSource

  /** A locked plant, tapped (or confirmed) in the Garden's plant picker. */
  data class LockedPlant(override val requiredTier: AccessTier) : PaywallSource

  companion object {
    private const val SEPARATOR = ":"

    /**
     * A stable spelling for a navigation back stack: the door, then for an
     * item door its tier's [AccessTier.name] (`LockedSound:Supporter`,
     * `LockedPlant:Premium`, `Settings`). [decode] reads it back.
     */
    fun encode(source: PaywallSource): String = when (source) {
      Settings -> "Settings"
      Onboarding -> "Onboarding"
      is LockedSound -> "LockedSound$SEPARATOR${source.requiredTier.name}"
      is LockedPlant -> "LockedPlant$SEPARATOR${source.requiredTier.name}"
    }

    /** The inverse of [encode]; null for anything it never wrote. */
    fun decode(raw: String): PaywallSource? {
      val door = raw.substringBefore(SEPARATOR)
      val tier = AccessTier.entries.firstOrNull { it.name == raw.substringAfter(SEPARATOR, "") }
      return when (door) {
        "Settings" -> Settings
        "Onboarding" -> Onboarding
        "LockedSound" -> tier?.let(::LockedSound)
        "LockedPlant" -> tier?.let(::LockedPlant)
        else -> null
      }
    }
  }
}
