import SwiftUI

/// One teacher's page inside a collection: their portrait in a halo, their
/// name and a few words about them, Play / Shuffle, then only their tracks
/// from that collection.
struct TeacherDetailView: View {
  @Environment(\.soundPlayer) private var player
  @Environment(\.premiumAccess) private var premiumAccess
  @Environment(\.playlistStore) private var playlistStore
  @Environment(\.openPaywall) private var openPaywall
  /// The teacher and the collection as they arrived from the collection page.
  let page: TeacherPage
  var bottomInset: CGFloat

  /// The collection re-fetched after the listener's DEEP Premium answer flipped.
  @State private var latest: SoundCollection?

  private var collection: SoundCollection { latest ?? page.collection }
  /// The fresh copy of the teacher once there is one; the arrived one if the
  /// re-fetch no longer names them.
  private var teacher: SoundTeacher {
    collection.teachers.first { $0.id == page.teacher.id } ?? page.teacher
  }
  private var tracks: [SoundTrack] { collection.tracks(by: page.teacher) }

  private var playback: CollectionPlayback {
    CollectionPlayback(
      collection: collection,
      tracks: tracks,
      member: premiumAccess.tier,
      player: player,
      openPaywall: openPaywall
    )
  }

  var body: some View {
    ScrollView(showsIndicators: false) {
      VStack(spacing: .rhythm) {
        header
        actions
        trackList
        Color.clear.frame(height: bottomInset)
      }
      .padding(.top, 12)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background { AtmosphereBackground() }
    .navigationTitle(Text(verbatim: teacher.name))
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(.hidden, for: .navigationBar)
    .refetchesOnPremiumChange(page.collection, into: $latest)
  }

  private var header: some View {
    VStack(spacing: 16) {
      TeacherPortrait(teacher: teacher, palette: collection.palette, diameter: 168)
        .shadow(color: Color.lavenderMist.opacity(0.35), radius: 28, x: 0, y: 16)

      VStack(spacing: 4) {
        Text(verbatim: teacher.name)
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
          .multilineTextAlignment(.center)
        if let bio = teacher.bio, !bio.isEmpty {
          Text(verbatim: bio)
            .font(DeepType.body)
            .foregroundStyle(.driftGrey)
            .multilineTextAlignment(.center)
        }
        Text("\(tracks.count) tracks, \(tracks.reduce(0) { $0 + $1.duration }.minutesString)")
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
      ForEach(Array(tracks.enumerated()), id: \.element.id) { pair in
        let (offset, track) = pair
        TrackRow(
          number: offset + 1,
          track: track,
          isCurrent: playback.isCurrent(track),
          isLocked: playback.isLocked(track),
          lockTier: playback.lockTier(track),
          isSaved: playlistStore.isSaved(track),
          save: { playlistStore.toggle(track, from: collection) }
        ) {
          playback.play(track)
        }
      }
    }
    .padding(.horizontal, .edge)
  }
}

#if DEBUG
#Preview("Teacher — portrait and bio") {
  let collection = SoundLibrary.deepTeacher[0]
  NavigationStack {
    TeacherDetailView(
      page: TeacherPage(collection: collection, teacher: collection.teachers[0]),
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .free)
  }
}

#Preview("Teacher — initial, free listener") {
  let collection = SoundLibrary.deepTeacher[0]
  NavigationStack {
    TeacherDetailView(
      page: TeacherPage(collection: collection, teacher: collection.teachers[1]),
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .free)
  }
}

#Preview("Teacher — member") {
  let collection = SoundLibrary.deepTeacher[0]
  NavigationStack {
    TeacherDetailView(
      page: TeacherPage(collection: collection, teacher: collection.teachers[1]),
      bottomInset: .rhythm
    )
    .environment(\.soundPlayer, MockSoundPlayer.idle)
    .environment(\.premiumAccess, .member)
  }
}
#endif
