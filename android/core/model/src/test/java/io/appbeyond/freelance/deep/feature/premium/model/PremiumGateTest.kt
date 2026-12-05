package io.appbeyond.freelance.deep.feature.premium.model

import io.appbeyond.freelance.deep.feature.deepsound.model.SoundCollection
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundQueueEntry
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTrack
import io.appbeyond.freelance.deep.feature.mindgarden.model.Plant
import org.junit.jupiter.api.DisplayName
import org.junit.jupiter.api.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * Ported from Deep/DeepTests/PremiumGateTests.swift and the gate half of
 * PremiumPlantTests.swift: the server's verdict first, the client rule as the
 * fallback, and membership unlocking all of it.
 */
class PremiumGateTest {

  /** A track with streamable audio unless [withheld], the way the server sends one it doesn't hold back. */
  private fun track(
    id: String,
    premium: Boolean = false,
    locked: Boolean = false,
    withheld: Boolean = false,
    tier: AccessTier = if (premium) AccessTier.Premium else AccessTier.Free,
  ) =
    SoundTrack(
      id = id,
      title = id,
      durationSeconds = 60,
      audioUrl = if (withheld) null else "https://example.test/$id.mp3",
      accessTier = tier,
      isLocked = locked,
    )

  private fun collection(
    premium: Boolean = false,
    locked: Boolean = false,
    tracks: List<SoundTrack>,
    tier: AccessTier = if (premium) AccessTier.Premium else AccessTier.Free,
  ) =
    SoundCollection(
      id = "c",
      title = "C",
      subtitle = "",
      palette = "mist",
      imageUrl = null,
      accessTier = tier,
      isLocked = locked,
      tracks = tracks,
    )

  // MARK: - Tracks

  @Test
  @DisplayName("A free track in a free collection is open")
  fun freeTrackOpen() {
    val free = track("a")
    assertFalse(PremiumGate.isLocked(free, collection(tracks = listOf(free)), member = AccessTier.Free))
  }

  @Test
  @DisplayName("A premium track is locked for the free plan, open for a member")
  fun premiumTrack() {
    val premium = track("a", premium = true)
    val home = collection(tracks = listOf(premium))
    assertTrue(PremiumGate.isLocked(premium, home, member = AccessTier.Free))
    assertFalse(PremiumGate.isLocked(premium, home, member = AccessTier.Premium))
  }

  @Test
  @DisplayName("A free track is locked by the premium collection it sits in")
  fun lockedByCollection() {
    val free = track("a")
    val premiumHome = collection(premium = true, tracks = listOf(free))
    assertTrue(PremiumGate.isLocked(free, premiumHome, member = AccessTier.Free))
    assertFalse(PremiumGate.isLocked(free, premiumHome, member = AccessTier.Premium))
  }

  @Test
  @DisplayName("The server's verdict can add a lock the client rule wouldn't")
  fun serverVerdictAddsLock() {
    val withheld = track("b", locked = true)
    assertTrue(PremiumGate.isLocked(withheld, collection(tracks = listOf(withheld)), member = AccessTier.Free))
  }

  @Test
  @DisplayName("An open verdict cached while a member never unlocks after a lapse")
  fun staleOpenVerdictDoesNotUnlock() {
    // Fetched while a member: the server said open and sent the audio.
    val cached = track("a", premium = true, locked = false)
    val home = collection(premium = true, locked = false, tracks = listOf(cached))
    assertTrue(PremiumGate.isLocked(cached, home, member = AccessTier.Free))
    assertTrue(PremiumGate.isLocked(home, member = AccessTier.Free))
    assertTrue(PremiumGate.playable(home, member = AccessTier.Free).isEmpty())
  }

  @Test
  @DisplayName("Membership unlocks visually even when the server still says locked")
  fun membershipBeatsStaleVerdict() {
    val stale = track("a", premium = true, locked = true)
    assertFalse(PremiumGate.isLocked(stale, collection(tracks = listOf(stale)), member = AccessTier.Premium))
  }

  @Test
  @DisplayName("A collection's server verdict reaches a track that has none")
  fun collectionVerdictReachesTrack() {
    val free = track("a")
    assertTrue(PremiumGate.isLocked(free, collection(locked = true, tracks = listOf(free)), member = AccessTier.Free))
  }

  // MARK: - Collections

  @Test
  @DisplayName("A collection reads locked from its flag or a locking verdict")
  fun collectionLock() {
    assertFalse(PremiumGate.isLocked(collection(tracks = emptyList()), member = AccessTier.Free))
    assertTrue(PremiumGate.isLocked(collection(premium = true, tracks = emptyList()), member = AccessTier.Free))
    assertTrue(PremiumGate.isLocked(collection(locked = true, tracks = emptyList()), member = AccessTier.Free))
    assertFalse(PremiumGate.isLocked(collection(premium = true, tracks = emptyList()), member = AccessTier.Premium))
  }

  @Test
  @DisplayName("A free collection holding a premium track is not itself locked")
  fun mixedCollectionNotLocked() {
    val home = collection(tracks = listOf(track("a"), track("b", premium = true)))
    assertFalse(PremiumGate.isLocked(home, member = AccessTier.Free))
  }

  // MARK: - Queues

  @Test
  @DisplayName("The playable queue drops locked tracks and keeps order")
  fun playableFilter() {
    val home = collection(tracks = listOf(track("a"), track("b", premium = true), track("c")))
    assertEquals(listOf("a", "c"), PremiumGate.playable(home, member = AccessTier.Free).map { it.track.id })
    assertEquals(listOf("a", "b", "c"), PremiumGate.playable(home, member = AccessTier.Premium).map { it.track.id })
  }

  @Test
  @DisplayName("A premium collection's queue is empty for the free plan")
  fun premiumCollectionQueueEmpty() {
    val home = collection(premium = true, tracks = listOf(track("a"), track("b")))
    assertTrue(PremiumGate.playable(home, member = AccessTier.Free).isEmpty())
  }

  @Test
  @DisplayName("Mixed-origin playlist entries are each judged by their own collection")
  fun playlistEntries() {
    val entries = listOf(
      SoundQueueEntry(track("a"), collection(tracks = emptyList())),
      SoundQueueEntry(track("b"), collection(premium = true, tracks = emptyList())),
    )
    assertEquals(listOf("a"), PremiumGate.playable(entries, member = AccessTier.Free).map { it.track.id })
  }

  // MARK: - Withheld audio

  @Test
  @DisplayName("A premium track the server sent without audio never starts, even for a member")
  fun withheldNeverStarts() {
    val withheld = track("a", premium = true, withheld = true)
    val home = collection(tracks = listOf(withheld))
    assertTrue(PremiumGate.isWithheld(withheld, home))
    assertFalse(PremiumGate.canStart(withheld, home, member = AccessTier.Premium))
    assertTrue(PremiumGate.playable(home, member = AccessTier.Premium).isEmpty())
  }

  @Test
  @DisplayName("A free track without audio is fixture content, not a withholding")
  fun freeWithoutAudioIsNotWithheld() {
    val fixture = track("a", withheld = true)
    val home = collection(tracks = listOf(fixture))
    assertFalse(PremiumGate.isWithheld(fixture, home))
    assertTrue(PremiumGate.canStart(fixture, home, member = AccessTier.Free))
  }

  @Test
  @DisplayName("A track withheld inside a premium collection is withheld by it")
  fun withheldByCollection() {
    val free = track("a", withheld = true)
    assertTrue(PremiumGate.isWithheld(free, collection(premium = true, tracks = listOf(free))))
  }

  // MARK: - Plants

  @Test
  @DisplayName("A premium plant is locked for the free plan, open for a member")
  fun premiumPlantLock() {
    val moonflower = Plant.moonflowerFixture
    assertTrue(PremiumGate.isLocked(moonflower, growingId = Plant.oakFixture.id, member = AccessTier.Free))
    assertFalse(PremiumGate.isLocked(moonflower, growingId = Plant.oakFixture.id, member = AccessTier.Premium))
    assertFalse(PremiumGate.isLocked(Plant.oakFixture, growingId = Plant.lotusFixture.id, member = AccessTier.Free))
  }

  @Test
  @DisplayName("The plant you are growing is never locked, even after a lapse")
  fun growingNeverLocked() {
    val lapsed = Plant.moonflowerFixture.copy(isLocked = true)
    assertFalse(PremiumGate.isLocked(lapsed, growingId = lapsed.id, member = AccessTier.Free))
  }

  @Test
  @DisplayName("The server's plant verdict beats the client rule, both ways")
  fun serverPlantVerdict() {
    val grandfathered = Plant.moonflowerFixture.copy(isLocked = false)
    assertFalse(PremiumGate.isLocked(grandfathered, growingId = null, member = AccessTier.Free))
    val lockedFree = Plant.oakFixture.copy(isLocked = true)
    assertTrue(PremiumGate.isLocked(lockedFree, growingId = null, member = AccessTier.Free))
  }

  // MARK: - Tiers

  @Test
  @DisplayName("Every member tier against every content tier: open iff the member's tier reaches it")
  fun memberTierByContentTier() {
    for (member in AccessTier.entries) {
      for (content in AccessTier.entries) {
        val item = track("a", tier = content)
        val home = collection(tracks = listOf(item))
        val expected = member >= content
        assertEquals(!expected, PremiumGate.isLocked(item, home, member), "track $content for $member")
        assertEquals(!expected, PremiumGate.isLocked(collection(tracks = emptyList(), tier = content), member), "collection $content for $member")
        val plant = Plant.oakFixture.copy(id = "p", accessTier = content)
        assertEquals(!expected, PremiumGate.isLocked(plant, growingId = null, member = member), "plant $content for $member")
      }
    }
  }

  @Test
  @DisplayName("A track takes the higher of its own tier and its collection's")
  fun trackTakesHigherTier() {
    val supporterTrack = track("a", tier = AccessTier.Supporter)
    val premiumHome = collection(tracks = listOf(supporterTrack), tier = AccessTier.Premium)
    assertEquals(AccessTier.Premium, PremiumGate.tier(supporterTrack, premiumHome))
    assertTrue(PremiumGate.isLocked(supporterTrack, premiumHome, AccessTier.Supporter))
    val premiumTrack = track("b", tier = AccessTier.Premium)
    val supporterHome = collection(tracks = listOf(premiumTrack), tier = AccessTier.Supporter)
    assertTrue(PremiumGate.isLocked(premiumTrack, supporterHome, AccessTier.Supporter))
    assertFalse(PremiumGate.isLocked(premiumTrack, supporterHome, AccessTier.Premium))
  }

  @Test
  @DisplayName("A Supporter member whose purchase the server hasn't heard of sees no lock on Supporter content")
  fun supporterBeatsStaleVerdict() {
    val stale = track("a", tier = AccessTier.Supporter, locked = true)
    val home = collection(tracks = listOf(stale), tier = AccessTier.Supporter, locked = true)
    assertFalse(PremiumGate.isLocked(stale, home, AccessTier.Supporter))
    assertFalse(PremiumGate.isLocked(home, AccessTier.Supporter))
  }

  @Test
  @DisplayName("Supporter audio the server withheld never starts, even for a Supporter member")
  fun supporterWithheldNeverStarts() {
    val withheld = track("a", tier = AccessTier.Supporter, withheld = true)
    val home = collection(tracks = listOf(withheld))
    assertTrue(PremiumGate.isWithheld(withheld, home))
    assertFalse(PremiumGate.canStart(withheld, home, AccessTier.Supporter))
  }

  @Test
  @DisplayName("A Supporter member's queue keeps Supporter sounds and drops Premium ones")
  fun supporterQueue() {
    val home = collection(
      tracks = listOf(track("a"), track("b", tier = AccessTier.Supporter), track("c", tier = AccessTier.Premium)),
    )
    assertEquals(listOf("a", "b"), PremiumGate.playable(home, AccessTier.Supporter).map { it.track.id })
    assertEquals(listOf("a"), PremiumGate.playable(home, AccessTier.Free).map { it.track.id })
  }

  @Test
  @DisplayName("A grandfathered Premium plant stays open for a Supporter member; others stay locked")
  fun supporterPremiumPlant() {
    val grandfathered = Plant.moonflowerFixture.copy(isLocked = false)
    assertFalse(PremiumGate.isLocked(grandfathered, growingId = null, member = AccessTier.Supporter))
    val locked = Plant.moonflowerFixture.copy(isLocked = true)
    assertTrue(PremiumGate.isLocked(locked, growingId = null, member = AccessTier.Supporter))
    assertFalse(PremiumGate.isLocked(Plant.fernFixture.copy(isLocked = true), growingId = null, member = AccessTier.Supporter))
  }

  @Test
  @DisplayName("A paywall asks for the tapped item's tier, and at least Supporter")
  fun paywallTierForItems() {
    val free = track("a")
    val supporter = track("b", tier = AccessTier.Supporter)
    val premium = track("c", tier = AccessTier.Premium)
    val home = collection(tracks = listOf(free, supporter, premium))
    assertEquals(AccessTier.Supporter, PremiumGate.paywallTier(supporter, home))
    assertEquals(AccessTier.Premium, PremiumGate.paywallTier(premium, home))
    assertEquals(AccessTier.Supporter, PremiumGate.paywallTier(free, collection(locked = true, tracks = listOf(free))))
    assertEquals(AccessTier.Supporter, PremiumGate.paywallTier(Plant.fernFixture))
    assertEquals(AccessTier.Premium, PremiumGate.paywallTier(Plant.moonflowerFixture))
  }

  @Test
  @DisplayName("Play over locked sounds asks for the lowest tier that would open one")
  fun paywallTierForQueues() {
    val mixed = collection(
      tracks = listOf(track("b", tier = AccessTier.Premium), track("c", tier = AccessTier.Supporter)),
    ).queue()
    assertEquals(AccessTier.Supporter, PremiumGate.paywallTier(mixed, AccessTier.Free))
    // A Supporter member already holds the Supporter sound: only Premium helps.
    assertEquals(AccessTier.Premium, PremiumGate.paywallTier(mixed, AccessTier.Supporter))
    val premiumOnly = collection(tier = AccessTier.Premium, tracks = listOf(track("d"))).queue()
    assertEquals(AccessTier.Premium, PremiumGate.paywallTier(premiumOnly, AccessTier.Free))
  }
}
