package io.appbeyond.freelance.deep.feature.deepsound

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import io.appbeyond.freelance.deep.R
import io.appbeyond.freelance.deep.feature.deepsound.components.SoundActionButton
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundCollection
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundPlayback
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundQueueEntry
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTime
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTrack
import io.appbeyond.freelance.deep.feature.deepsound.player.SoundPlaying
import io.appbeyond.freelance.deep.feature.deepsound.player.playFrom
import io.appbeyond.freelance.deep.feature.deepsound.store.SoundLibrary
import io.appbeyond.freelance.deep.feature.playlist.store.PlaylistStore
import io.appbeyond.freelance.deep.feature.premium.components.PremiumLockBadge
import io.appbeyond.freelance.deep.feature.premium.components.PremiumLockSize
import io.appbeyond.freelance.deep.feature.premium.components.soundLockLabel
import io.appbeyond.freelance.deep.feature.premium.model.AccessTier
import io.appbeyond.freelance.deep.feature.premium.model.KeptContent
import io.appbeyond.freelance.deep.feature.premium.model.PremiumGate
import io.appbeyond.freelance.deep.feature.premium.rememberContentEpoch
import io.appbeyond.freelance.deep.feature.profile.HeaderIconButton
import io.appbeyond.freelance.deep.shared.components.AtmosphereBackground
import io.appbeyond.freelance.deep.shared.components.LocalMiniPlayerClearance
import io.appbeyond.freelance.deep.shared.components.ScrollToTopOnReselect
import io.appbeyond.freelance.deep.theme.DeepType
import io.appbeyond.freelance.deep.theme.deepPlum
import io.appbeyond.freelance.deep.theme.driftGrey
import io.appbeyond.freelance.deep.theme.edge
import io.appbeyond.freelance.deep.theme.lavenderMist
import io.appbeyond.freelance.deep.theme.moonCream
import io.appbeyond.freelance.deep.theme.rhythm
import io.appbeyond.freelance.deep.theme.softPress
import kotlinx.coroutines.CancellationException

/*
 * What a collection's screen and a teacher's screen share: the pushed-screen
 * scaffold and its top bar, the freshest copy of the collection, Play /
 * Shuffle, and the track rows. Each screen brings only its own header.
 */

// MARK: - Constants

/** The bar's height below the status bar, and its title's clearance of the chevron. */
private val TOP_BAR_PADDING_VERTICAL = 6.dp
private val TOP_BAR_TITLE_INSET = 56.dp

/** iOS's `.padding(.top, 12)` on the scroll content. */
private val CONTENT_TOP_PADDING = 12.dp

private val ACTIONS_SPACING = 12.dp

private val ROW_SPACING = 16.dp
private val ROW_PADDING_VERTICAL = 14.dp

/** The track number's column — iOS's `.frame(width: 24)`. */
private val NUMBER_WIDTH = 24.dp

/**
 * The saved/remove menu — Android's `DropdownMenu` has no iOS counterpart to cite;
 * `.contextMenu` there is the system's own chrome, with no corner radius of its own.
 */
private val MENU_RADIUS = 16.dp

/** Fixed-width digits, so a column of numbers and durations lines up. */
private const val TABULAR_FIGURES = "tnum"

// MARK: - Scaffold

/**
 * A screen pushed onto a tab's stack from DEEP Sound: the atmosphere, a top
 * bar with the back chevron and [title], and one scrolling list cleared of the
 * mini player. Re-tapping the tab scrolls it to the top.
 */
@Composable
internal fun SoundDetailScaffold(
  title: String,
  onBack: () -> Unit,
  modifier: Modifier = Modifier,
  content: LazyListScope.() -> Unit,
) {
  val bottomInset = Dp.rhythm + LocalMiniPlayerClearance.current
  val listState = rememberLazyListState()
  ScrollToTopOnReselect(listState)

  Box(
    modifier
      .fillMaxSize()
      .background(Color.moonCream),
  ) {
    AtmosphereBackground()

    Column(
      Modifier
        .fillMaxSize()
        .statusBarsPadding(),
    ) {
      DetailTopBar(title = title, onBack = onBack)

      LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(top = CONTENT_TOP_PADDING, bottom = bottomInset),
        content = content,
      )
    }
  }
}

/**
 * The back chevron at the leading edge and the title centred over the whole
 * width — iOS's inline navigation bar, with no bar background.
 */
@Composable
private fun DetailTopBar(title: String, onBack: () -> Unit) {
  Box(
    Modifier
      .fillMaxWidth()
      .padding(horizontal = Dp.edge, vertical = TOP_BAR_PADDING_VERTICAL),
    contentAlignment = Alignment.Center,
  ) {
    HeaderIconButton(
      icon = SoundIcons.ChevronBack,
      contentDescription = stringResource(R.string.deepsound_back),
      onClick = onBack,
      modifier = Modifier.align(Alignment.CenterStart),
    )
    Text(
      text = title,
      style = DeepType.sectionTitle,
      color = Color.deepPlum,
      maxLines = 1,
      overflow = TextOverflow.Ellipsis,
      textAlign = TextAlign.Center,
      modifier = Modifier.padding(horizontal = TOP_BAR_TITLE_INSET),
    )
  }
}

/** A section's label inside the list — "Teachers", "All sessions" — styled as a shelf title. */
@Composable
internal fun SoundListLabel(text: String, modifier: Modifier = Modifier) {
  Text(
    text = text,
    style = DeepType.sectionTitle,
    color = Color.deepPlum,
    modifier = modifier.padding(horizontal = Dp.edge),
  )
}

// MARK: - Fresh copy

/**
 * The freshest copy of [collection] this screen can show, re-fetched whenever
 * the copy in hand predates the current DEEP Premium content epoch.
 *
 * Every copy the screen can show is stamped with the premium content epoch it
 * was fetched under ([KeptContent]) — the freshest the library keeps, one this
 * screen fetched, or the one it opened with, taken to be the epoch it first
 * opened on and saved with the screen. Whenever that is older than the current
 * epoch ([rememberContentEpoch]) the collection is fetched again — which holds
 * when the answer moved while this screen sat on a tab that wasn't showing and
 * was rebuilt afterwards, where iOS's view simply stays alive. Keyed on the
 * epoch, so a newer change cancels an older fetch and its answer can never land
 * last. A failed fetch keeps the copy on screen; the locks follow the new
 * answer regardless, and the gate never lets a stale verdict open a sound to a
 * listener without DEEP Premium.
 */
@Composable
internal fun rememberFreshCollection(collection: SoundCollection, library: SoundLibrary): SoundCollection {
  val epoch = rememberContentEpoch()
  // The epoch the copy this screen opened with is taken to be fetched under:
  // the one it first opened on. Saved with the screen, so a rebuild after the
  // answer moved — a tab switched away and back — still knows it is older.
  val arrivedOn = rememberSaveable(collection.id) { epoch }
  var fetched by remember(collection.id) { mutableStateOf<KeptContent<SoundCollection>?>(null) }
  val kept = remember(collection.id, epoch, fetched) { library.keptCollection(collection.id) }
  val freshest = KeptContent.freshest(fetched, kept)
  val fetchedUnder = freshest?.epoch ?: arrivedOn
  LaunchedEffect(collection.id, epoch) {
    if (fetchedUnder >= epoch) return@LaunchedEffect
    try {
      fetched = KeptContent(owner = null, epoch = epoch, value = library.collection(collection.id))
    } catch (cancelled: CancellationException) {
      throw cancelled
    } catch (_: Exception) {
      // Keep the copy on screen; the gate already reads the new answer.
    }
  }
  return freshest?.value ?: collection
}

/** The ids of [tracks] saved to the playlist, re-read on every save or removal. */
@Composable
internal fun rememberSavedTrackIds(playlistStore: PlaylistStore, tracks: List<SoundTrack>): Set<String> {
  val playlist by playlistStore.state.collectAsStateWithLifecycle()
  return remember(playlist, tracks) { tracks.filter { playlistStore.isSaved(it.id) }.map { it.id }.toSet() }
}

// MARK: - Run

/**
 * The tracks a screen offers, as one run: what Play, Shuffle and a tapped row
 * queue. Every lock is [PremiumGate]'s, read against the one membership tier,
 * so a queue only ever holds what [PremiumGate.playable] lets through — never
 * a locked sound, never one whose audio the server withheld. Nothing here to
 * hear opens the DEEP Premium invitation instead; in a mixed run Play and
 * Shuffle simply skip what is locked.
 */
@Stable
internal class TrackRun(
  val entries: List<SoundQueueEntry>,
  private val member: AccessTier,
  private val player: SoundPlaying,
  private val onOpenPaywall: (AccessTier) -> Unit,
) {
  val playable: List<SoundQueueEntry> = PremiumGate.playable(entries, member)

  /**
   * Play from the first track that can play, in order — or, [shuffled], the
   * whole run dealt in a random order from a random one. A run with no tracks
   * at all has nothing to sell either: it does nothing, as iOS's
   * `tracks.isEmpty` guard.
   */
  fun play(shuffled: Boolean) {
    when {
      entries.isEmpty() -> Unit
      playable.isNotEmpty() -> player.play(playable, startIndex = if (shuffled) null else 0, shuffled = shuffled)
      else -> onOpenPaywall(PremiumGate.paywallTier(entries, member))
    }
  }

  /**
   * Plays from [track], keeping the listener's Shuffle. A locked sound — or one
   * whose audio the server withheld — never starts: it opens the invitation.
   */
  fun start(track: SoundTrack, collection: SoundCollection) {
    if (PremiumGate.canStart(track, collection, member)) {
      player.playFrom(playable, playable.indexOfFirst { it.track.id == track.id }.coerceAtLeast(0))
    } else {
      onOpenPaywall(PremiumGate.paywallTier(track, collection))
    }
  }
}

@Composable
internal fun rememberTrackRun(
  entries: List<SoundQueueEntry>,
  member: AccessTier,
  player: SoundPlaying,
  onOpenPaywall: (AccessTier) -> Unit,
): TrackRun {
  val openPaywall by rememberUpdatedState(onOpenPaywall)
  return remember(entries, member, player) { TrackRun(entries, member, player) { openPaywall(it) } }
}

/** Play and Shuffle, side by side, over [run]. */
@Composable
internal fun PlayShuffleActions(run: TrackRun, modifier: Modifier = Modifier) {
  Row(
    modifier
      .padding(top = Dp.rhythm)
      .padding(horizontal = Dp.edge),
    horizontalArrangement = Arrangement.spacedBy(ACTIONS_SPACING),
  ) {
    SoundActionButton(
      title = stringResource(R.string.deepsound_play),
      icon = SoundIcons.Play,
      onClick = { run.play(shuffled = false) },
      modifier = Modifier.weight(1f),
    )
    SoundActionButton(
      title = stringResource(R.string.deepsound_shuffle),
      icon = SoundIcons.Shuffle,
      onClick = { run.play(shuffled = true) },
      modifier = Modifier.weight(1f),
    )
  }
}

// MARK: - Track rows

/**
 * One [TrackRow] per entry of [run], numbered from 1. [caption] is the small
 * line under a title (the teacher's name), or null for none.
 */
internal fun LazyListScope.trackRows(
  run: TrackRun,
  playback: SoundPlayback,
  member: AccessTier,
  savedIds: Set<String>,
  onToggleSaved: (SoundQueueEntry) -> Unit,
  caption: (SoundTrack) -> String? = { null },
) {
  itemsIndexed(run.entries, key = { _, entry -> entry.track.id }) { index, entry ->
    val track = entry.track
    val collection = entry.collection
    TrackRow(
      number = index + 1,
      track = track,
      caption = caption(track),
      isCurrent = playback.isCurrent(track, collection),
      isLocked = PremiumGate.isLocked(track, collection, member),
      lockTier = PremiumGate.tier(track, collection),
      isSaved = track.id in savedIds,
      onPlay = { run.start(track, collection) },
      onToggleSaved = { onToggleSaved(entry) },
      modifier = Modifier.padding(horizontal = Dp.edge),
    )
  }
}

/**
 * One track: its number, title and length, with an optional [caption] (the
 * teacher's name) under the title. Tapping plays the run from here; a long
 * press opens the one place a collection offers to save a sound, so the row
 * itself stays as quiet as it was. A locked track wears [PremiumLockBadge]
 * inline before its length, fading out in place on becoming a member, and can
 * still be saved (the catalogue is visible to everyone; only its audio is
 * withheld).
 *
 * The current track reads in lavender at medium weight. iOS uses semibold, but
 * the bundled Inter is declared at 400 and 500 only — a 600 request would be
 * synthesised, so medium is the heaviest honest weight here.
 *
 * The title takes `weight(1f)` rather than sitting beside a `Spacer`, so it
 * truncates only when it genuinely runs out of room.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TrackRow(
  number: Int,
  track: SoundTrack,
  caption: String?,
  isCurrent: Boolean,
  isSaved: Boolean,
  onPlay: () -> Unit,
  onToggleSaved: () -> Unit,
  modifier: Modifier = Modifier,
  isLocked: Boolean = false,
  lockTier: AccessTier = AccessTier.Premium,
) {
  var menuOpen by remember { mutableStateOf(false) }
  val haptics = LocalHapticFeedback.current
  val digits = DeepType.body.copy(fontFeatureSettings = TABULAR_FIGURES)

  Box(modifier) {
    Row(
      Modifier
        .fillMaxWidth()
        .softPress()
        .combinedClickable(
          interactionSource = remember { MutableInteractionSource() },
          indication = null,
          role = Role.Button,
          onClick = onPlay,
          onLongClick = {
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
            menuOpen = true
          },
        )
        .padding(vertical = ROW_PADDING_VERTICAL),
      horizontalArrangement = Arrangement.spacedBy(ROW_SPACING),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      Text(
        text = number.toString(),
        style = digits,
        color = Color.driftGrey,
        textAlign = TextAlign.Center,
        modifier = Modifier.width(NUMBER_WIDTH),
      )
      Column(Modifier.weight(1f)) {
        Text(
          text = track.title,
          style = if (isCurrent) DeepType.bodyMedium else DeepType.body,
          color = if (isCurrent) Color.lavenderMist else Color.deepPlum,
          maxLines = 1,
          overflow = TextOverflow.Ellipsis,
        )
        if (caption != null) {
          Text(
            text = caption,
            style = DeepType.caption,
            color = Color.driftGrey,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
          )
        }
      }
      PremiumLockBadge(visible = isLocked, size = PremiumLockSize.Row, label = soundLockLabel(lockTier))
      Text(
        text = SoundTime.clock(track.durationSeconds.toDouble()),
        style = DeepType.caption.copy(fontFeatureSettings = TABULAR_FIGURES),
        color = Color.driftGrey,
      )
    }

    DropdownMenu(
      expanded = menuOpen,
      onDismissRequest = { menuOpen = false },
      shape = RoundedCornerShape(MENU_RADIUS),
      containerColor = Color.moonCream,
    ) {
      DropdownMenuItem(
        text = {
          Text(
            stringResource(
              if (isSaved) R.string.deepsound_remove_from_playlist else R.string.deepsound_save_to_playlist,
            ),
            style = DeepType.body,
            color = Color.deepPlum,
          )
        },
        leadingIcon = {
          Icon(
            if (isSaved) SoundIcons.BookmarkSlash else SoundIcons.Bookmark,
            contentDescription = null,
            tint = Color.deepPlum,
          )
        },
        onClick = {
          menuOpen = false
          onToggleSaved()
        },
      )
    }
  }
}
