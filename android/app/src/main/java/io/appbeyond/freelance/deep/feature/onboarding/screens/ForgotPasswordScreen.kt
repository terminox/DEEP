package io.appbeyond.freelance.deep.feature.onboarding.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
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
import io.appbeyond.freelance.deep.feature.onboarding.components.onboardingContentDrift
import io.appbeyond.freelance.deep.feature.onboarding.store.AccountStore
import io.appbeyond.freelance.deep.feature.onboarding.store.MockAccountStore
import io.appbeyond.freelance.deep.onboarding.model.OnboardingRoute
import io.appbeyond.freelance.deep.onboarding.model.SignUpValidation
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.exhale
import io.appbeyond.freelance.deep.theme.rhythm
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

private val HEADER_SPACING = 6.dp
private val HEADER_TOP = 8.dp

/**
 * Asks for the email a reset code goes to. The server answers ok whether or not
 * an account uses it, so success always moves on to [ResetPasswordScreen]. The
 * field starts with whatever the log-in form held.
 *
 * While the request is in flight, back is held and the coordinator's chrome
 * hidden — see [AuthRequestGuard].
 */
@Composable
fun ForgotPasswordScreen(
  email: String,
  accountStore: AccountStore,
  onAdvance: (OnboardingRoute) -> Unit,
  modifier: Modifier = Modifier,
  onSubmittingChange: (Boolean) -> Unit = {},
) {
  var field by rememberSaveable { mutableStateOf(email) }
  var errorMessage by remember { mutableStateOf<String?>(null) }
  var isSubmitting by remember { mutableStateOf(false) }

  val scope = rememberCoroutineScope()
  val focusManager = LocalFocusManager.current
  val breatheLine = stringResource(R.string.onboarding_forgot_breathe)
  val fallback = stringResource(R.string.onboarding_reset_failed)
  val errorCopy = passwordResetErrorMessages()

  val canSubmit = SignUpValidation.looksLikeEmail(field.trim()) && !isSubmitting

  fun submit() {
    if (!canSubmit) return
    focusManager.clearFocus()
    isSubmitting = true
    errorMessage = null
    scope.launch {
      try {
        heldForBreatheFloor { accountStore.requestPasswordReset(field.trim()) }
        onAdvance(OnboardingRoute.ResetPassword(field.trim()))
      } catch (e: CancellationException) {
        throw e
      } catch (e: Exception) {
        errorMessage = e.displayMessage(fallback, errorCopy)
      }
      isSubmitting = false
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
            text = stringResource(R.string.onboarding_forgot_title),
            style = DeepType.displayTitle,
            color = Color.deepPlum,
          )
          Text(
            text = stringResource(R.string.onboarding_forgot_subtitle),
            style = DeepType.caption,
            color = Color.driftGrey,
          )
        }

        AuthField(
          value = field,
          onValueChange = { field = it },
          placeholder = stringResource(R.string.onboarding_field_email),
          icon = OnboardingGlyphs.Envelope,
          keyboardType = KeyboardType.Email,
          imeAction = ImeAction.Go,
          onImeAction = ::submit,
          contentType = ContentType.EmailAddress,
        )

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
        title = stringResource(R.string.onboarding_forgot_send),
        enabled = canSubmit,
        onClick = ::submit,
      )
    }

    AuthBreatheOverlay(visible = isSubmitting, line = breatheLine)
  }
}

@Preview(showBackground = true, name = "Forgot password")
@Composable
private fun ForgotPasswordScreenPreview() {
  OnboardingPreviewBackdrop {
    ForgotPasswordScreen(
      email = "alex@deep.app",
      accountStore = MockAccountStore.signedOut,
      onAdvance = {},
    )
  }
}
