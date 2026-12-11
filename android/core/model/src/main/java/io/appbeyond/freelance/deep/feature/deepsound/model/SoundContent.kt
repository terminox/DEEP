package io.appbeyond.freelance.deep.feature.deepsound.model

import io.appbeyond.freelance.deep.feature.premium.model.AccessTier

/**
 * DEEP Sound's content, as the app holds it once `/sound/home` has been mapped.
 *
 * Ported from Deep/Deep/Features/DeepSound/Models/SoundContent.swift. URLs stay
 * plain strings — this module has no Android — and `palette` stays the server's
 * name for it; `ArtworkImage` owns the fallback for a name it does not know.
 */
enum class TrackKind {
  Instrumental,
  Guided,
  ;

  companion object {
    /** The server sends `GUIDED` or `INSTRUMENTAL`; anything else reads as instrumental. */
    fun fromServer(kind: String?): TrackKind = if (kind == "GUIDED") Guided else Instrumental
  }
}

/**
 * A single track inside a collection. `audioUrl` is the streaming source; `null`
 * means there is nothing to play (fixture content, a row with no audio yet, or
 * a track the server withheld).
 *
 * [accessTier] is the tier that opens the track (Free, DEEP Supporter or DEEP
 * Premium); within a collection the higher of the two tiers applies. [isLocked]
 * is the server's own verdict for the listener who fetched it: a track, or any
 * track of a collection, whose tier their membership doesn't reach. A locked track arrives with
 * its title, duration and lyric languages but no `audioUrl`. Neither flag is
 * read on its own: every lock goes through
 * [io.appbeyond.freelance.deep.feature.premium.model.PremiumGate], where the
 * verdict can only add a lock. A server that predates the lock sends no flag,
 * which reads as unlocked.
 *
 * [teacherId] names the [SoundTeacher] who leads it, resolved through
 * [SoundCollection.teacherFor]; null for a track with no teacher.
 */
data class SoundTrack(
  val id: String,
  val title: String,
  val durationSeconds: Int,
  val kind: TrackKind = TrackKind.Instrumental,
  val audioUrl: String? = null,
  val accessTier: AccessTier = AccessTier.Free,
  val isLocked: Boolean = false,
  val lyricsLanguages: List<String> = emptyList(),
  val teacherId: String? = null,
)

/**
 * A teacher (a monk, on DEEP Teacher) who leads some of a collection's
 * tracks. [bio] and [imageUrl] are optional in the admin, so either can be
 * missing; a teacher with no portrait is drawn as their [initial].
 */
data class SoundTeacher(
  val id: String,
  val name: String,
  val bio: String? = null,
  val imageUrl: String? = null,
) {
  /**
   * The letter a missing portrait shows: the first of the name's last word,
   * so "V. Nick" reads as N rather than every monk reading as V.
   */
  val initial: String
    get() {
      val word = name.trim().split(Regex("\\s+")).lastOrNull().orEmpty()
      if (word.isEmpty()) return ""
      return String(Character.toChars(word.codePointAt(0))).uppercase()
    }
}

/**
 * A collection of tracks — DEEP Sound's equivalent of an album.
 *
 * [accessTier] is the tier that opens the collection, and every track in it.
 * [isLocked] is the server's verdict for a collection whose tier this listener's
 * membership doesn't reach; its tracks then all arrive locked too. Read through
 * [io.appbeyond.freelance.deep.feature.premium.model.PremiumGate], never alone.
 *
 * [teachers] are the teachers of its visible tracks, ordered by each one's
 * first track. Empty means the collection has no teacher layer at all.
 */
data class SoundCollection(
  val id: String,
  val title: String,
  val subtitle: String,
  val palette: String?,
  val imageUrl: String?,
  val categoryId: String = "",
  val accessTier: AccessTier = AccessTier.Free,
  val isLocked: Boolean = false,
  val tracks: List<SoundTrack> = emptyList(),
  val teachers: List<SoundTeacher> = emptyList(),
) {
  val trackCount: Int get() = tracks.size
  val totalDurationSeconds: Int get() = tracks.sumOf { it.durationSeconds }

  /** Every track as a queue entry, all sharing this collection. */
  fun queue(): List<SoundQueueEntry> = tracks.map { SoundQueueEntry(it, this) }

  /** The teacher who leads [track], or null when it has none or theirs isn't listed. */
  fun teacherFor(track: SoundTrack): SoundTeacher? =
    track.teacherId?.let { id -> teachers.firstOrNull { it.id == id } }

  /** [teacher]'s tracks in this collection, in the collection's order. */
  fun tracksBy(teacher: SoundTeacher): List<SoundTrack> = tracks.filter { it.teacherId == teacher.id }
}

/** A shelf on the DEEP Sound home: a category and its collections. */
data class SoundShelf(
  val id: String,
  val title: String,
  val collections: List<SoundCollection>,
)

/**
 * A track together with the collection it came from. A collection plays as a
 * run of entries sharing one collection; a playlist's entries each carry their
 * own, so artwork and the origin line follow the track, not the queue.
 */
data class SoundQueueEntry(
  val track: SoundTrack,
  val collection: SoundCollection,
)
