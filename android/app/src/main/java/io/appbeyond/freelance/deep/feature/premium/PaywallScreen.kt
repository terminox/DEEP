package io.appbeyond.freelance.deep.feature.premium

import androidx.activity.compose.LocalActivity
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import io.appbeyond.freelance.deep.feature.premium.model.PremiumUpgrade
import io.appbeyond.freelance.deep.R
import io.appbeyond.freelance.deep.feature.onboarding.components.CraftingChecklistRow
import io.appbeyond.freelance.deep.feature.onboarding.components.DeepLogoMark
import io.appbeyond.freelance.deep.feature.onboarding.screens.OnboardingLogoText
import io.appbeyond.freelance.deep.feature.premium.components.PaywallFinePrint
import io.appbeyond.freelance.deep.feature.premium.components.PaywallPlanRow
import io.appbeyond.freelance.deep.feature.premium.components.PaywallRestorePhase
import io.appbeyond.freelance.deep.feature.premium.components.billingLine
import io.appbeyond.freelance.deep.feature.premium.components.rememberDeviceLocale
import io.appbeyond.freelance.deep.feature.premium.model.AccessTier
import io.appbeyond.freelance.deep.feature.premium.model.DeepProduct
import io.appbeyond.freelance.deep.feature.premium.model.PaywallPlans
import io.appbeyond.freelance.deep.feature.premium.model.PaywallPricing
import io.appbeyond.freelance.deep.feature.premium.model.PaywallSource
import io.appbeyond.freelance.deep.feature.premium.model.PaywallStage
import io.appbeyond.freelance.deep.feature.premium.model.PurchaseOutcome
import io.appbeyond.freelance.deep.feature.premium.model.SubscriptionPlan
import io.appbeyond.freelance.deep.feature.premium.model.SubscriptionState
import io.appbeyond.freelance.deep.feature.premium.store.FakePremiumAccess
import io.appbeyond.freelance.deep.feature.premium.store.MockSubscriptionStore
import io.appbeyond.freelance.deep.feature.premium.store.SubscriptionStore
import io.appbeyond.freelance.deep.shared.components.AtmosphereBackground
import io.appbeyond.freelance.deep.shared.components.LocalMiniPlayerClearance
import io.appbeyond.freelance.deep.shared.components.RewardContinueButton
import io.appbeyond.freelance.deep.shared.components.SkeletonBlock
import io.appbeyond.freelance.deep.shared.components.SkeletonTextLine
import io.appbeyond.freelance.deep.shared.components.skeletonBreath
import io.appbeyond.freelance.deep.theme.DeepTheme
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.NOTE_HOLD_MILLIS
import io.appbeyond.freelance.deep.theme.WELCOME_HOLD_MILLIS
import io.appbeyond.freelance.deep.theme.bloom
import io.appbeyond.freelance.deep.theme.card
import io.appbeyond.freelance.deep.theme.chip
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.exhale
import io.appbeyond.freelance.deep.theme.frostedCard
import io.appbeyond.freelance.deep.theme.moonCream
import io.appbeyond.freelance.deep.theme.rhythm
import io.appbeyond.freelance.deep.theme.softPress
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// MARK: - Constants

/** The mark a size down from the account screen's, and a little larger while welcoming — iOS's 56 / 72. */
private val MARK_SIZE = 56.dp
private val MARK_SIZE_WELCOMING = 72.dp
private val MARK_TOP_PADDING = 4.dp

/** The wordmark's width — iOS's `frame(maxWidth: 170)`. */
private val LOGO_TEXT_MAX_WIDTH = 170.dp

private val HERO_SPACING = 14.dp
private val CONTENT_BOTTOM_PADDING = 12.dp

/** The benefits card — iOS's `VStack(spacing: 18)`, `.padding(.vertical, 20).padding(.horizontal, 18)`. */
private val BENEFIT_SPACING = 18.dp
private val BENEFIT_PADDING_VERTICAL = 20.dp
private val BENEFIT_PADDING_HORIZONTAL = 18.dp

private val PLAN_SPACING = 14.dp

/**
 * The skeleton mirrors the real rows' geometry, and their number
 * ([PaywallPlans.skeletonRows]), so nothing jumps when the plans land.
 */
private val SKELETON_LABEL_WIDTH = 96.dp
private val SKELETON_ROW_HEIGHT = 84.dp

/** The unreachable note — iOS's chip (`.padding(.horizontal, 22).padding(.vertical, 12)`) and its air. */
private val UNREACHABLE_SPACING = 14.dp
private val UNREACHABLE_PADDING_VERTICAL = 24.dp
private val RETRY_PADDING_HORIZONTAL = 22.dp
private val RETRY_PADDING_VERTICAL = 12.dp

/** The action bar — iOS's `VStack(spacing: 12)`, `.padding(.top, 14).padding(.bottom, 12)`. */
private val BAR_SPACING = 12.dp
private val BAR_PADDING_TOP = 14.dp
private val BAR_PADDING_BOTTOM = 12.dp

/** The act's floor — the capsule's own 56dp, held by the labels that stand in for it. */
private val ACTION_MIN_HEIGHT = 56.dp

/** "Not right now"'s tap target — iOS's `frame(minHeight: 44)`. */
private val DECLINE_MIN_HEIGHT = 44.dp

// MARK: - State

/**
 * Where a purchase has got to — iOS's `PaywallView.PurchasePhase`.
 * [Welcoming] is the beat between a successful purchase and leaving the
 * screen; it remembers the tier bought, because by then the store already
 * counts the member at that tier and the plan list has moved on.
 */
sealed interface PurchasePhase {
  data object Idle : PurchasePhase
  data class Purchasing(val productId: String) : PurchasePhase
  data object Pending : PurchasePhase
  data object Failed : PurchasePhase
  data class Welcoming(val tier: AccessTier) : PurchasePhase
}

// MARK: - Screen

/**
 * The one paywall. Every door opens onto this screen; the subhead knows which
 * door it was ([source]), and the plans shown are the ones that open what the
 * door asks for, above the tier the member already holds
 * ([PaywallPlans.offered]): Premium yearly, Premium monthly, then DEEP
 * Supporter where it helps. Yearly stays preselected.
 *
 * Ported from Deep/Deep/Features/Premium/Screens/PaywallView.swift. It is a
 * screen, not a sheet or a dialog — a place you go: pushed onto a tab's stack
 * from Settings or a locked sound, onto the plant picker's own stack inside
 * its sheet, and stood up as a step in the first run. One arrangement serves
 * every door, so nothing about it branches on how it was reached.
 *
 * There is no close control in a corner, deliberately. An X reads as an
 * escape hatch from a demand, and this is meant to read as an invitation: the
 * way out is a quiet "Not right now" at the foot — and system back, wherever
 * the screen's coordinator allows it.
 *
 * It reads the purchasing store and the one premium answer from
 * [LocalSubscriptionStore] / [LocalPremiumAccess], and the store's sheet needs
 * this screen's activity ([LocalActivity]). The member's tier is the higher of
 * the store's ([SubscriptionState.tier]) and the resolved one
 * ([PremiumAccess.tier][io.appbeyond.freelance.deep.feature.premium.store.PremiumAccess.tier]),
 * as Settings reads it. Stages, in
 * order: welcoming → member → ready → unreachable → loading ([PaywallStage.of]). A purchase
 * unlocks at once on the store's word ([PremiumAccess.didPurchase][io.appbeyond.freelance.deep.feature.premium.store.PremiumAccess.didPurchase]),
 * holds the welcome for [WELCOME_HOLD_MILLIS] with a success haptic, then
 * finishes; backing out of Play's sheet says nothing; a payment awaiting
 * approval and a failure each leave a quiet line under the act.
 *
 * Only the act is pinned. The fine print scrolls with the content it
 * describes — pinning it too would leave the plan rows a sliver of screen,
 * with the monthly option hidden behind a wall of terms. The pinned bar sits
 * above [LocalMiniPlayerClearance], so a playing track's pill never covers it.
 *
 * @param onFinish the member is done here — bought, declined or acknowledged.
 *   The screen never leaves under its own power: the coordinator that pushed
 *   it pops it, or routes on.
 * @param drawsAtmosphere false where a coordinator already keeps one
 *   persistent atmosphere under every step (onboarding), so a hand-off never
 *   crossfades two of them.
 * @param initialPurchase opens the screen already in a state a tap would
 *   otherwise have to produce — previews only.
 */
@Composable
fun PaywallScreen(
  source: PaywallSource,
  onFinish: () -> Unit,
  modifier: Modifier = Modifier,
  drawsAtmosphere: Boolean = true,
  initialPurchase: PurchasePhase = PurchasePhase.Idle,
) {
  val store = LocalSubscriptionStore.current
  val premiumAccess = LocalPremiumAccess.current
  val activity = LocalActivity.current
  val haptics = LocalHapticFeedback.current
  val scope = rememberCoroutineScope()
  val deviceLocale = rememberDeviceLocale()

  val status by store.status.collectAsStateWithLifecycle()
  val accessTier by premiumAccess.tier.collectAsStateWithLifecycle()
  val serverEntitlement by premiumAccess.entitlement.collectAsStateWithLifecycle()
  val storeSupporter by store.activeSupporter.collectAsStateWithLifecycle()
  val plans by store.plans.collectAsStateWithLifecycle()

  var selectedPlanId by rememberSaveable { mutableStateOf<String?>(null) }
  var purchase by remember { mutableStateOf(initialPurchase) }
  var restore by remember { mutableStateOf(PaywallRestorePhase.Idle) }
  // Whether `loadPlans()` has returned at least once. Without it, "still
  // loading" and "the store has nothing for us" look identical.
  var hasAttemptedLoad by remember { mutableStateOf(false) }
  var loadAttempt by remember { mutableIntStateOf(0) }

  LaunchedEffect(store, loadAttempt) {
    hasAttemptedLoad = false
    try {
      store.loadPlans()
    } catch (cancelled: CancellationException) {
      throw cancelled
    } catch (_: Exception) {
      // An unreachable store reads as no plans, whatever the reason.
    }
    hasAttemptedLoad = true
  }

  // The store's tier or the member's resolved one, whichever is higher: a
  // membership only the server knows (bought on an iPhone, or granted) must
  // not be offered again, and Settings offers the upgrade on the same answer.
  val member = maxOf(status.tier, accessTier)
  // A Supporter another store bills can't be sold Premium here; every door
  // acknowledges them instead, and says where to upgrade.
  val isBilledElsewhere = PremiumUpgrade.isBilledElsewhere(member, storeSupporter, serverEntitlement)
  val offered = PaywallPlans.offered(plans, source, member)
  val stage = PaywallStage.of(
    isWelcoming = purchase is PurchasePhase.Welcoming,
    isMember = PaywallPlans.isMember(source, member, isBilledElsewhere),
    hasPlans = offered.isNotEmpty(),
    hasAttemptedLoad = hasAttemptedLoad,
  )
  val selectedPlan = PaywallPlans.selected(offered, selectedPlanId)
  val welcomedTier = (purchase as? PurchasePhase.Welcoming)?.tier

  // The welcome and the acknowledgement are a few centred lines: they start
  // from the top, never at the offset the plan list was scrolled to, which
  // would leave the headline under the status bar.
  val scroll = rememberScrollState()
  LaunchedEffect(stage.isShort) {
    if (stage.isShort) scroll.animateScrollTo(0, bloom())
  }
  val isPurchasing = purchase is PurchasePhase.Purchasing

  // The welcome beat, felt as well as read.
  LaunchedEffect(stage == PaywallStage.Welcoming) {
    if (stage == PaywallStage.Welcoming) haptics.performHapticFeedback(HapticFeedbackType.Confirm)
  }

  fun buy() {
    val plan = selectedPlan ?: return
    val host = activity ?: return
    if (isPurchasing) return
    purchase = PurchasePhase.Purchasing(plan.id)
    scope.launch {
      try {
        // The purchase and its confirmation run non-cancellably: this scope
        // dies with the screen, and a member who backs out while Play's sheet
        // finishes must still have the server told (iOS runs this in an
        // unstructured Task that outlives the view). Only what the screen
        // shows afterwards is the screen's.
        val outcome = withContext(NonCancellable) {
          store.purchase(host, plan).also { outcome ->
            // Unlock now, on the store's word, and have the server confirm it
            // behind the welcome — content re-fetches when it does.
            if (outcome == PurchaseOutcome.Purchased) premiumAccess.didPurchase(plan.tier)
          }
        }
        when (outcome) {
          PurchaseOutcome.Purchased -> {
            purchase = PurchasePhase.Welcoming(plan.tier)
            // A beat to read the welcome, then out. No confetti.
            delay(WELCOME_HOLD_MILLIS)
            onFinish()
          }
          // Backing out is not a failure. Say nothing at all.
          PurchaseOutcome.Cancelled -> purchase = PurchasePhase.Idle
          PurchaseOutcome.Pending -> purchase = PurchasePhase.Pending
        }
      } catch (cancelled: CancellationException) {
        throw cancelled
      } catch (_: Exception) {
        purchase = PurchasePhase.Failed
        delay(NOTE_HOLD_MILLIS)
        if (purchase == PurchasePhase.Failed) purchase = PurchasePhase.Idle
      }
    }
  }

  // The restore machine Settings already runs: a failure is a quiet line, and
  // either way the control settles back after a beat.
  fun restorePurchases() {
    if (restore == PaywallRestorePhase.Working) return
    restore = PaywallRestorePhase.Working
    scope.launch {
      // Non-cancellable for the same reason as a purchase: leaving mid-restore
      // must not drop the server's confirmation of a membership it found.
      val found = try {
        withContext(NonCancellable) {
          store.restore()
          val restored = store.status.value
          restored.isSubscribed.also { found ->
            // The server has to hear about it too, or the audio it withholds
            // stays withheld: confirm a restored membership the way a
            // purchase is.
            if (found) premiumAccess.didPurchase(restored.tier)
          }
        }
      } catch (cancelled: CancellationException) {
        throw cancelled
      } catch (_: Exception) {
        restore = PaywallRestorePhase.Failed
        delay(NOTE_HOLD_MILLIS)
        if (restore == PaywallRestorePhase.Failed) restore = PaywallRestorePhase.Idle
        return@launch
      }
      // A restore that lands turns the screen into the member
      // acknowledgement, which is the confirmation. One that finds nothing has
      // to say so — a Restore that answers with silence reads as a dead button.
      restore = if (found) PaywallRestorePhase.Restored else PaywallRestorePhase.NothingFound
      delay(NOTE_HOLD_MILLIS)
      if (restore == PaywallRestorePhase.Restored || restore == PaywallRestorePhase.NothingFound) {
        restore = PaywallRestorePhase.Idle
      }
    }
  }

  Box(
    modifier
      .fillMaxSize()
      .then(if (drawsAtmosphere) Modifier.background(Color.moonCream) else Modifier),
  ) {
    // The screen owns its own ground, so it reads the same wherever it is pushed.
    if (drawsAtmosphere) AtmosphereBackground()

    Column(Modifier.fillMaxSize()) {
      BoxWithConstraints(
        Modifier
          .weight(1f)
          .fillMaxWidth()
          .statusBarsPadding(),
      ) {
        val viewport = maxHeight
        Column(
          Modifier
            .fillMaxSize()
            .verticalScroll(scroll),
        ) {
          Column(
            Modifier
              .fillMaxWidth()
              // The welcome beat and the member acknowledgement are a few
              // lines each; hung from the top of a full-height screen they sit
              // above a void. Centred only then, since a scrolling screen
              // pinned to the viewport would clip everything past the fold.
              .heightIn(min = if (stage.isShort) viewport else 0.dp)
              .padding(horizontal = Dp.edge)
              .padding(top = Dp.rhythm, bottom = CONTENT_BOTTOM_PADDING),
            verticalArrangement = Arrangement.spacedBy(
              Dp.rhythm,
              if (stage.isShort) Alignment.CenterVertically else Alignment.Top,
            ),
          ) {
            Hero(
              stage = stage,
              source = source,
              status = status,
              member = member,
              isBilledElsewhere = isBilledElsewhere,
              restore = restore,
              welcomedTier = welcomedTier,
              // The onboarding line promises a trial of DEEP Premium, so it
              // asks only the Premium plans; DEEP Supporter has no trial.
              premiumTrialDays = PaywallPlans.sharedTrialDays(offered.filter { it.tier == AccessTier.Premium }),
            )
            // What Premium opens: sold beside the plans and confirmed by a
            // Premium welcome, but untrue of what a Supporter just bought.
            AnimatedVisibility(
              visible = stage != PaywallStage.Member && !(stage == PaywallStage.Welcoming && welcomedTier == AccessTier.Supporter),
              enter = fadeIn(bloom()),
              exit = fadeOut(bloom()),
            ) {
              Benefits()
            }
            PlanBand(
              stage = stage,
              plans = offered,
              skeletonRows = PaywallPlans.skeletonRows(source, member),
              selectedPlan = selectedPlan,
              isPurchasing = isPurchasing,
              onSelect = { plan ->
                if (plan.id != selectedPlan?.id) haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                selectedPlanId = plan.id
              },
              onRetry = { loadAttempt += 1 },
            )
            if (stage.isSelling) {
              PaywallFinePrint(
                billingLine = selectedPlan?.takeIf { stage == PaywallStage.Ready }?.let { billingLine(it, deviceLocale) },
                restore = restore,
                onRestore = ::restorePurchases,
              )
            }
          }
        }
      }

      ActionBar(
        stage = stage,
        purchase = purchase,
        selectedPlan = selectedPlan,
        onBuy = ::buy,
        onFinish = onFinish,
      )
    }
  }
}

// MARK: - Hero

/**
 * The same lockup the account screen wears, a size down: arriving here
 * straight from signing up, it should read as the same doorway. The product's
 * name on every door; only the two stages no longer selling say otherwise.
 */
@Composable
private fun Hero(
  stage: PaywallStage,
  source: PaywallSource,
  status: SubscriptionState,
  member: AccessTier,
  isBilledElsewhere: Boolean,
  restore: PaywallRestorePhase,
  welcomedTier: AccessTier?,
  premiumTrialDays: Int?,
) {
  // The mark is drawn once at its welcoming size and scaled down from it:
  // its halo is a blurred mask cached per size, so animating the size itself
  // would re-blur it every frame of the bloom.
  val markScale by animateFloatAsState(
    targetValue = if (stage == PaywallStage.Welcoming) 1f else MARK_SIZE / MARK_SIZE_WELCOMING,
    animationSpec = bloom(),
    label = "paywall-mark",
  )
  val headline = stringResource(
    when (stage) {
      PaywallStage.Welcoming ->
        if (welcomedTier == AccessTier.Supporter) R.string.paywall_headline_welcome_supporter else R.string.paywall_headline_welcome
      PaywallStage.Member -> R.string.paywall_headline_member
      else -> R.string.paywall_headline
    },
  )
  val subhead = when {
    // "Everything is open now" is only true of DEEP Premium; a Supporter is
    // told their membership is active instead.
    stage == PaywallStage.Welcoming -> stringResource(
      if (welcomedTier == AccessTier.Supporter) R.string.paywall_member_supporter else R.string.paywall_subhead_welcome,
    )
    stage == PaywallStage.Member -> stringResource(memberSubhead(status, member, restore))
    // A DEEP Supporter is here for the step up, at whichever door: what they
    // already have is the thing to acknowledge, as on iOS.
    stage == PaywallStage.Ready && member == AccessTier.Supporter -> stringResource(
      if (restore == PaywallRestorePhase.Restored) R.string.paywall_restored else R.string.paywall_member_supporter,
    )
    source == PaywallSource.Onboarding -> onboardingSubhead(premiumTrialDays)
    else -> stringResource(source.subhead)
  }

  Column(
    Modifier.fillMaxWidth(),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(HERO_SPACING),
  ) {
    Box(
      Modifier
        .padding(top = MARK_TOP_PADDING)
        .size(MARK_SIZE_WELCOMING * markScale),
      contentAlignment = Alignment.Center,
    ) {
      DeepLogoMark(
        size = MARK_SIZE_WELCOMING,
        tint = Color.moonCream,
        isGlowing = true,
        modifier = Modifier
          .requiredSize(MARK_SIZE_WELCOMING)
          .graphicsLayer {
            scaleX = markScale
            scaleY = markScale
          },
      )
    }
    OnboardingLogoText(Modifier.widthIn(max = LOGO_TEXT_MAX_WIDTH))
    Crossfade(targetState = headline, animationSpec = bloom(), label = "paywall-headline") { text ->
      Text(
        text = text,
        style = DeepType.displayTitle,
        color = Color.deepPlum,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().semantics { heading() },
      )
    }
    Crossfade(targetState = subhead, animationSpec = bloom(), label = "paywall-subhead") { text ->
      Text(
        text = text,
        style = DeepType.caption,
        color = Color.driftGrey,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth(),
      )
    }
    // Premium can't be sold over a subscription another store bills: the
    // acknowledgement says where the upgrade lives.
    AnimatedVisibility(
      visible = stage == PaywallStage.Member && isBilledElsewhere,
      enter = fadeIn(bloom()),
      exit = fadeOut(bloom()),
    ) {
      Text(
        text = stringResource(R.string.paywall_upgrade_other_store),
        style = DeepType.caption,
        color = Color.driftGrey,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth(),
      )
    }
  }
}

/**
 * The door's own line — iOS's `PaywallSource.subhead`. A locked item names
 * the plans that open it. Onboarding's depends on the plans: [onboardingSubhead].
 */
private val PaywallSource.subhead: Int
  get() = when (this) {
    PaywallSource.Settings -> R.string.paywall_subhead_settings
    is PaywallSource.LockedSound ->
      if (requiredTier == AccessTier.Supporter) R.string.paywall_subhead_locked_sound_supporter else R.string.paywall_subhead_locked_sound
    is PaywallSource.LockedPlant ->
      if (requiredTier == AccessTier.Supporter) R.string.paywall_subhead_locked_plant_supporter else R.string.paywall_subhead_locked_plant
    PaywallSource.Onboarding -> R.string.paywall_subhead_onboarding
  }

/**
 * The first-run invitation's line, promising only the trial this Google
 * account can actually take: the one both DEEP Premium plans share
 * ([PaywallPlans.sharedTrialDays] — Play lists only offers the account is
 * eligible for). Seven days reads exactly as iOS does; another length says
 * its own number; no shared trial — none at all, or the plans not loaded
 * yet — falls back to Settings' line, which promises nothing.
 */
@Composable
private fun onboardingSubhead(sharedTrialDays: Int?): String = when (sharedTrialDays) {
  null -> stringResource(R.string.paywall_subhead_settings)
  IOS_TRIAL_DAYS -> stringResource(R.string.paywall_subhead_onboarding)
  else -> pluralStringResource(R.plurals.paywall_subhead_onboarding_trial, sharedTrialDays, sharedTrialDays)
}

/** The trial iOS's onboarding line is written for, word for word. */
private const val IOS_TRIAL_DAYS = 7

/**
 * A restore that just landed here is what the member was waiting to be told;
 * the plan line takes over once the acknowledgement has been read. The line
 * follows the member's tier, which the store may not see (a membership only
 * the server knows). DEEP Supporter has one plan; a Premium plan the store
 * sees is read off the product id, in either shape (Play's `subscription:basePlan`).
 */
private fun memberSubhead(status: SubscriptionState, member: AccessTier, restore: PaywallRestorePhase): Int {
  if (restore == PaywallRestorePhase.Restored) return R.string.paywall_restored
  if (member == AccessTier.Supporter) return R.string.paywall_member_supporter
  val subscribed = (status as? SubscriptionState.Subscribed)?.takeIf { it.tier == AccessTier.Premium }
    ?: return R.string.paywall_member
  return when (DeepProduct.planOf(subscribed.productId)) {
    SubscriptionPlan.Period.Yearly -> R.string.paywall_member_yearly
    SubscriptionPlan.Period.Monthly -> R.string.paywall_member_monthly
    null -> R.string.paywall_member
  }
}

// MARK: - Benefits

/**
 * Constant across every door — what the membership includes doesn't depend on
 * where you were standing when you asked. Two lines, because two is what the
 * app actually unlocks today; a third would have to be invented.
 */
@Composable
private fun Benefits() {
  Column(
    Modifier
      .fillMaxWidth()
      .frostedCard(cornerRadius = Dp.card)
      .padding(vertical = BENEFIT_PADDING_VERTICAL, horizontal = BENEFIT_PADDING_HORIZONTAL),
    verticalArrangement = Arrangement.spacedBy(BENEFIT_SPACING),
  ) {
    CraftingChecklistRow(title = stringResource(R.string.paywall_benefit_sounds), isDone = true)
    CraftingChecklistRow(title = stringResource(R.string.paywall_benefit_plants), isDone = true)
  }
}

// MARK: - Plans

@Composable
private fun PlanBand(
  stage: PaywallStage,
  plans: List<SubscriptionPlan>,
  skeletonRows: Int,
  selectedPlan: SubscriptionPlan?,
  isPurchasing: Boolean,
  onSelect: (SubscriptionPlan) -> Unit,
  onRetry: () -> Unit,
) {
  AnimatedContent(
    targetState = stage,
    transitionSpec = { fadeIn(bloom()) togetherWith fadeOut(bloom()) },
    contentKey = { it },
    label = "paywall-plan-band",
  ) { current ->
    when (current) {
      PaywallStage.Loading -> PlanSkeleton(skeletonRows)
      PaywallStage.Unreachable -> UnreachableNote(onRetry)
      PaywallStage.Ready -> PlanList(plans, selectedPlan, isPurchasing, onSelect)
      PaywallStage.Member, PaywallStage.Welcoming -> Box(Modifier.fillMaxWidth())
    }
  }
}

@Composable
private fun PlanList(
  plans: List<SubscriptionPlan>,
  selectedPlan: SubscriptionPlan?,
  isPurchasing: Boolean,
  onSelect: (SubscriptionPlan) -> Unit,
) {
  val sharedTrialDays = PaywallPlans.sharedTrialDays(plans)
  val savings = PaywallPricing.yearlySavingsPercent(plans)

  Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(PLAN_SPACING)) {
    if (sharedTrialDays != null) {
      // Said once over the group, but only when it is true of the group.
      Text(
        text = pluralStringResource(R.plurals.paywall_days_free, sharedTrialDays, sharedTrialDays),
        style = DeepType.micro,
        color = Color.driftGrey,
      )
    }
    plans.forEach { plan ->
      PaywallPlanRow(
        plan = plan,
        isSelected = selectedPlan?.id == plan.id,
        // A choice is held still while a purchase is on its way.
        onClick = { if (!isPurchasing) onSelect(plan) },
        savingsPercent = if (plan.period == SubscriptionPlan.Period.Yearly) savings else null,
        // When the plans don't offer the same trial, the claim belongs to the
        // row that owns it — a banner over a plan with no trial is an offer
        // the store will not honour.
        showsTrialNote = sharedTrialDays == null,
      )
    }
  }
}

@Composable
private fun PlanSkeleton(rows: Int) {
  Column(
    Modifier.fillMaxWidth().skeletonBreath(),
    verticalArrangement = Arrangement.spacedBy(PLAN_SPACING),
  ) {
    SkeletonTextLine(width = SKELETON_LABEL_WIDTH)
    repeat(rows) {
      SkeletonBlock(Modifier.fillMaxWidth().height(SKELETON_ROW_HEIGHT), cornerRadius = Dp.card)
    }
  }
}

/** Google Play answered with nothing — a quiet line over DEEP's frosted retry chip. */
@Composable
private fun UnreachableNote(onRetry: () -> Unit) {
  Column(
    Modifier
      .fillMaxWidth()
      .padding(vertical = UNREACHABLE_PADDING_VERTICAL),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(UNREACHABLE_SPACING),
  ) {
    Text(
      text = stringResource(R.string.paywall_unreachable),
      style = DeepType.body,
      color = Color.driftGrey,
      textAlign = TextAlign.Center,
    )
    Box(
      Modifier
        .softPress()
        .frostedCard(cornerRadius = Dp.chip)
        .clickable(interactionSource = null, indication = null, role = Role.Button, onClick = onRetry)
        .padding(horizontal = RETRY_PADDING_HORIZONTAL, vertical = RETRY_PADDING_VERTICAL),
    ) {
      Text(stringResource(R.string.paywall_try_again), style = DeepType.bodyMedium, color = Color.deepPlum)
    }
  }
}

// MARK: - Action bar

@Composable
private fun ActionBar(
  stage: PaywallStage,
  purchase: PurchasePhase,
  selectedPlan: SubscriptionPlan?,
  onBuy: () -> Unit,
  onFinish: () -> Unit,
) {
  // Held through the note's fade-out, so the words don't vanish before it does.
  val noteRes = when (purchase) {
    PurchasePhase.Failed -> R.string.paywall_purchase_failed
    PurchasePhase.Pending -> R.string.paywall_purchase_pending
    else -> null
  }
  var shownNote by remember { mutableStateOf(noteRes) }
  if (noteRes != null) shownNote = noteRes

  Column(
    Modifier
      .fillMaxWidth()
      .navigationBarsPadding()
      .padding(horizontal = Dp.edge)
      .padding(top = BAR_PADDING_TOP, bottom = BAR_PADDING_BOTTOM + LocalMiniPlayerClearance.current),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(BAR_SPACING),
  ) {
    PrimaryAction(stage, purchase, selectedPlan, onBuy, onFinish)

    AnimatedVisibility(
      visible = noteRes != null,
      enter = fadeIn(exhale()),
      exit = fadeOut(exhale()),
      label = "paywall-note",
    ) {
      shownNote?.let {
        Text(
          text = stringResource(it),
          style = DeepType.caption,
          color = Color.driftGrey,
          textAlign = TextAlign.Center,
        )
      }
    }

    if (stage.isSelling) {
      Box(
        Modifier
          .heightIn(min = DECLINE_MIN_HEIGHT)
          .clickable(interactionSource = null, indication = null, role = Role.Button, onClick = onFinish),
        contentAlignment = Alignment.Center,
      ) {
        Text(stringResource(R.string.paywall_not_now), style = DeepType.caption, color = Color.driftGrey)
      }
    }
  }
}

@Composable
private fun PrimaryAction(
  stage: PaywallStage,
  purchase: PurchasePhase,
  selectedPlan: SubscriptionPlan?,
  onBuy: () -> Unit,
  onFinish: () -> Unit,
) {
  val trialDays = selectedPlan?.freeTrialDays
  when (stage) {
    // Not a dimmed button: a disabled CTA reads as something broken. A quiet
    // label holds the same ground until there is something to buy.
    PaywallStage.Loading -> QuietLabel(stringResource(R.string.paywall_one_moment), Color.driftGrey, DeepType.body)
    PaywallStage.Unreachable -> Unit
    // One title for the whole screen, whichever plan is chosen: a trial is
    // stated on its row and in the billing terms, never by swapping the
    // label. Busy shows on the button itself.
    PaywallStage.Ready -> RewardContinueButton(
      title = stringResource(R.string.paywall_subscribe),
      onClick = onBuy,
      isBusy = purchase is PurchasePhase.Purchasing,
      hint = stringResource(
        when {
          trialDays != null -> R.string.paywall_start_trial_hint
          selectedPlan?.tier == AccessTier.Supporter -> R.string.paywall_subscribe_supporter_hint
          else -> R.string.paywall_subscribe_hint
        },
      ),
    )
    // Only DEEP Premium opens everything; a Supporter's welcome holds the
    // same ground in silence, its subhead having said what opened.
    PaywallStage.Welcoming -> QuietLabel(
      if ((purchase as? PurchasePhase.Welcoming)?.tier == AccessTier.Supporter) "" else stringResource(R.string.paywall_everything_open),
      Color.deepPlum,
      DeepType.bodyMedium,
    )
    PaywallStage.Member -> Box(
      Modifier
        .fillMaxWidth()
        .heightIn(min = ACTION_MIN_HEIGHT)
        .softPress()
        .frostedCard(cornerRadius = Dp.chip)
        .clickable(interactionSource = null, indication = null, role = Role.Button, onClick = onFinish),
      contentAlignment = Alignment.Center,
    ) {
      Text(stringResource(R.string.paywall_done), style = DeepType.bodyMedium, color = Color.deepPlum)
    }
  }
}

@Composable
private fun QuietLabel(text: String, color: Color, style: TextStyle) {
  Box(Modifier.fillMaxWidth().heightIn(min = ACTION_MIN_HEIGHT), contentAlignment = Alignment.Center) {
    Text(text = text, style = style, color = color, textAlign = TextAlign.Center)
  }
}

// MARK: - Previews

@Composable
private fun PaywallPreview(
  store: SubscriptionStore,
  source: PaywallSource = PaywallSource.Settings,
  purchase: PurchasePhase = PurchasePhase.Idle,
) {
  DeepTheme {
    CompositionLocalProvider(
      LocalSubscriptionStore provides store,
      LocalPremiumAccess provides remember { FakePremiumAccess() },
    ) {
      PaywallScreen(source = source, onFinish = {}, initialPurchase = purchase)
    }
  }
}

@Preview(showBackground = true, name = "Paywall — plans loaded")
@Composable
private fun PaywallPlansPreview() = PaywallPreview(remember { MockSubscriptionStore.free })

@Preview(showBackground = true, name = "Paywall — only the year has a trial")
@Composable
private fun PaywallMixedTrialsPreview() = PaywallPreview(remember { MockSubscriptionStore.mixedTrials })

@Preview(showBackground = true, name = "Paywall — loading plans")
@Composable
private fun PaywallLoadingPreview() = PaywallPreview(remember { MockSubscriptionStore.loadingPlans })

@Preview(showBackground = true, name = "Paywall — store unreachable")
@Composable
private fun PaywallUnreachablePreview() = PaywallPreview(remember { MockSubscriptionStore.unreachable })

@Preview(showBackground = true, name = "Paywall — purchasing")
@Composable
private fun PaywallPurchasingPreview() =
  PaywallPreview(remember { MockSubscriptionStore.free }, purchase = PurchasePhase.Purchasing(DeepProduct.YEARLY))

@Preview(showBackground = true, name = "Paywall — purchase failed")
@Composable
private fun PaywallFailedPreview() = PaywallPreview(remember { MockSubscriptionStore.free }, purchase = PurchasePhase.Failed)

@Preview(showBackground = true, name = "Paywall — welcome beat")
@Composable
private fun PaywallWelcomePreview() =
  PaywallPreview(remember { MockSubscriptionStore.free }, purchase = PurchasePhase.Welcoming(AccessTier.Premium))

@Preview(showBackground = true, name = "Paywall — DEEP Supporter welcome beat")
@Composable
private fun PaywallSupporterWelcomePreview() =
  PaywallPreview(remember { MockSubscriptionStore.free }, purchase = PurchasePhase.Welcoming(AccessTier.Supporter))

@Preview(showBackground = true, name = "Paywall — already a member")
@Composable
private fun PaywallMemberPreview() = PaywallPreview(remember { MockSubscriptionStore.subscribed })

@Preview(showBackground = true, name = "Paywall — onboarding step")
@Composable
private fun PaywallOnboardingPreview() =
  PaywallPreview(remember { MockSubscriptionStore.free }, source = PaywallSource.Onboarding)

@Preview(showBackground = true, name = "Paywall — from a locked sound")
@Composable
private fun PaywallLockedSoundPreview() =
  PaywallPreview(remember { MockSubscriptionStore.free }, source = PaywallSource.LockedSound(AccessTier.Premium))

@Preview(showBackground = true, name = "Paywall — from a locked DEEP Supporter sound")
@Composable
private fun PaywallLockedSupporterSoundPreview() =
  PaywallPreview(remember { MockSubscriptionStore.free }, source = PaywallSource.LockedSound(AccessTier.Supporter))

@Preview(showBackground = true, name = "Paywall — from a locked DEEP Supporter plant, loading")
@Composable
private fun PaywallLockedSupporterPlantLoadingPreview() =
  PaywallPreview(remember { MockSubscriptionStore.loadingPlans }, source = PaywallSource.LockedPlant(AccessTier.Supporter))

@Preview(showBackground = true, name = "Paywall — DEEP Supporter member upgrading")
@Composable
private fun PaywallSupporterUpgradePreview() = PaywallPreview(remember { MockSubscriptionStore.supporter })

@Preview(showBackground = true, name = "Paywall — DEEP Supporter member at a Supporter item")
@Composable
private fun PaywallSupporterMemberPreview() =
  PaywallPreview(remember { MockSubscriptionStore.supporter }, source = PaywallSource.LockedSound(AccessTier.Supporter))

@Preview(showBackground = true, name = "Paywall — DEEP Supporter billed by the App Store, at Settings")
@Composable
private fun PaywallSupporterElsewherePreview() = PaywallPreview(remember { MockSubscriptionStore.supporterElsewhere })

@Preview(showBackground = true, name = "Paywall — large type", fontScale = 1.6f)
@Composable
private fun PaywallLargeTypePreview() = PaywallPreview(remember { MockSubscriptionStore.free })

@Preview(showBackground = true, name = "Paywall — Thai", locale = "th")
@Composable
private fun PaywallThaiPreview() = PaywallPreview(remember { MockSubscriptionStore.free })
