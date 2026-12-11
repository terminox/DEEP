import SwiftUI

/// The album-style detail page: a large header with artwork, title, metadata,
/// Play / Shuffle actions, then the track list. A collection with teachers
/// shows their portraits above the list, and each row names its teacher.
struct CollectionDetailView: View {
  @Environment(\.soundPlayer) private var player
  @Environment(\.premiumAccess) private var premiumAccess
  @Environment(\.playlistStore) private var playlistStore
  @Environment(\.openPaywall) private var openPaywall
  /// The collection as it arrived from the screen that opened it.
  let collection: SoundCollection
  var bottomInset: CGFloat

  /// The collection re-fetched after the listener's DEEP Premium answer
  /// flipped — the copy that arrived carries the server's verdicts (and its
  /// withheld audio) from before the flip.
  @State private var latest: SoundCollection?

  /// What this screen shows and plays: the fresh copy once there is one.
  private var current: SoundCollection { latest ?? collection }

  private var playback: CollectionPlayback {
    CollectionPlayback(
      collection: current,
      tracks: current.tracks,
      member: premiumAccess.tier,
      player: player,
      openPaywall: openPaywall
    )
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: .rhythm) {
        artworkHeader
        actions
        if current.teachers.isEmpty {
          trackList
        } else {
          TeacherShelf(collection: current)
          VStack(alignment: .leading, spacing: 6) {
            Text("All sessions")
              .font(DeepType.sectionTitle)
              .foregroundStyle(.deepPlum)
              .padding(.horizontal, .edge)
            trackList
          }
        }
        Color.clear.frame(height: bottomInset)
      }
      .padding(.top, 12)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background { AtmosphereBackground() }
    .navigationTitle(current.title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(.hidden, for: .navigationBar)
    .refetchesOnPremiumChange(collection, into: $latest)
  }

  private var artworkHeader: some View {
    VStack(spacing: 16) {
      SoundArtwork(palette: current.palette, imageURL: current.imageURL, cornerRadius: 24)
        .frame(width: 220, height: 220)
        .shadow(color: Color.lavenderMist.opacity(0.35), radius: 28, x: 0, y: 16)

      VStack(spacing: 4) {
        Text(current.title)
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
          .multilineTextAlignment(.center)
        Text(current.subtitle)
          .font(DeepType.body)
          .foregroundStyle(.driftGrey)
          .multilineTextAlignment(.center)
        Text("\(current.trackCount) tracks, \(current.totalDuration.minutesString)")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .padding(.top, 2)
      }
    }
    .padding(.horizontal, .edge)
  }

  private var actions: some View {
    HStack(spacing: 12) {
      SoundActionButton(title: "Play", systemName: "play.fill") {
        playback.playAll(shuffled: false)
      }
      SoundActionButton(title: "Shuffle", systemName: "shuffle") {
        playback.playAll(shuffled: true)
      }
    }
    .padding(.horizontal, .edge)
  }

  private var trackList: some View {
    VStack(spacing: 0) {
      ForEach(Array(current.tracks.enumerated()), id: \.element.id) { pair in
        let (offset, track) = pair
        TrackRow(
          number: offset + 1,
          track: track,
          isCurrent: playback.isCurrent(track),
          teacherName: current.teacher(for: track)?.name,
          isLocked: playback.isLocked(track),
          lockTier: playback.lockTier(track),
          isSaved: playlistStore.isSaved(track),
          save: { playlistStore.toggle(track, from: current) }
        ) {
          playback.play(track)
        }
      }
    }
    .padding(.horizontal, .edge)
  }
}

#if DEBUG
#Preview("Collection Detail") {
  NavigationStack {
    CollectionDetailView(
      collection: SoundLibrary.sleep[0],
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .free)
  }
}

#Preview("Collection Detail — locked") {
  NavigationStack {
    CollectionDetailView(
      collection: SoundLibrary.premiumSample,
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .free)
  }
}

#Preview("Collection Detail — teachers") {
  NavigationStack {
    CollectionDetailView(
      collection: SoundLibrary.deepTeacher[0],
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .free)
  }
}

#Preview("Collection Detail — member") {
  NavigationStack {
    CollectionDetailView(
      collection: SoundLibrary.premiumSample,
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .member)
  }
}
#endif
