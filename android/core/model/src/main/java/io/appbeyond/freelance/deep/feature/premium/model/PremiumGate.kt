package io.appbeyond.freelance.deep.feature.premium.model

import io.appbeyond.freelance.deep.feature.deepsound.model.SoundCollection
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundQueueEntry
import io.appbeyond.freelance.deep.feature.deepsound.model.SoundTrack
import io.appbeyond.freelance.deep.feature.mindgarden.model.Plant

/**
 * Every DEEP membership lock decision in the app, in one place.
 *
 * Screens never write their own "is this locked" expression: they ask here,
 * passing the member's one tier `PremiumAccess.tier` gives them. Pure, with no
 * Compose and no stores, so each rule is a unit test away. Ported from
 * Deep/Deep/Features/Premium/Models/PremiumGate.swift.
 *
 * Two inputs:
 *
 * 1. **The client rule** (`accessTier`): content opens when the member's tier
 *    reaches it ([AccessTier.unlocks]). A track inside a collection needs the
 *    higher of the two tiers.
 * 2. **The server's verdict** (`isLocked` on a track or collection), present
 *    whenever the content was fetched from a server that knows who asked.
 *    For sounds it can only *add* a lock, and only for a listener with no
 *    membership: a `false` verdict was true for the member who fetched it,
 *    and a copy kept from before a lapse (a saved playlist offline, a detail
 *    screen whose re-fetch failed) would otherwise keep playing paid audio
 *    after the membership ended. That is also why a sound's `isLocked` stays
 *    a plain `Boolean` here where iOS made it optional: absent and `false`
 *    mean the same thing to a rule that only reads `true`.
 *
 * Plants are the exception: there the server's verdict wins both ways
 * wherever the member's tier doesn't reach the plant, because it is how a
 * grandfathered plant stays open, and a plant carries no audio to leak. So [Plant.isLocked] is
 * nullable, and only null falls back to the tier.
 *
 * Either way, a member whose tier reaches the content is never shown a lock,
 * even when a verdict says otherwise: a member whose purchase the server
 * hasn't heard about yet must not see one. The worst that costs is a tap on
 * a track whose audio the server still withholds, and [canStart] keeps that
 * tap from starting silence.
 */
object PremiumGate {

  // MARK: - Sounds

  /**
   * Whether a collection as a whole reads as locked: the badge on its
   * artwork. A free collection holding a paid track is not locked; that
   * track is.
   */
  fun isLocked(collection: SoundCollection, member: AccessTier): Boolean =
    !member.unlocks(collection.accessTier) || (member == AccessTier.Free && collection.isLocked)

  /**
   * Whether one track is locked *within the collection it is played from*,
   * so a free track inside a paid collection is locked by its collection.
   */
  fun isLocked(track: SoundTrack, collection: SoundCollection, member: AccessTier): Boolean =
    !member.unlocks(tier(track, collection)) ||
      (member == AccessTier.Free && (track.isLocked || collection.isLocked))

  /** The tier that opens [track] as played from [collection]: the higher of the two. */
  fun tier(track: SoundTrack, collection: SoundCollection): AccessTier =
    maxOf(track.accessTier, collection.accessTier)

  /**
   * Whether the server withheld this paid track's audio. A track like that
   * must never start: the player would load it and play silence. It happens
   * to a member whose purchase the server hasn't heard about yet (unlocked
   * on the store's word, still withheld by the server) and to content kept
   * across a lapse. A free track without audio is fixture content, not a
   * withholding, and is left to the player.
   */
  fun isWithheld(track: SoundTrack, collection: SoundCollection): Boolean =
    track.audioUrl == null &&
      (track.isLocked || collection.isLocked || tier(track, collection) != AccessTier.Free)

  /** Whether tapping this track may start it. */
  fun canStart(track: SoundTrack, collection: SoundCollection, member: AccessTier): Boolean =
    !isLocked(track, collection, member) && !isWithheld(track, collection)

  /**
   * The entries a queue may hold, in order: Play, Shuffle and a tapped row
   * all queue these, so a run never carries on into a locked sound, or into
   * one the server withheld.
   */
  fun playable(entries: List<SoundQueueEntry>, member: AccessTier): List<SoundQueueEntry> =
    entries.filter { canStart(it.track, it.collection, member) }

  /** A collection's tracks as playable queue entries. */
  fun playable(collection: SoundCollection, member: AccessTier): List<SoundQueueEntry> =
    playable(collection.queue(), member)

  /**
   * The tier a paywall opened by tapping [track] asks for
   * ([PaywallSource.requiredTier]): the tier that opens it, and at least
   * Supporter, since a paywall never sells Free.
   */
  fun paywallTier(track: SoundTrack, collection: SoundCollection): AccessTier =
    maxOf(tier(track, collection), AccessTier.Supporter)

  /**
   * The tier a paywall opened by Play or Shuffle over [entries] asks for,
   * when none of them can start: the lowest tier that would open one of the
   * locked ones, so the paywall offers every plan that helps.
   */
  fun paywallTier(entries: List<SoundQueueEntry>, member: AccessTier): AccessTier {
    val tiers = entries.map { paywallTier(it.track, it.collection) }
    return tiers.filterNot(member::unlocks).minOrNull() ?: tiers.minOrNull() ?: AccessTier.Supporter
  }

  // MARK: - Plants

  /** The tier a paywall opened from a locked [plant] asks for: at least Supporter. */
  fun paywallTier(plant: Plant): AccessTier = maxOf(plant.accessTier, AccessTier.Supporter)

  /**
   * Whether a plant is locked for this member. The plant they are already
   * growing never is, not even after a lapse: taking someone's garden away
   * is a punishment, and only switching *to* a paid plant needs the
   * membership.
   */
  fun isLocked(plant: Plant, growingId: String?, member: AccessTier): Boolean {
    if (plant.id == growingId) return false
    // A membership that reaches the plant's tier opens it, whatever an older
    // verdict said; with no membership, the verdict decides.
    if (member != AccessTier.Free && member.unlocks(plant.accessTier)) return false
    return plant.isLocked ?: !member.unlocks(plant.accessTier)
  }
}
