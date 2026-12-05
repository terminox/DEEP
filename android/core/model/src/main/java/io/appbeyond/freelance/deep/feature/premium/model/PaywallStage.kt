package io.appbeyond.freelance.deep.feature.premium.model

/**
 * What the paywall *is*, as opposed to what the member is doing on it —
 * purchasing decorates [Ready] rather than replacing it.
 *
 * Ported from `PaywallView.Stage` (Deep/Deep/Features/Premium/Screens/PaywallView.swift).
 */
enum class PaywallStage {
  /** The plans haven't come back yet: a breathing skeleton and "One moment". */
  Loading,

  /** The store answered with nothing to sell: a quiet line and "Try again". */
  Unreachable,

  /** Plans to choose from, and the act that buys one. */
  Ready,

  /** The member already holds what this door asks for: an acknowledgement and "Done". */
  Member,

  /** The beat between a successful purchase and leaving the screen. */
  Welcoming,
  ;

  /** Stages whose content is a few lines rather than a screenful — centred rather than hung from the top. */
  val isShort: Boolean get() = this == Welcoming || this == Member

  /** Stages still offering something, so they carry the fine print and the way out. */
  val isSelling: Boolean get() = this != Member && this != Welcoming

  companion object {
    /**
     * Checked in order, and the order matters: a completed purchase flips the
     * store to subscribed, which would otherwise swap the screen to the
     * already-a-member acknowledgement instead of letting the welcome beat
     * play. Without [hasAttemptedLoad], "still loading" and "the store has
     * nothing for us" would look identical.
     *
     * @param isMember [PaywallPlans.isMember] for this door and the store's tier.
     * @param hasPlans whether any plan is offered at this door ([PaywallPlans.offered]).
     */
    fun of(isWelcoming: Boolean, isMember: Boolean, hasPlans: Boolean, hasAttemptedLoad: Boolean): PaywallStage =
      when {
        isWelcoming -> Welcoming
        isMember -> Member
        hasPlans -> Ready
        hasAttemptedLoad -> Unreachable
        else -> Loading
      }
  }
}

/** Which plans the paywall offers, and what it may claim about all of them. */
object PaywallPlans {

  /** The tier a plan must reach to be shown at [source] to a member of [member]; null when none can be. */
  private fun threshold(source: PaywallSource, member: AccessTier): AccessTier? {
    val above = member.next ?: return null
    return maxOf(source.requiredTier, above)
  }

  /**
   * The plans shown at [source] to a member of [member]: those whose tier
   * reaches both what the door asks for and the tier above the member's own.
   * A free member at a Supporter item sees Supporter and both Premium plans;
   * any Premium item, or a Supporter member anywhere, sees the Premium plans
   * only. [plans] keep their order ([SubscriptionPlan.canonicalOrder]).
   */
  fun offered(plans: List<SubscriptionPlan>, source: PaywallSource, member: AccessTier): List<SubscriptionPlan> {
    val threshold = threshold(source, member) ?: return emptyList()
    return plans.filter { it.tier >= threshold }
  }

  /**
   * Whether this door has nothing to sell this member, so the paywall shows
   * the acknowledgement instead of plans: a Premium member anywhere, an item
   * door whose item the member's tier already opens, or any door for a
   * Supporter whose subscription another store bills
   * ([PremiumUpgrade.isBilledElsewhere]), since Premium can't be sold to them
   * here. A generic door offers any other Supporter the Premium plans.
   */
  fun isMember(source: PaywallSource, member: AccessTier, isBilledElsewhere: Boolean): Boolean =
    member.next == null || isBilledElsewhere || (source.isItem && member.unlocks(source.requiredTier))

  /**
   * How many rows the loading skeleton draws: as many as will land. Three
   * when DEEP Supporter can be offered at this door, two (the Premium plans)
   * otherwise.
   */
  fun skeletonRows(source: PaywallSource, member: AccessTier): Int =
    if (threshold(source, member) == AccessTier.Supporter) SUPPORTER_ROWS else PREMIUM_ROWS

  private const val SUPPORTER_ROWS = 3
  private const val PREMIUM_ROWS = 2

  /**
   * The plan the act would buy. Yearly is the preselection without needing to
   * be written into state: an untouched selection — or one naming a plan the
   * store no longer offers — simply resolves to it.
   */
  fun selected(plans: List<SubscriptionPlan>, selectedId: String?): SubscriptionPlan? =
    plans.firstOrNull { it.id == selectedId }
      ?: plans.firstOrNull { it.period == SubscriptionPlan.Period.Yearly && it.tier == AccessTier.Premium }
      ?: plans.firstOrNull()

  /**
   * The trial every plan offers, or null when they differ — including when
   * only one of them has one. Said once over the group only when it is true
   * of the group; otherwise each row carries its own.
   */
  fun sharedTrialDays(plans: List<SubscriptionPlan>): Int? {
    val first = plans.firstOrNull() ?: return null
    return first.freeTrialDays.takeIf { days -> plans.all { it.freeTrialDays == days } }
  }
}
