package io.appbeyond.freelance.deep.feature.onboarding.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.autofill.ContentType
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.appbeyond.freelance.deep.R
import io.appbeyond.freelance.deep.feature.onboarding.components.AuthField
import io.appbeyond.freelance.deep.feature.onboarding.components.OnboardingGlyphs
import io.appbeyond.freelance.deep.feature.onboarding.components.OnboardingPreviewBackdrop
import io.appbeyond.freelance.deep.feature.onboarding.components.OnboardingPrimaryButton
import io.appbeyond.freelance.deep.feature.onboarding.components.SelectionMark
import io.appbeyond.freelance.deep.feature.onboarding.components.onboardingContentDrift
import io.appbeyond.freelance.deep.feature.onboarding.store.AccountStore
import io.appbeyond.freelance.deep.feature.onboarding.store.MockAccountStore
import io.appbeyond.freelance.deep.feature.onboarding.store.MockOnboardingProgressStore
import io.appbeyond.freelance.deep.feature.onboarding.store.MockOnboardingRemote
import io.appbeyond.freelance.deep.feature.onboarding.store.OnboardingProgressStore
import io.appbeyond.freelance.deep.feature.onboarding.store.OnboardingRemote
import io.appbeyond.freelance.deep.onboarding.model.OnboardingRoute
import io.appbeyond.freelance.deep.onboarding.model.SignUpValidation
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.exhale
import io.appbeyond.freelance.deep.theme.rhythm
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private val HEADER_SPACING = 6.dp
private val HEADER_TOP = 8.dp
private val FIELD_SPACING = 14.dp
private val RULE_SPACING = 8.dp
private val RULE_INSET = 18.dp
private val RULE_MARK_SIZE = 14.dp
private const val RULE_RING_ALPHA = 1f
private const val CODE_LENGTH = 6
private const val RESEND_COOLDOWN_SECONDS = 60

/**
 * Takes the code emailed by [ForgotPasswordScreen] and a new password. Success
 * signs the member in exactly as [LogInScreen] does — see [signInAndResume].
 *
 * The screen arrives having just sent a code, so the resend cooldown starts on
 * entry. The submit button's title never changes; it only enables once the code
 * is six digits and the password long enough.
 *
 * While the reset is in flight, back is held and the coordinator's chrome
 * hidden — see [AuthRequestGuard].
 */
@Composable
fun ResetPasswordScreen(
  email: String,
  accountStore: AccountStore,
  onboardingStore: OnboardingProgressStore,
  remote: OnboardingRemote,
  onAdvance: (OnboardingRoute) -> Unit,
  modifier: Modifier = Modifier,
  onSubmittingChange: (Boolean) -> Unit = {},
) {
  var code by rememberSaveable { mutableStateOf("") }
  var password by remember { mutableStateOf("") }
  var errorMessage by remember { mutableStateOf<String?>(null) }
  var isSubmitting by remember { mutableStateOf(false) }
  var isResending by remember { mutableStateOf(false) }
  var didResend by remember { mutableStateOf(false) }
  var sendCount by remember { mutableIntStateOf(1) }
  var secondsLeft by remember { mutableIntStateOf(RESEND_COOLDOWN_SECONDS) }

  val scope = rememberCoroutineScope()
  val focusManager = LocalFocusManager.current
  val breatheLine = stringResource(R.string.onboarding_log_in_breathe)
  val fallback = stringResource(R.string.onboarding_reset_failed)
  val errorCopy = passwordResetErrorMessages()

  val passwordLongEnough = password.length >= SignUpValidation.MIN_PASSWORD_LENGTH
  val canSubmit = code.length == CODE_LENGTH && passwordLongEnough && !isSubmitting
  val canResend = secondsLeft == 0 && !isResending && !isSubmitting

  LaunchedEffect(sendCount) {
    secondsLeft = RESEND_COOLDOWN_SECONDS
    while (secondsLeft > 0) {
      delay(1_000)
      secondsLeft -= 1
    }
  }

  fun submit() {
    if (!canSubmit) return
    focusManager.clearFocus()
    isSubmitting = true
    errorMessage = null
    scope.launch {
      try {
        val staysHeld = signInAndResume(onboardingStore, remote, onAdvance) {
          accountStore.resetPassword(email = email, code = code, newPassword = password)
        }
        // A completed profile opens the root gate; keep the beat up for the hand-off.
        if (staysHeld) return@launch
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        errorMessage = e.displayMessage(fallback, errorCopy)
      }
      isSubmitting = false
    }
  }

  fun resend() {
    if (!canResend) return
    isResending = true
    errorMessage = null
    scope.launch {
      try {
        accountStore.requestPasswordReset(email)
        didResend = true
        sendCount += 1
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        errorMessage = e.displayMessage(fallback, errorCopy)
      }
      isResending = false
    }
  }

  AuthRequestGuard(submitting = isSubmitting, onSubmittingChange = onSubmittingChange)

  Box(modifier.fillMaxSize()) {
    Column(
      modifier = Modifier
        .fillMaxSize()
        .safeDrawingPadding()
        .padding(horizontal = Dp.edge)
        .padding(bottom = Dp.rhythm),
      verticalArrangement = Arrangement.spacedBy(Dp.rhythm),
    ) {
      Column(
        modifier = Modifier
          .weight(1f)
          .verticalScroll(rememberScrollState())
          .onboardingContentDrift(),
        verticalArrangement = Arrangement.spacedBy(Dp.rhythm),
      ) {
        Column(
          modifier = Modifier.padding(top = HEADER_TOP),
          verticalArrangement = Arrangement.spacedBy(HEADER_SPACING),
        ) {
          Text(
            text = stringResource(R.string.onboarding_reset_title),
            style = DeepType.displayTitle,
            color = Color.deepPlum,
          )
          Text(
            text = stringResource(R.string.onboarding_reset_subtitle, email),
            style = DeepType.caption,
            color = Color.driftGrey,
          )
        }

        Column(verticalArrangement = Arrangement.spacedBy(FIELD_SPACING)) {
          AuthField(
            value = code,
            onValueChange = {
              val digits = it.filter(Char::isDigit).take(CODE_LENGTH)
              // A new code clears the old one's error.
              if (digits != code) errorMessage = null
              code = digits
            },
            placeholder = stringResource(R.string.onboarding_reset_field_code),
            icon = OnboardingGlyphs.Number,
            keyboardType = KeyboardType.Number,
            contentType = ContentType.SmsOtpCode,
          )
          AuthField(
            value = password,
            onValueChange = { password = it },
            placeholder = stringResource(R.string.onboarding_reset_field_password),
            icon = OnboardingGlyphs.Lock,
            isSecure = true,
            imeAction = ImeAction.Go,
            onImeAction = ::submit,
            contentType = ContentType.NewPassword,
          )

          Row(
            modifier = Modifier
              .fillMaxWidth()
              .padding(start = RULE_INSET),
            horizontalArrangement = Arrangement.spacedBy(RULE_SPACING),
            verticalAlignment = Alignment.CenterVertically,
          ) {
            SelectionMark(isSelected = passwordLongEnough, hollowAlpha = RULE_RING_ALPHA, size = RULE_MARK_SIZE)
            Text(
              text = stringResource(R.string.onboarding_password_rule),
              style = DeepType.caption,
              color = Color.driftGrey,
            )
          }

          AuthTextLink(
            text = if (secondsLeft > 0) {
              stringResource(R.string.onboarding_reset_resend_in, secondsLeft)
            } else {
              stringResource(R.string.onboarding_reset_resend)
            },
            onClick = ::resend,
            enabled = canResend,
          )
        }

        AnimatedVisibility(visible = didResend && errorMessage == null, enter = fadeIn(exhale()), exit = fadeOut(exhale())) {
          Text(
            text = stringResource(R.string.onboarding_reset_resent),
            style = DeepType.caption,
            color = Color.driftGrey,
            modifier = Modifier.fillMaxWidth(),
          )
        }

        AnimatedVisibility(visible = errorMessage != null, enter = fadeIn(exhale()), exit = fadeOut(exhale())) {
          Text(
            text = errorMessage.orEmpty(),
            style = DeepType.caption,
            color = Color.deepPlum,
            modifier = Modifier.fillMaxWidth(),
          )
        }
      }

      OnboardingPrimaryButton(
        title = stringResource(R.string.onboarding_reset_cta),
        enabled = canSubmit,
        onClick = ::submit,
      )
    }

    AuthBreatheOverlay(visible = isSubmitting, line = breatheLine)
  }
}

@Preview(showBackground = true, name = "Reset password")
@Composable
private fun ResetPasswordScreenPreview() {
  OnboardingPreviewBackdrop {
    ResetPasswordScreen(
      email = "alex@deep.app",
      accountStore = MockAccountStore.signedOut,
      onboardingStore = MockOnboardingProgressStore.fresh,
      remote = MockOnboardingRemote(),
      onAdvance = {},
    )
  }
}
