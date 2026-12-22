import SwiftUI

enum YouSubtab: CaseIterable, Hashable {
  case mood
  case playlist
  case friends

  var title: LocalizedStringKey {
    switch self {
    case .mood: "Mood"
    case .playlist: "Playlist"
    case .friends: "Friends"
    }
  }
}

/// The chosen pill wears `DeepChip`'s resting surface; the other sinks to the
/// translucent white of `DonateHeartsView`'s unchosen amounts. Not `DeepChip`
/// itself: its gradient fill marks a word picked *into* something,
/// and here nothing is being picked into, only where to look.
struct YouSubtabPicker: View {
  @Binding var selection: YouSubtab

  var body: some View {
    ViewThatFits(in: .horizontal) {
      pills
      // Large text can make the row wider than the screen.
      ScrollView(.horizontal) { pills }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
    .sensoryFeedback(.selection, trigger: selection)
  }

  private var pills: some View {
    HStack(spacing: 8) {
      ForEach(YouSubtab.allCases, id: \.self) { subtab in
        pill(subtab)
      }
    }
  }

  private func pill(_ subtab: YouSubtab) -> some View {
    let isSelected = selection == subtab
    return Button {
      withAnimation(.exhale) { selection = subtab }
    } label: {
      Text(subtab.title)
        .lineLimit(1)
        .fixedSize()
        .font(DeepType.body.weight(isSelected ? .medium : .regular))
        .foregroundStyle(isSelected ? Color.deepPlum : Color.driftGrey)
        .padding(.horizontal, 16)
        .padding(.vertical, 8.5)
        .background(
          Capsule().fill(.white.opacity(isSelected ? 0.75 : 0.38))
        )
        .overlay(
          Capsule().strokeBorder(.white.opacity(isSelected ? 0.6 : 0), lineWidth: 0.5)
        )
    }
    .buttonStyle(.softPress)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

#Preview("You subtab pills") {
  @Previewable @State var selection = YouSubtab.mood
  ZStack {
    AtmosphereBackground()
    YouSubtabPicker(selection: $selection)
  }
}

#Preview("You subtab pills — Thai, large type") {
  @Previewable @State var selection = YouSubtab.mood
  YouSubtabPicker(selection: $selection)
    .padding(.horizontal, .edge)
    .environment(\.locale, Locale(identifier: "th"))
    .environment(\.dynamicTypeSize, .accessibility2)
}
