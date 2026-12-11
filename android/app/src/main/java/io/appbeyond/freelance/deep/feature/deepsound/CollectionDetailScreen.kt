package io.appbeyond.freelance.deep.feature.deepsound

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.dropShadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.shadow.Shadow
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import io.appbeyond.freelance.deep.R
import io.appbeyond.freelance.deep.feature.deepsound.components.TeacherPortrait
import io.appbeyond.freelance.deep.feature.deepsound.components.TeacherPortraitSize
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundCollection
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTeacher
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTime
import io.appbeyond.freelance.deep.feature.deepsound.player.MockSoundPlayer
import io.appbeyond.freelance.deep.feature.deepsound.player.SoundPlaying
import io.appbeyond.freelance.deep.feature.deepsound.store.MockSoundLibrary
import io.appbeyond.freelance.deep.feature.deepsound.store.SoundLibrary
import io.appbeyond.freelance.deep.feature.playlist.store.MockPlaylistStore
import io.appbeyond.freelance.deep.feature.playlist.store.PlaylistStore
import io.appbeyond.freelance.deep.feature.premium.LocalPremiumAccess
import io.appbeyond.freelance.deep.feature.premium.components.PremiumLockBadge
import io.appbeyond.freelance.deep.feature.premium.model.AccessTier
import io.appbeyond.freelance.deep.feature.premium.model.KeptContent
import io.appbeyond.freelance.deep.feature.premium.model.PremiumGate
import io.appbeyond.freelance.deep.feature.premium.rememberMemberTier
import io.appbeyond.freelance.deep.feature.premium.store.FakePremiumAccess
import io.appbeyond.freelance.deep.shared.components.ArtworkImage
import io.appbeyond.freelance.deep.theme.DeepTheme
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.card
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.lavenderMist
import io.appbeyond.freelance.deep.theme.rhythm
import io.appbeyond.freelance.deep.theme.softPress
import kotlinx.coroutines.launch

// MARK: - Constants

/** The header artwork — iOS's 220pt square at `cornerRadius: 24` (the card radius). */
private val ARTWORK_SIZE = 220.dp

/** The artwork's lift — iOS's `shadow(lavenderMist 0.35, radius: 28, y: 16)`. */
internal const val ARTWORK_SHADOW_ALPHA = 0.35f
internal val ARTWORK_SHADOW_RADIUS = 28.dp
private val ARTWORK_SHADOW_OFFSET_Y = 16.dp

internal val HEADER_SPACING = 16.dp
internal val TITLE_BLOCK_SPACING = 4.dp
private val META_TOP_PADDING = 2.dp

/** A section label's distance above what it labels — a shelf title's. */
private val LABEL_SPACING = 14.dp

/** The teacher row: portraits apart, and each name below its portrait. */
private val TEACHER_SPACING = 16.dp
private val TEACHER_NAME_SPACING = 8.dp

/** Room for a name under a 64dp portrait, so short names don't crowd and long ones ellipsize. */
private val TEACHER_ITEM_WIDTH = 76.dp

// MARK: - Screen

/**
 * The album-style detail page: a large header with artwork, title, metadata,
 * Play / Shuffle, then the track list.
 *
 * Ported from Deep/Deep/Features/DeepSound/Components/CollectionDetailView.swift.
 * iOS rides a system navigation bar with an inline title; this is pushed onto
 * the tab's own stack, which has no bar, so the screen draws its own — a
 * frosted back chevron and the collection's title, over the atmosphere with no
 * bar background, as iOS hides the toolbar background. Predictive back is the
 * shell's `BackHandler`; [onBack] is only the chevron.
 *
 * **Teachers.** A collection whose tracks have teachers (DEEP Teacher) shows
 * a row of their round portraits under Play / Shuffle, each opening that
 * teacher's own screen ([onOpenTeacher]), then labels the full list "All
 * sessions" and captions every row with its teacher's name. A collection with
 * no teachers looks exactly as it did before teachers existed.
 *
 * **DEEP Premium locks.** Every lock is `PremiumGate`'s, read against the
 * one membership tier ([rememberMemberTier]): a locked track wears
 * [PremiumLockBadge] before its length, and Play, Shuffle and a tapped row
 * queue only what [PremiumGate.playable] lets through ([TrackRun]). Tapping a
 * locked row — or one whose audio was withheld — opens the DEEP Premium
 * invitation instead ([onOpenPaywall]), as do Play and Shuffle when nothing
 * here can play; in a mixed collection they simply skip what is locked.
 *
 * **Fresh verdicts.** The copy this screen was opened with carries the
 * server's verdicts (and withheld audio) from when it was fetched; it shows
 * [rememberFreshCollection]'s copy instead, re-fetched whenever the premium
 * answer ([KeptContent]'s epoch) has moved on.
 *
 * @param collection the collection as it arrived from the screen that opened it.
 * @param library where the collection is fetched again after a premium change.
 * @param player the shared player — the same one the shell's mini player reads.
 * @param playlistStore where a long-pressed track is saved or removed.
 * @param onBack pops the screen.
 * @param onOpenPaywall opens the DEEP Premium invitation — the door a locked
 *   sound opens (iOS's `openPaywall(.lockedSound)`).
 * @param onOpenTeacher asks the coordinator to push a teacher's screen, for
 *   the collection as this screen last fetched it.
 */
@Composable
fun CollectionDetailScreen(
  collection: SoundCollection,
  library: SoundLibrary,
  player: SoundPlaying,
  playlistStore: PlaylistStore,
  onBack: () -> Unit,
  modifier: Modifier = Modifier,
  onOpenPaywall: (AccessTier) -> Unit = {},
  onOpenTeacher: (SoundCollection, SoundTeacher) -> Unit = { _, _ -> },
) {
  val playback by player.playback.collectAsStateWithLifecycle()
  val scope = rememberCoroutineScope()
  val member = rememberMemberTier()

  // What this screen shows and plays: the freshest copy there is.
  val current = rememberFreshCollection(collection, library)
  val run = rememberTrackRun(remember(current) { current.queue() }, member, player, onOpenPaywall)
  val savedIds = rememberSavedTrackIds(playlistStore, current.tracks)
  val hasTeachers = current.teachers.isNotEmpty()

  SoundDetailScaffold(title = current.title, onBack = onBack, modifier = modifier) {
    item(key = "header") { ArtworkHeader(current) }

    item(key = "actions") { PlayShuffleActions(run) }

    if (hasTeachers) {
      item(key = "teachers") {
        TeacherRow(
          teachers = current.teachers,
          palette = current.palette,
          onOpen = { onOpenTeacher(current, it) },
          modifier = Modifier.padding(top = Dp.rhythm),
        )
      }
      item(key = "all-sessions") {
        SoundListLabel(
          stringResource(R.string.deepsound_all_sessions),
          Modifier.padding(top = Dp.rhythm),
        )
      }
    } else {
      item(key = "tracks-gap") { Spacer(Modifier.height(Dp.rhythm)) }
    }

    trackRows(
      run = run,
      playback = playback,
      member = member,
      savedIds = savedIds,
      onToggleSaved = { entry -> scope.launch { playlistStore.toggle(entry.track, entry.collection) } },
      caption = { track -> current.teacherFor(track)?.name },
    )
  }
}

// MARK: - Teachers

/**
 * "Teachers", then a row of their round portraits, each named below and
 * opening that teacher's screen. Scrolls sideways once there are more than fit.
 */
@Composable
private fun TeacherRow(
  teachers: List<SoundTeacher>,
  palette: String?,
  onOpen: (SoundTeacher) -> Unit,
  modifier: Modifier = Modifier,
) {
  Column(
    modifier.fillMaxWidth(),
    verticalArrangement = Arrangement.spacedBy(LABEL_SPACING),
  ) {
    SoundListLabel(stringResource(R.string.deepsound_teachers))

    LazyRow(
      horizontalArrangement = Arrangement.spacedBy(TEACHER_SPACING),
      contentPadding = PaddingValues(horizontal = Dp.edge),
    ) {
      items(teachers, key = { it.id }) { teacher ->
        Column(
          Modifier
            .width(TEACHER_ITEM_WIDTH)
            .softPress()
            .clickable(
              interactionSource = remember { MutableInteractionSource() },
              indication = null,
              role = Role.Button,
              onClick = { onOpen(teacher) },
            ),
          horizontalAlignment = Alignment.CenterHorizontally,
          verticalArrangement = Arrangement.spacedBy(TEACHER_NAME_SPACING),
        ) {
          TeacherPortrait(teacher = teacher, size = TeacherPortraitSize.Row, palette = palette)
          Text(
            text = teacher.name,
            style = DeepType.caption,
            color = Color.deepPlum,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.Center,
          )
        }
      }
    }
  }
}

// MARK: - Header

@Composable
private fun ArtworkHeader(collection: SoundCollection) {
  val shape = RoundedCornerShape(Dp.card)
  val minutes = stringResource(
    R.string.deepsound_minutes,
    SoundTime.minutes(collection.totalDurationSeconds.toDouble()),
  )

  Column(
    Modifier
      .fillMaxWidth()
      .padding(horizontal = Dp.edge),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(HEADER_SPACING),
  ) {
    ArtworkImage(
      url = collection.imageUrl,
      palette = collection.palette,
      contentDescription = null,
      modifier = Modifier
        .size(ARTWORK_SIZE)
        .dropShadow(
          shape = shape,
          shadow = Shadow(
            radius = ARTWORK_SHADOW_RADIUS,
            color = Color.lavenderMist.copy(alpha = ARTWORK_SHADOW_ALPHA),
            offset = DpOffset(0.dp, ARTWORK_SHADOW_OFFSET_Y),
          ),
        )
        .clip(shape),
    )

    Column(
      horizontalAlignment = Alignment.CenterHorizontally,
      verticalArrangement = Arrangement.spacedBy(TITLE_BLOCK_SPACING),
    ) {
      Text(
        collection.title,
        style = DeepType.displayTitle,
        color = Color.deepPlum,
        textAlign = TextAlign.Center,
      )
      Text(
        collection.subtitle,
        style = DeepType.body,
        color = Color.driftGrey,
        textAlign = TextAlign.Center,
      )
      Text(
        pluralStringResource(
          R.plurals.deepsound_collection_meta,
          collection.trackCount,
          collection.trackCount,
          minutes,
        ),
        style = DeepType.caption,
        color = Color.driftGrey,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(top = META_TOP_PADDING),
      )
    }
  }
}

// MARK: - Previews

@Preview(showBackground = true, name = "Collection detail")
@Composable
private fun CollectionDetailPreview() {
  DeepTheme {
    CollectionDetailScreen(
      collection = SoundFixtures.oceanDepths,
      library = remember { MockSoundLibrary.loaded },
      player = remember { MockSoundPlayer.idle() },
      playlistStore = remember { MockPlaylistStore.empty },
      onBack = {},
    )
  }
}

@Preview(showBackground = true, name = "Collection detail — DEEP Premium locked")
@Composable
private fun CollectionDetailLockedPreview() {
  DeepTheme {
    CompositionLocalProvider(LocalPremiumAccess provides FakePremiumAccess()) {
      CollectionDetailScreen(
        collection = SoundFixtures.premiumSample,
        library = remember { MockSoundLibrary.loaded },
        player = remember { MockSoundPlayer.idle() },
        playlistStore = remember { MockPlaylistStore.empty },
        onBack = {},
      )
    }
  }
}

@Preview(showBackground = true, name = "Collection detail — member")
@Composable
private fun CollectionDetailMemberPreview() {
  DeepTheme {
    CompositionLocalProvider(LocalPremiumAccess provides FakePremiumAccess(AccessTier.Premium)) {
      CollectionDetailScreen(
        collection = SoundFixtures.premiumSample,
        library = remember { MockSoundLibrary.loaded },
        player = remember { MockSoundPlayer.idle() },
        playlistStore = remember { MockPlaylistStore.empty },
        onBack = {},
      )
    }
  }
}

@Preview(showBackground = true, name = "Collection detail — playing")
@Composable
private fun CollectionDetailPlayingPreview() {
  DeepTheme {
    CollectionDetailScreen(
      collection = SoundFixtures.oceanDepths,
      library = remember { MockSoundLibrary.loaded },
      player = remember { MockSoundPlayer.playing() },
      playlistStore = remember { MockPlaylistStore.sample },
      onBack = {},
    )
  }
}

@Preview(showBackground = true, name = "Collection detail — teachers")
@Composable
private fun CollectionDetailTeachersPreview() {
  DeepTheme {
    CompositionLocalProvider(LocalPremiumAccess provides FakePremiumAccess()) {
      CollectionDetailScreen(
        collection = SoundFixtures.rootsOfAttention,
        library = remember { MockSoundLibrary.loaded },
        player = remember { MockSoundPlayer.idle() },
        playlistStore = remember { MockPlaylistStore.empty },
        onBack = {},
      )
    }
  }
}
