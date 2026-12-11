package io.appbeyond.freelance.deep.feature.deepsound

import io.appbeyond.freelance.deep.feature.premium.model.AccessTier
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundCollection
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTeacher
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTrack
import io.appbeyond.freelance.deep.feature.deepsound.model.TrackKind

/**
 * Sample DEEP Sound content for previews and tests — the two "Sleep" collections
 * from `Deep/Deep/Features/DeepSound/Models/SoundLibrary.swift`.
 *
 * Hermetic on purpose: no `audioUrl`, so nothing can stream, and no `imageUrl`,
 * so a preview never reaches for the network and `ArtworkImage` paints the
 * palette gradient instead. Ids are prefixed `fixture-` so one can never be
 * mistaken for a real row in a log or a listen report.
 */
object SoundFixtures {

  val oceanDepths = SoundCollection(
    id = "fixture-ocean-depths",
    title = "Ocean Depths",
    subtitle = "Slow tides for deep rest",
    palette = "tide",
    imageUrl = null,
    categoryId = "fixture-sleep",
    tracks = listOf(
      track("fixture-drifting-tide", "Drifting Tide", minutes = 6, seconds = 12),
      track("fixture-beneath-the-surface", "Beneath the Surface", minutes = 8, seconds = 40),
      track("fixture-moonlit-current", "Moonlit Current", minutes = 5, seconds = 28),
      track("fixture-still-water", "Still Water", minutes = 9, seconds = 4),
    ),
  )

  val eveningLight = SoundCollection(
    id = "fixture-evening-light",
    title = "Evening Light",
    subtitle = "Wind down as the day softens",
    palette = "dusk",
    imageUrl = null,
    categoryId = "fixture-sleep",
    tracks = listOf(
      track("fixture-last-warmth", "Last Warmth", minutes = 7, seconds = 2),
      track("fixture-fading-gold", "Fading Gold", minutes = 6, seconds = 36),
      track("fixture-quiet-sky", "Quiet Sky", minutes = 8, seconds = 18),
    ),
  )

  val sleep: List<SoundCollection> = listOf(oceanDepths, eveningLight)

  /**
   * A DEEP Premium collection, for previews of the locked state — iOS's
   * `SoundLibrary.premiumSample`. Not on any shelf: the fixture shelves stay
   * free.
   */
  val premiumSample = SoundCollection(
    id = "fixture-moonlit-tide",
    title = "Moonlit Tide",
    subtitle = "Slow water under a quiet moon",
    palette = "tide",
    imageUrl = null,
    categoryId = "fixture-sleep",
    accessTier = AccessTier.Premium,
    tracks = listOf(
      track("fixture-low-water", "Low Water", minutes = 8, seconds = 12, accessTier = AccessTier.Premium),
      track("fixture-silver-swell", "Silver Swell", minutes = 7, seconds = 40, accessTier = AccessTier.Premium),
      track("fixture-night-shore", "Night Shore", minutes = 9, seconds = 5, accessTier = AccessTier.Premium),
    ),
  )

  /** A DEEP Teacher monk with a bio — no portrait, so previews draw his initial. */
  val teacherMichael = SoundTeacher(
    id = "fixture-teacher-michael",
    name = "V. Michael",
    bio = "A Buddhist monk who teaches meditation in plain English, for busy minds.",
  )

  /** A DEEP Teacher monk with neither portrait nor bio. */
  val teacherNick = SoundTeacher(id = "fixture-teacher-nick", name = "V. Nick")

  /**
   * A DEEP Teacher collection led by two teachers, one of whose sessions is
   * DEEP Premium — the teacher row, the captions and a teacher's own screen.
   */
  val rootsOfAttention = SoundCollection(
    id = "fixture-roots-of-attention",
    title = "Roots of Attention",
    subtitle = "English sessions for a settling mind",
    palette = "dawn",
    imageUrl = null,
    categoryId = "fixture-deep-teacher",
    tracks = listOf(
      track("fixture-arriving", "Arriving", minutes = 9, seconds = 30, kind = TrackKind.Guided, teacher = teacherMichael),
      track("fixture-naming-the-breath", "Naming the Breath", minutes = 11, seconds = 5, kind = TrackKind.Guided, teacher = teacherNick),
      track(
        "fixture-staying-a-while",
        "Staying a While",
        minutes = 14,
        seconds = 20,
        kind = TrackKind.Guided,
        accessTier = AccessTier.Premium,
        teacher = teacherMichael,
      ),
    ),
    teachers = listOf(teacherMichael, teacherNick),
  )

  private fun track(
    id: String,
    title: String,
    minutes: Int,
    seconds: Int,
    kind: TrackKind = TrackKind.Instrumental,
    accessTier: AccessTier = AccessTier.Free,
    teacher: SoundTeacher? = null,
  ) = SoundTrack(
    id = id,
    title = title,
    durationSeconds = minutes * 60 + seconds,
    kind = kind,
    accessTier = accessTier,
    teacherId = teacher?.id,
  )
}
