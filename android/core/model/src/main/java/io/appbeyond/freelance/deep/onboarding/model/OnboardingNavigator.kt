package io.appbeyond.freelance.deep.onboarding.model

/** Ported from `OnboardingRoute.swift`. */
sealed interface OnboardingRoute {
  data class Quiz(val index: Int) : OnboardingRoute
  data object MindTree : OnboardingRoute
  data object CreateAccount : OnboardingRoute
  data object SignUp : OnboardingRoute
  data object LogIn : OnboardingRoute

  /** Asks for the email a reset code goes to; [email] carries what the log-in form held. */
  data class ForgotPassword(val email: String) : OnboardingRoute

  /** Takes the emailed code and a new password, then signs the member in. */
  data class ResetPassword(val email: String) : OnboardingRoute

  /**
   * The DEEP Premium invitation, offered once the account exists and there is
   * something to attach a membership to — when the server's remote config turns
   * it on (see [OnboardingNavigator.afterSignUp]). Skippable — buying and
   * declining both go on to crafting — and skipped entirely by a returning
   * member logging in.
   */
  data object Premium : OnboardingRoute
  data object CraftingSpace : OnboardingRoute
}

enum class NavDirection { Forward, Backward }

/**
 * The coordinator's whole navigation state. An empty [stack] is the welcome screen.
 * [pending] holds a Quiz route requested before the config loaded; it is replayed by
 * [OnboardingNavigator.configLoaded].
 */
data class OnboardingNav(
  val stack: List<OnboardingRoute> = emptyList(),
  val pending: OnboardingRoute? = null,
  val direction: NavDirection = NavDirection.Forward,
) {
  val current: OnboardingRoute? get() = stack.lastOrNull()
}

/**
 * Pure reducer ported from `OnboardingCoordinatorView.advance(to:)` / `goBack()`, with
 * the week-2 loop fix described on [advance].
 */
object OnboardingNavigator {

  /**
   * Where a fresh account goes once it exists: the DEEP Premium invitation,
   * then crafting — only when the server's remote config turns the step on
   * ([showsPaywall], set in the admin "Remote config" and published) and this
   * build has a store to buy from. Off by default: otherwise straight to crafting.
   *
   * Decided (product, 2026-10-31): staging, pilot and prod carry no RevenueCat
   * key until a Play Store app exists, and an invitation that can only say
   * "we couldn't reach Google Play" is a broken first impression for every
   * sign-up. So without a store the step is skipped straight to crafting.
   * (Settings hides its Upgrade row by the same rule; a locked sound or plant
   * still opens the invitation, which shows its honest unreachable state.)
   */
  fun afterSignUp(storeAvailable: Boolean, showsPaywall: Boolean): OnboardingRoute =
    if (storeAvailable && showsPaywall) OnboardingRoute.Premium else OnboardingRoute.CraftingSpace

  /**
   * Rules, checked in order:
   *  - [to] is a Quiz route and ![configLoaded] → store as [OnboardingNav.pending], stack unchanged.
   *  - [to] is already the top of the stack → unchanged.
   *  - [to] is CreateAccount and [signedIn] → push CraftingSpace instead (the week-2 loop
   *    fix: a signed-in member finishing the quiz never meets the account gate again).
   *  - [to] is Quiz and the current top is LogIn or ResetPassword → stack REPLACED with `[to]`,
   *    so back from the first question returns to welcome rather than a stale login or reset form.
   *  - otherwise: push [to].
   * Every branch but the first sets [OnboardingNav.direction] to Forward.
   */
  fun advance(nav: OnboardingNav, to: OnboardingRoute, configLoaded: Boolean, signedIn: Boolean): OnboardingNav {
    if (to is OnboardingRoute.Quiz && !configLoaded) {
      return nav.copy(pending = to)
    }
    if (to == nav.current) {
      return nav
    }
    if (to == OnboardingRoute.CreateAccount && signedIn) {
      return nav.copy(stack = nav.stack + OnboardingRoute.CraftingSpace, direction = NavDirection.Forward)
    }
    if (to is OnboardingRoute.Quiz && (nav.current == OnboardingRoute.LogIn || nav.current is OnboardingRoute.ResetPassword)) {
      return nav.copy(stack = listOf(to), direction = NavDirection.Forward)
    }
    return nav.copy(stack = nav.stack + to, direction = NavDirection.Forward)
  }

  /**
   * A no-op on the welcome screen (empty stack), on CraftingSpace — its
   * crafting can't be backed out of — and on Premium, which sits past a
   * created account: stepping back to the sign-up form would offer to make an
   * account that already exists.
   */
  fun back(nav: OnboardingNav): OnboardingNav {
    if (!canGoBack(nav)) {
      return nav
    }
    return nav.copy(stack = nav.stack.dropLast(1), direction = NavDirection.Backward)
  }

  /** Replays [OnboardingNav.pending] through [advance] with the same rules, then clears it. A no-op when nothing is pending. */
  fun configLoaded(nav: OnboardingNav, signedIn: Boolean): OnboardingNav {
    val pending = nav.pending ?: return nav
    return advance(nav.copy(pending = null), pending, configLoaded = true, signedIn = signedIn)
  }

  /** Chrome (back button + progress row) shows exactly where [back] can step back. */
  fun showsChrome(nav: OnboardingNav): Boolean = canGoBack(nav)

  private fun canGoBack(nav: OnboardingNav): Boolean =
    nav.stack.isNotEmpty() &&
      nav.current != OnboardingRoute.CraftingSpace &&
      nav.current != OnboardingRoute.Premium
}

// MARK: - Progress [OnboardingCoordinatorView progress]

/** fraction in 0..1, and step/total for the "%d of %d" label. */
data class OnboardingProgress(val step: Int, val total: Int) {
  val fraction: Float get() = if (total == 0) 0f else step.toFloat() / total
}

/**
 * total = questionCount + 1. Quiz(i) → step i+1; MindTree → step total.
 * Any other route (or welcome) → null (no progress shown).
 */
fun onboardingProgress(route: OnboardingRoute?, questionCount: Int): OnboardingProgress? {
  val total = questionCount + 1
  return when (route) {
    is OnboardingRoute.Quiz -> OnboardingProgress(step = route.index + 1, total = total)
    OnboardingRoute.MindTree -> OnboardingProgress(step = total, total = total)
    else -> null
  }
}

// MARK: - Config retry [OnboardingCoordinatorView ConfigLoad]

/** Delays before each attempt at `GET /onboarding/config`: 0, 1 s, 3 s; then failed. */
val ConfigRetryDelaysMillis: List<Long> = listOf(0L, 1_000L, 3_000L)
