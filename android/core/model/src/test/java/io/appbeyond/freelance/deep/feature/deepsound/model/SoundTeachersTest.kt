package io.appbeyond.freelance.deep.feature.deepsound.model

import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SoundTeachersTest {
  private val michael = SoundTeacher(id = "michael", name = "V. Michael", bio = "Plain English", imageUrl = "https://example.com/m.jpg")
  private val nick = SoundTeacher(id = "nick", name = "V. Nick")

  private fun track(id: String, teacherId: String?) =
    SoundTrack(id = id, title = "Track $id", durationSeconds = 300, teacherId = teacherId)

  private val collection = SoundCollection(
    id = "roots",
    title = "Roots of Attention",
    subtitle = "",
    palette = null,
    imageUrl = null,
    tracks = listOf(
      track("arriving", "michael"),
      track("naming", "nick"),
      track("untaught", null),
      track("staying", "michael"),
      track("stranger", "someone-unlisted"),
    ),
    teachers = listOf(michael, nick),
  )

  @Test
  fun `teacherFor resolves a track's teacher from the collection`() {
    assertEquals(michael, collection.teacherFor(collection.tracks[0]))
    assertEquals(nick, collection.teacherFor(collection.tracks[1]))
  }

  @Test
  fun `teacherFor is null for a track with no teacher or an unlisted one`() {
    assertNull(collection.teacherFor(collection.tracks[2]))
    assertNull(collection.teacherFor(collection.tracks[4]))
  }

  @Test
  fun `tracksBy keeps only that teacher's tracks, in collection order`() {
    assertEquals(listOf("arriving", "staying"), collection.tracksBy(michael).map { it.id })
    assertEquals(listOf("naming"), collection.tracksBy(nick).map { it.id })
  }

  @Test
  fun `tracksBy is empty for a teacher with no tracks here`() {
    assertTrue(collection.tracksBy(SoundTeacher(id = "elsewhere", name = "V. Ajahn")).isEmpty())
  }

  @Test
  fun `a collection with no teacher layer resolves nothing`() {
    val plain = collection.copy(teachers = emptyList())
    assertTrue(plain.tracks.all { plain.teacherFor(it) == null })
  }

  @Test
  fun `initial is the first letter of the name's last word`() {
    assertEquals("N", nick.initial)
    assertEquals("M", michael.initial)
    assertEquals("A", SoundTeacher(id = "a", name = "  ajahn  ").initial)
    assertEquals("ส", SoundTeacher(id = "t", name = "พระ สมชาย").initial)
    assertEquals("", SoundTeacher(id = "blank", name = "   ").initial)
  }
}
