package io.appbeyond.freelance.deep.feature.onboarding.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import io.appbeyond.freelance.deep.R
import io.appbeyond.freelance.deep.feature.onboarding.components.OnboardingPreviewBackdrop
import io.appbeyond.freelance.deep.feature.onboarding.store.OnboardingProfile
import io.appbeyond.freelance.deep.feature.onboarding.store.OnboardingProgressStore
import io.appbeyond.freelance.deep.feature.onboarding.store.OnboardingRemote
import io.appbeyond.freelance.deep.onboarding.model.OnboardingRoute
import io.appbeyond.freelance.deep.networking.DeepApiException
import io.appbeyond.freelance.deep.shared.components.BreatheLoadingView
import io.appbeyond.freelance.deep.theme.BREATHE_FLOOR_MILLIS
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.exhale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay

/**
 * Runs [block] while holding the breathing beat for at least
 * [BREATHE_FLOOR_MILLIS], however fast the network answers — a flash of it
 * reads as a glitch, not a breath. The floor is awaited on failure too, so an
 * error never snaps in under a beat that has only just appeared.
 *
 * The twin of iOS's `async let floor = Task.sleep(for: .breatheFloor)` in
 * `SignUpView` / `LogInView`. Cancellation passes straight through.
 */
internal suspend fun <T> heldForBreatheFloor(block: suspend () -> T): T = coroutineScope {
  val floor = async { delay(BREATHE_FLOOR_MILLIS) }
  val outcome = try {
    Result.success(block())
  } catch (e: CancellationException) {
    throw e
  } catch (e: Exception) {
    Result.failure(e)
  }
  floor.await()
  outcome.getOrThrow()
}

/**
 * The copy to show for a failure: [byCode]'s localized sentence when the server's
 * error code has one, else the server's own sentence, else [fallback].
 */
internal fun Throwable.displayMessage(fallback: String, byCode: Map<String, String> = emptyMap()): String {
  val api = this as? DeepApiException ?: return fallback
  return (api as? DeepApiException.Http)?.code?.let(byCode::get) ?: api.message
}

/** Localized copy for the password-reset error codes, for [displayMessage]'s `byCode`. */
@Composable
internal fun passwordResetErrorMessages(): Map<String, String> {
  val unavailable = stringResource(R.string.onboarding_reset_email_unavailable)
  return mapOf(
    "invalid_reset_code" to stringResource(R.string.onboarding_reset_code_invalid),
    "rate_limited" to stringResource(R.string.onboarding_reset_rate_limited),
    "not_configured" to unavailable,
    "mail_failed" to unavailable,
  )
}

/**
 * Everything after the account exists, shared by log-in and password reset: runs
 * [signIn] under the breathe floor, reads the member's onboarding profile and
 * hydrates the local store, then resumes at the first question when onboarding
 * isn't complete.
 *
 * Clears a stale completion flag *before* [signIn], since the account publishes
 * before it returns and a stale `completed = true` would flip the root to Main
 * on that emission. When the profile can't be read, the local answers are
 * re-hydrated as not-complete.
 *
 * Returns true when the profile is complete: the root gate opens on its own, so
 * the caller leaves the breathing beat up. Throws whatever [signIn] throws.
 */
internal suspend fun signInAndResume(
  onboardingStore: OnboardingProgressStore,
  remote: OnboardingRemote,
  onAdvance: (OnboardingRoute) -> Unit,
  signIn: suspend () -> Unit,
): Boolean {
  val profile: OnboardingProfile? = heldForBreatheFloor {
    val local = onboardingStore.state.value
    if (local.hasCompletedOnboarding) {
      onboardingStore.hydrate(local.quizAnswers, local.mindTree, completed = false)
    }
    signIn()
    try {
      remote.fetchProfile()
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      null
    }
  }

  if (profile?.completed == true) {
    onboardingStore.hydrate(profile.quizAnswers, profile.mindTree, completed = true)
    return true
  }

  val answers = profile?.quizAnswers ?: onboardingStore.state.value.quizAnswers
  val tree = if (profile != null) profile.mindTree else onboardingStore.state.value.mindTree
  onboardingStore.hydrate(answers, tree, completed = false)
  onAdvance(OnboardingRoute.Quiz(0))
  return false
}

/** A quiet underlined caption link, 44dp tall to touch; greyed while [enabled] is false. */
@Composable
internal fun AuthTextLink(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
  Box(
    modifier = modifier
      .defaultMinSize(minHeight = LINK_MIN_HEIGHT)
      .clickable(enabled = enabled, role = Role.Button, interactionSource = null, indication = null, onClick = onClick),
    contentAlignment = Alignment.Center,
  ) {
    Text(
      text = text,
      // Underlined only while it can be tapped, as on iOS.
      style = if (enabled) DeepType.caption.copy(textDecoration = TextDecoration.Underline) else DeepType.caption,
      color = if (enabled) Color.deepPlum else Color.driftGrey,
    )
  }
}

private val LINK_MIN_HEIGHT = 44.dp

/**
 * The full-screen breathing beat an auth screen raises while it talks to the
 * server. Opaque (it draws its own backdrop, as on iOS) and it swallows every
 * touch, so the form beneath can't be edited or resubmitted mid-request.
 */
@Composable
internal fun AuthBreatheOverlay(visible: Boolean, line: String, modifier: Modifier = Modifier) {
  AnimatedVisibility(
    visible = visible,
    enter = fadeIn(exhale()),
    exit = fadeOut(exhale()),
    modifier = modifier,
  ) {
    BreatheLoadingView(
      line = line,
      modifier = Modifier
        .fillMaxSize()
        .pointerInput(Unit) {
          awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() }
        },
    )
  }
}

/**
 * Holds an auth screen in place while its request is in flight. The breathe
 * overlay only swallows touches; system and predictive back would still pop
 * the screen, disposing its scope and cancelling the request — possibly after
 * the server already created the account (a retry then meets `email_taken`)
 * or after it was adopted (sending a signed-in member back to the gate).
 *
 * So while [submitting] this consumes back outright. It is composed inside
 * the routed screen, after the coordinator's own handlers, and the
 * most-recently-registered enabled handler wins, so it pre-empts the
 * coordinator's pop. It also reports [submitting] to the coordinator through
 * [onSubmittingChange], which hides the floating chrome — its back button
 * sits above this screen's overlay — and resets to false if the screen leaves.
 */
@Composable
internal fun AuthRequestGuard(submitting: Boolean, onSubmittingChange: (Boolean) -> Unit) {
  BackHandler(enabled = submitting) {}
  val report by rememberUpdatedState(onSubmittingChange)
  SideEffect { report(submitting) }
  DisposableEffect(Unit) {
    onDispose { report(false) }
  }
}

@Preview(showBackground = true, name = "Auth breathe overlay")
@Composable
private fun AuthBreatheOverlayPreview() {
  OnboardingPreviewBackdrop {
    Text("Form beneath", style = DeepType.body, color = Color.deepPlum)
    AuthBreatheOverlay(visible = true, line = "Take a deep breath.\nWe're signing you in.")
  }
}
