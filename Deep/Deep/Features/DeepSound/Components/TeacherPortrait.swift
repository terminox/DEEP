import SwiftUI

/// A teacher's round portrait seated in a soft halo — the ring the app's other
/// portraits wear (`CompassionRing`), glowing in the collection's palette.
/// With no photo it draws the palette and the teacher's initial.
struct TeacherPortrait: View {
  let teacher: SoundTeacher
  let palette: ArtworkPalette
  /// The whole form, halo included.
  var diameter: CGFloat = 76

  private var ringWidth: CGFloat { max(2.5, diameter * 0.04) }
  private var ringGap: CGFloat { max(3.5, diameter * 0.05) }
  private var portraitDiameter: CGFloat { diameter - 2 * (ringGap + ringWidth) }

  var body: some View {
    ZStack {
      CompassionRing(
        segments: [RingSegment(share: 1, colors: palette.colors)],
        lineWidth: ringWidth,
        gap: 0
      )
      ArtworkImage(
        url: teacher.imageURL,
        colors: palette.colors,
        cornerRadius: portraitDiameter / 2,
        bordered: false
      )
      .overlay {
        if teacher.imageURL == nil {
          Text(verbatim: teacher.initial)
            .font(.system(size: portraitDiameter * 0.42, weight: .light, design: .serif))
            .foregroundStyle(.white.opacity(0.9))
        }
      }
      .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
      .frame(width: portraitDiameter, height: portraitDiameter)
    }
    .frame(width: diameter, height: diameter)
    .accessibilityHidden(true)
  }
}

private extension SoundTeacher {
  /// The first letter of their name, past an honorific like "V." — so
  /// "V. Nick" reads N, not V.
  var initial: String {
    let words = name.split(separator: " ")
    let word = words.first { !$0.hasSuffix(".") } ?? words.first ?? ""
    return word.first.map { String($0).uppercased() } ?? ""
  }
}

/// A collection's teachers: a labelled row of portraits, each opening that
/// teacher's page through the coordinator's `openTeacher`.
struct TeacherShelf: View {
  @Environment(\.openTeacher) private var openTeacher
  let collection: SoundCollection

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Teachers")
        .font(DeepType.sectionTitle)
        .foregroundStyle(.deepPlum)
        .padding(.horizontal, .edge)

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(alignment: .top, spacing: 18) {
          ForEach(collection.teachers) { teacher in
            Button {
              openTeacher(TeacherPage(collection: collection, teacher: teacher))
            } label: {
              VStack(spacing: 8) {
                TeacherPortrait(teacher: teacher, palette: collection.palette)
                Text(verbatim: teacher.name)
                  .font(DeepType.caption)
                  .foregroundStyle(.deepPlum)
                  .lineLimit(2)
                  .multilineTextAlignment(.center)
                  .frame(width: 84)
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.softPress)
            .accessibilityLabel(Text(verbatim: teacher.name))
            .accessibilityHint("Shows this teacher's sessions")
          }
        }
        .padding(.horizontal, .edge)
      }
      .scrollClipDisabled()
    }
  }
}

#if DEBUG
#Preview("Teacher portraits") {
  let collection = SoundLibrary.deepTeacher[0]
  ZStack {
    AtmosphereBackground()
    VStack(spacing: .rhythm) {
      TeacherShelf(collection: collection)
      HStack(spacing: 24) {
        ForEach(collection.teachers) { teacher in
          TeacherPortrait(teacher: teacher, palette: collection.palette, diameter: 140)
        }
      }
    }
  }
}
#endif
