import Foundation

/// Every membership lock decision in the app, in one place.
///
/// Screens never write their own "is this locked" expression: they ask here,
/// passing the one answer `PremiumAccess.tier` gives them — what this member
/// may open. Pure — no SwiftUI, no stores — so each rule is a unit test away.
///
/// Two inputs:
///
/// 1. **The server's verdict** (`isLocked` on a track or collection), present
///    whenever the content was fetched from a server that knows who asked.
///    For sounds it can only *add* a lock: a `false` verdict was true for the
///    member who fetched it, and a copy cached before a lapse (a saved
///    playlist offline, a detail screen whose re-fetch failed) would otherwise
///    keep playing member audio after the membership ended.
/// 2. **The client rule** (`accessTier`): content is open to a member whose
///    tier reaches it. A track asks for the higher of its own tier and its
///    collection's.
///
/// Plants are the exception: there the server's verdict wins both ways,
/// because it is how a grandfathered plant stays open, and a plant carries
/// no audio to leak.
///
/// Either way, a member whose tier reaches the content always sees it
/// unlocked: a member whose purchase the server hasn't heard about yet is
/// never shown a lock. The worst that costs is a tap on a track whose audio
/// the server still withholds.
enum PremiumGate {
  // MARK: - Sounds

  /// The membership a track needs where it is played from: its own tier, or
  /// its collection's when that asks for more.
  static func tier(of track: SoundTrack, in collection: SoundCollection) -> AccessTier {
    max(track.accessTier, collection.accessTier)
  }

  /// Whether a collection as a whole reads as locked — the badge on its
  /// artwork. A free collection holding a member track is not locked; that
  /// track is.
  static func isLocked(_ collection: SoundCollection, member: AccessTier) -> Bool {
    guard !membership(member, reaches: collection.accessTier) else { return false }
    return collection.isLocked == true || !member.unlocks(collection.accessTier)
  }

  /// Whether one track is locked *within the collection it is played from* —
  /// so a free track inside a DEEP Supporter collection is locked by its
  /// collection.
  static func isLocked(
    _ track: SoundTrack,
    in collection: SoundCollection,
    member: AccessTier
  ) -> Bool {
    let needed = tier(of: track, in: collection)
    guard !membership(member, reaches: needed) else { return false }
    return track.isLocked == true || !member.unlocks(needed) || isLocked(collection, member: member)
  }

  /// Whether the server withheld this member track's audio. A track like
  /// that must never start: the player would load it and play silence. It
  /// happens to a member whose purchase the server hasn't heard about yet —
  /// unlocked on the store's word, still withheld by the server — and to
  /// content cached across a lapse. A free track without audio is fixture
  /// content, not a withholding, and is left to the player.
  static func isWithheld(_ track: SoundTrack, in collection: SoundCollection) -> Bool {
    guard track.audioURL == nil else { return false }
    return track.isLocked == true || collection.isLocked == true
      || tier(of: track, in: collection) != .free
  }

  /// Whether tapping this track may start it. Anything else opens the paywall.
  static func canStart(_ track: SoundTrack, in collection: SoundCollection, member: AccessTier) -> Bool {
    !isLocked(track, in: collection, member: member) && !isWithheld(track, in: collection)
  }

  /// The entries a queue may hold, in order: Play, Shuffle and a tapped row
  /// all queue these, so a run never carries on into a locked sound — or into
  /// one the server withheld.
  static func playable(_ entries: [SoundQueueEntry], member: AccessTier) -> [SoundQueueEntry] {
    entries.filter { canStart($0.track, in: $0.collection, member: member) }
  }

  /// The membership that would let a run of entries start, when none of them
  /// can: the lowest tier among those this member can't reach yet, so the
  /// paywall offers every plan that opens at least one of them. A run with
  /// nothing out of reach (no tracks, or only withheld audio) asks for
  /// `fallback`. Never less than a membership.
  static func requiredTier(
    toPlay entries: [SoundQueueEntry],
    member: AccessTier,
    fallback: AccessTier = .supporter
  ) -> AccessTier {
    let outOfReach = entries
      .map { tier(of: $0.track, in: $0.collection) }
      .filter { !member.unlocks($0) }
    return max(outOfReach.min() ?? fallback, .supporter)
  }

  /// The same for a whole collection: with nothing out of reach, the
  /// collection's own tier.
  static func requiredTier(toPlay collection: SoundCollection, member: AccessTier) -> AccessTier {
    requiredTier(toPlay: entries(of: collection), member: member, fallback: collection.accessTier)
  }

  // MARK: - Plants

  /// Whether a plant is locked for this member. The plant they are already
  /// growing never is — not even after a lapse: taking someone's garden away
  /// is a punishment, and only switching *to* a member plant needs the
  /// membership.
  static func isLocked(_ plant: Plant, growing growingID: String?, member: AccessTier) -> Bool {
    guard plant.id != growingID, !membership(member, reaches: plant.accessTier) else { return false }
    return plant.isLocked ?? !member.unlocks(plant.accessTier)
  }

  // MARK: - Growth Passport

  /// Whether the Growth Passport is locked for this member. The whole booklet
  /// is DEEP Premium; the server refuses its record to anyone else.
  static func isGrowthPassportLocked(member: AccessTier) -> Bool {
    !member.unlocks(.premium)
  }

  // MARK: - Queues

  /// A collection's tracks as playable queue entries.
  static func playable(_ collection: SoundCollection, member: AccessTier) -> [SoundQueueEntry] {
    playable(entries(of: collection), member: member)
  }

  /// A collection's tracks as queue entries, playable or not.
  static func entries(of collection: SoundCollection) -> [SoundQueueEntry] {
    collection.tracks.map { SoundQueueEntry(track: $0, collection: collection) }
  }

  // MARK: - The member's visual unlock

  /// Whether a membership opens this content outright, whatever the server's
  /// verdict says — the "never show a member a lock" rule. A listener with no
  /// membership has nothing to override the verdict with.
  private static func membership(_ member: AccessTier, reaches content: AccessTier) -> Bool {
    member != .free && member.unlocks(content)
  }
}
