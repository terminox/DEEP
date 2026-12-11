package io.appbeyond.freelance.deep.feature.deepsound.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import io.appbeyond.freelance.deep.feature.deepsound.SoundFixtures
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTeacher
import io.appbeyond.freelance.deep.shared.components.ArtworkImage
import io.appbeyond.freelance.deep.theme.DeepTheme
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.moonCream

// MARK: - Constants

/**
 * The two sizes a teacher's portrait is drawn at: [Row] in a collection's row
 * of teachers, [Hero] at the top of the teacher's own screen.
 */
enum class TeacherPortraitSize(val diameter: Dp) {
  Row(diameter = 64.dp),
  Hero(diameter = 128.dp),
}

// MARK: - Portrait

/**
 * A teacher's round portrait. Without a photo — none uploaded, still loading,
 * or failed — it is the teacher's initial, in the serif italic of the
 * wordmark, on [palette]'s gradient: the same stand-in [ArtworkImage] paints
 * for artwork. A photo that lands covers it.
 *
 * Purely visual: the caller names the teacher beside it, so it carries no
 * content description of its own.
 *
 * @param palette the artwork palette behind the initial — the collection's,
 *   so a teacher without a photo belongs to the collection they're shown in.
 */
@Composable
fun TeacherPortrait(
  teacher: SoundTeacher,
  size: TeacherPortraitSize,
  modifier: Modifier = Modifier,
  palette: String? = null,
) {
  Box(
    modifier
      .size(size.diameter)
      .clip(CircleShape),
    contentAlignment = Alignment.Center,
  ) {
    ArtworkImage(url = null, palette = palette, modifier = Modifier.fillMaxSize())
    Text(text = teacher.initial, style = DeepType.wordmark, color = Color.moonCream)
    if (teacher.imageUrl != null) {
      AsyncImage(
        model = teacher.imageUrl,
        contentDescription = null,
        contentScale = ContentScale.Crop,
        modifier = Modifier.fillMaxSize(),
      )
    }
  }
}

// MARK: - Preview

@Preview(showBackground = true, name = "Teacher portraits")
@Composable
private fun TeacherPortraitPreview() {
  DeepTheme {
    Row(
      Modifier.padding(Dp.edge),
      horizontalArrangement = Arrangement.spacedBy(16.dp),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      TeacherPortrait(SoundFixtures.teacherMichael, TeacherPortraitSize.Row, palette = "dawn")
      TeacherPortrait(SoundFixtures.teacherNick, TeacherPortraitSize.Row, palette = "tide")
      TeacherPortrait(SoundFixtures.teacherNick, TeacherPortraitSize.Hero, palette = "dusk")
    }
  }
}
