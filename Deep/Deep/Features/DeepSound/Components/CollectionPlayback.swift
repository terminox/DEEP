import SwiftUI

/// Plays a run of one collection's tracks through the premium gate — the whole
/// collection on its page, one teacher's tracks on theirs. A locked sound, or
/// one whose audio the server withheld, opens the invitation instead of
/// starting, and a queue never carries on into one.
struct CollectionPlayback {
  let collection: SoundCollection
  /// The tracks this screen lists and plays, in order.
  let tracks: [SoundTrack]
  let member: AccessTier
  let player: any SoundPlaying
  let openPaywall: (PaywallSource) -> Void

  private var entries: [SoundQueueEntry] {
    tracks.map { SoundQueueEntry(track: $0, collection: collection) }
  }

  /// The tracks this listener can play, in order. Play, Shuffle and a tapped
  /// row all queue these.
  private var playable: [SoundQueueEntry] {
    PremiumGate.playable(entries, member: member)
  }

  func isLocked(_ track: SoundTrack) -> Bool {
    PremiumGate.isLocked(track, in: collection, member: member)
  }

  func lockTier(_ track: SoundTrack) -> AccessTier {
    PremiumGate.tier(of: track, in: collection)
  }

  func isCurrent(_ track: SoundTrack) -> Bool {
    player.collection?.id == collection.id && player.currentTrack?.id == track.id
  }

  /// Starts a tapped track, queueing the playable run from there.
  func play(_ track: SoundTrack) {
    if !PremiumGate.canStart(track, in: collection, member: member) {
      openPaywall(.lockedSound(lockTier(track)))
    } else {
      let queue = playable
      player.play(queue, at: queue.firstIndex { $0.track.id == track.id } ?? 0)
    }
  }

  /// Play sets off from the first track in order; Shuffle deals the whole run
  /// in a random order.
  func playAll(shuffled: Bool) {
    guard !tracks.isEmpty else { return }
    let queue = playable
    if queue.isEmpty {
      openPaywall(.lockedSound(
        PremiumGate.requiredTier(toPlay: entries, member: member, fallback: collection.accessTier)
      ))
    } else {
      player.play(queue, at: shuffled ? nil : 0, shuffled: shuffled)
    }
  }
}

extension View {
  /// Re-fetches `collection` whenever the listener's DEEP Premium answer flips
  /// after the screen arrived, writing the fresh copy into `latest`. The copy
  /// that arrived carries the server's verdicts (and its withheld audio) from
  /// before the flip.
  func refetchesOnPremiumChange(
    _ collection: SoundCollection,
    into latest: Binding<SoundCollection?>
  ) -> some View {
    modifier(PremiumRefetch(collectionID: collection.id, latest: latest))
  }
}

private struct PremiumRefetch: ViewModifier {
  @Environment(\.premiumAccess) private var premiumAccess
  @Environment(\.soundContentRepository) private var repository
  let collectionID: String
  @Binding var latest: SoundCollection?

  /// The content epoch this screen arrived on; re-fetching starts after it.
  @State private var arrivedOnEpoch: Int?

  func body(content: Content) -> some View {
    // Keyed on the epoch, so a newer change cancels an older re-fetch and its
    // answer — possibly from before the server agreed — can never land last.
    content.task(id: premiumAccess.contentEpoch) {
      let epoch = premiumAccess.contentEpoch
      guard let arrived = arrivedOnEpoch else {
        arrivedOnEpoch = epoch
        return
      }
      guard epoch != arrived else { return }
      // A failed fetch keeps the copy on screen. Locks still follow the new
      // answer: the gate never lets a stale verdict open a sound to a
      // listener without DEEP Premium.
      if let fresh = try? await repository.collection(id: collectionID), !Task.isCancelled {
        latest = fresh
      }
    }
  }
}
