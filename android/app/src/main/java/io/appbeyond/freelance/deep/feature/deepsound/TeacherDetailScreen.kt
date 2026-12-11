package io.appbeyond.freelance.deep.feature.deepsound

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import io.appbeyond.freelance.deep.feature.deepsound.components.TeacherPortrait
import io.appbeyond.freelance.deep.feature.deepsound.components.TeacherPortraitSize
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundCollection
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundQueueEntry
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTeacher
import io.appbeyond.freelance.deep.feature.deepsound.player.MockSoundPlayer
import io.appbeyond.freelance.deep.feature.deepsound.player.SoundPlaying
import io.appbeyond.freelance.deep.feature.deepsound.store.MockSoundLibrary
import io.appbeyond.freelance.deep.feature.deepsound.store.SoundLibrary
import io.appbeyond.freelance.deep.feature.playlist.store.MockPlaylistStore
import io.appbeyond.freelance.deep.feature.playlist.store.PlaylistStore
import io.appbeyond.freelance.deep.feature.premium.LocalPremiumAccess
import io.appbeyond.freelance.deep.feature.premium.model.AccessTier
import io.appbeyond.freelance.deep.feature.premium.rememberMemberTier
import io.appbeyond.freelance.deep.feature.premium.store.FakePremiumAccess
import io.appbeyond.freelance.deep.theme.DeepTheme
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.lavenderMist
import io.appbeyond.freelance.deep.theme.rhythm
import kotlinx.coroutines.launch

// MARK: - Screen

/**
 * One teacher's sessions within one collection: their portrait in a soft
 * halo, their name and bio, Play / Shuffle, and only their tracks — pushed
 * from a portrait in the collection's teacher row.
 *
 * Everything below the header is the collection screen's own
 * ([SoundDetailScaffold], [PlayShuffleActions], [trackRows]): the same
 * DEEP Premium gate over a run of just this teacher's tracks, so Play and
 * Shuffle never carry on into another teacher's, and a locked session opens
 * the invitation ([onOpenPaywall]). The collection is kept as fresh as the
 * collection screen keeps it ([rememberFreshCollection]), and the teacher is
 * re-read from it, so an edited name or bio follows a re-fetch.
 *
 * @param collection the collection the teacher was opened from.
 * @param teacher the teacher whose sessions this lists.
 * @param library where the collection is fetched again after a premium change.
 * @param player the shared player — the same one the shell's mini player reads.
 * @param playlistStore where a long-pressed track is saved or removed.
 * @param onBack pops back to the collection.
 * @param onOpenPaywall opens the DEEP Premium invitation for a locked session.
 */
@Composable
fun TeacherDetailScreen(
  collection: SoundCollection,
  teacher: SoundTeacher,
  library: SoundLibrary,
  player: SoundPlaying,
  playlistStore: PlaylistStore,
  onBack: () -> Unit,
  modifier: Modifier = Modifier,
  onOpenPaywall: (AccessTier) -> Unit = {},
) {
  val playback by player.playback.collectAsStateWithLifecycle()
  val scope = rememberCoroutineScope()
  val member = rememberMemberTier()

  val current = rememberFreshCollection(collection, library)
  val shown = current.teachers.firstOrNull { it.id == teacher.id } ?: teacher
  val tracks = remember(current, shown.id) { current.tracksBy(shown) }
  val run = rememberTrackRun(remember(tracks, current) { tracks.map { SoundQueueEntry(it, current) } }, member, player, onOpenPaywall)
  val savedIds = rememberSavedTrackIds(playlistStore, tracks)

  SoundDetailScaffold(title = shown.name, onBack = onBack, modifier = modifier) {
    item(key = "header") { TeacherHeader(shown, palette = current.palette) }

    item(key = "actions") { PlayShuffleActions(run) }

    item(key = "tracks-gap") { Spacer(Modifier.height(Dp.rhythm)) }

    trackRows(
      run = run,
      playback = playback,
      member = member,
      savedIds = savedIds,
      onToggleSaved = { entry -> scope.launch { playlistStore.toggle(entry.track, entry.collection) } },
    )
  }
}

// MARK: - Header

/**
 * The portrait glowing softly in lavender — the collection artwork's own lift,
 * centred so it reads as a halo — then the name and, when there is one, the bio.
 */
@Composable
private fun TeacherHeader(teacher: SoundTeacher, palette: String?) {
  Column(
    Modifier
      .fillMaxWidth()
      .padding(horizontal = Dp.edge),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(HEADER_SPACING),
  ) {
    TeacherPortrait(
      teacher = teacher,
      size = TeacherPortraitSize.Hero,
      palette = palette,
      modifier = Modifier.dropShadow(
        shape = CircleShape,
        shadow = Shadow(
          radius = ARTWORK_SHADOW_RADIUS,
          color = Color.lavenderMist.copy(alpha = ARTWORK_SHADOW_ALPHA),
        ),
      ),
    )

    Column(
      horizontalAlignment = Alignment.CenterHorizontally,
      verticalArrangement = Arrangement.spacedBy(TITLE_BLOCK_SPACING),
    ) {
      Text(
        teacher.name,
        style = DeepType.displayTitle,
        color = Color.deepPlum,
        textAlign = TextAlign.Center,
      )
      teacher.bio?.takeIf { it.isNotBlank() }?.let { bio ->
        Text(
          bio,
          style = DeepType.body,
          color = Color.driftGrey,
          textAlign = TextAlign.Center,
        )
      }
    }
  }
}

// MARK: - Previews

@Preview(showBackground = true, name = "Teacher — with bio, one session locked")
@Composable
private fun TeacherDetailPreview() {
  DeepTheme {
    CompositionLocalProvider(LocalPremiumAccess provides FakePremiumAccess()) {
      TeacherDetailScreen(
        collection = SoundFixtures.rootsOfAttention,
        teacher = SoundFixtures.teacherMichael,
        library = remember { MockSoundLibrary.loaded },
        player = remember { MockSoundPlayer.idle() },
        playlistStore = remember { MockPlaylistStore.empty },
        onBack = {},
      )
    }
  }
}

@Preview(showBackground = true, name = "Teacher — no portrait, no bio")
@Composable
private fun TeacherDetailNoBioPreview() {
  DeepTheme {
    TeacherDetailScreen(
      collection = SoundFixtures.rootsOfAttention,
      teacher = SoundFixtures.teacherNick,
      library = remember { MockSoundLibrary.loaded },
      player = remember { MockSoundPlayer.idle() },
      playlistStore = remember { MockPlaylistStore.empty },
      onBack = {},
    )
  }
}
