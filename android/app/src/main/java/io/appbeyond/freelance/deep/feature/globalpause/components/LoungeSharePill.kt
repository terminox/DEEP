package io.appbeyond.freelance.deep.feature.globalpause.components

import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import io.appbeyond.freelance.deep.BuildConfig
import io.appbeyond.freelance.deep.R
import io.appbeyond.freelance.deep.shared.components.AtmosphereBackground
import io.appbeyond.freelance.deep.theme.DeepTheme
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.chip
import io.appbeyond.freelance.deep.theme.deepPlum

/**
 * Shares the lounge's link through the system sheet. The [OnAirPill] recipe —
 * the same half-white capsule and micro label — with a share glyph where its
 * dot is.
 */
@Composable
fun LoungeSharePill(modifier: Modifier = Modifier) {
  val context = LocalContext.current
  val label = stringResource(R.string.pause_lounge_share)
  val spoken = stringResource(R.string.pause_lounge_share_a11y)
  val message = stringResource(R.string.pause_lounge_share_message)

  Row(
    modifier
      .clickable(
        interactionSource = remember { MutableInteractionSource() },
        indication = null,
        onClick = {
          val send = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, "$message\n${BuildConfig.LOUNGE_URL}")
          context.startActivity(Intent.createChooser(send, null))
        },
      )
      .clearAndSetSemantics {
        contentDescription = spoken
        role = Role.Button
      }
      .background(Color.White.copy(alpha = PILL_FILL_ALPHA), RoundedCornerShape(Dp.chip))
      .padding(horizontal = 9.dp, vertical = 5.dp),
    horizontalArrangement = Arrangement.spacedBy(4.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    Icon(
      imageVector = GlobalPauseIcons.Share,
      contentDescription = null,
      tint = Color.deepPlum,
      modifier = Modifier.size(11.dp),
    )
    Text(text = label, style = DeepType.micro, color = Color.deepPlum)
  }
}

private const val PILL_FILL_ALPHA = 0.5f

@Preview(showBackground = true, name = "Lounge share pill")
@Composable
private fun LoungeSharePillPreview() {
  DeepTheme {
    Box {
      AtmosphereBackground()
      LoungeSharePill(Modifier.padding(24.dp))
    }
  }
}
