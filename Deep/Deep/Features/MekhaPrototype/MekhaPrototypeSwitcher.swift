#if DEBUG
import DialKit
import SwiftUI

// PROTOTYPE, throwaway. Mounts the DialKit panel over a screen.

private struct MekhaTuningPanel: View {
  @Bindable private var prototype = MekhaPrototype.shared

  var body: some View {
    DialRoot(
      position: .topRight,
      storageID: "deep.mekha",
      showsFAB: true,
      isPresented: $prototype.isTuning
    )
  }
}

/// Lifts the tuned card clear of the open panel, with room to scroll past it.
private struct MekhaTuningRoom: ViewModifier {
  let cardOffset: CGFloat
  @State private var position = ScrollPosition()

  func body(content: Content) -> some View {
    let isTuning = MekhaPrototype.shared.isTuning
    content
      .contentMargins(.bottom, isTuning ? 420 : 0, for: .scrollContent)
      .scrollPosition($position)
      .onChange(of: isTuning, initial: true) { _, isTuning in
        guard isTuning else { return }
        withAnimation(.exhale) { position.scrollTo(y: cardOffset) }
      }
  }
}

extension View {
  func mekhaSwitcher() -> some View {
    overlay {
      if !MekhaPrototype.shared.hidesSwitcher { MekhaTuningPanel() }
    }
  }

  func mekhaTuningRoom(cardOffset: CGFloat) -> some View {
    modifier(MekhaTuningRoom(cardOffset: cardOffset))
  }
}

#Preview("Tuning panel") {
  AtmosphereBackground().mekhaSwitcher()
}
#endif
