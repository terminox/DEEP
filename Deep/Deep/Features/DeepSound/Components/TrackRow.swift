import SwiftUI

/// One numbered sound in a track list — a collection's page and a teacher's.
struct TrackRow: View {
  let number: Int
  let track: SoundTrack
  let isCurrent: Bool
  /// Who leads it, as a small caption under the title. `nil` shows none.
  var teacherName: String? = nil
  var isLocked: Bool = false
  /// The membership that opens it, for what the lock says aloud.
  var lockTier: AccessTier = .premium
  /// Whether this sound is already in the listener's playlist — the long-press
  /// menu is the only place a collection offers to save one, so the row itself
  /// stays as quiet as it was.
  var isSaved: Bool = false
  var save: () -> Void = {}
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 16) {
        Text(verbatim: "\(number)")
          .font(DeepType.body)
          .monospacedDigit()
          .foregroundStyle(.driftGrey)
          .frame(width: 24, alignment: .center)
        VStack(alignment: .leading, spacing: 2) {
          Text(track.title)
            .font(DeepType.body.weight(isCurrent ? .semibold : .regular))
            .foregroundStyle(isCurrent ? .lavenderMist : .deepPlum)
            .lineLimit(1)
          if let teacherName {
            Text(verbatim: teacherName)
              .font(DeepType.caption)
              .foregroundStyle(.driftGrey)
              .lineLimit(1)
          }
        }
        // A Spacer here would bid against this column and truncate titles that
        // had room; a greedy frame lets the text take what it needs.
        .frame(maxWidth: .infinity, alignment: .leading)
        if isLocked {
          PremiumLockBadge(diameter: 22, tier: lockTier)
            .transition(.opacity)
        }
        Text(track.duration.clockString)
          .font(DeepType.caption)
          .monospacedDigit()
          .foregroundStyle(.driftGrey)
      }
      .padding(.vertical, teacherName == nil ? 14 : 10)
      .contentShape(Rectangle())
      .animation(.settle, value: isLocked)
    }
    .buttonStyle(.softPress)
    .contextMenu {
      Button(action: save) {
        Label(
          isSaved ? "Remove from playlist" : "Save to playlist",
          systemImage: isSaved ? "bookmark.slash" : "bookmark"
        )
      }
    }
  }
}

#if DEBUG
#Preview("Track rows") {
  let collection = SoundLibrary.deepTeacher[0]
  ZStack {
    AtmosphereBackground()
    VStack(spacing: 0) {
      ForEach(Array(collection.tracks.enumerated()), id: \.element.id) { pair in
        TrackRow(
          number: pair.offset + 1,
          track: pair.element,
          isCurrent: pair.offset == 1,
          teacherName: collection.teacher(for: pair.element)?.name,
          isLocked: pair.offset == 3
        ) {}
      }
      TrackRow(number: 5, track: SoundLibrary.sleep[0].tracks[0], isCurrent: false) {}
    }
    .padding(.horizontal, .edge)
  }
}
#endif
