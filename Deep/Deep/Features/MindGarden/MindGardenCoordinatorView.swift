import SwiftUI

/// Coordinator view for the Mind Garden flow — the business-specific composition
/// root. It owns navigation (home → DEEP Session threshold, the Growth Passport
/// card → the DEEP Premium invitation) and the presentations this flow raises
/// (the plant picker sheet, the Growth Passport full screen), and hosts the
/// home screen — nothing else.
///
/// Per the project's SwiftUI rules, a coordinator keeps styling to a minimum:
/// screen-level styling such as `AtmosphereBackground` and the full-bleed hero
/// live in the leaf screen (`MindGardenHomeView`) so they render in front of the
/// `NavigationStack` rather than being hidden behind it.
struct MindGardenCoordinatorView: View {
  @Environment(\.practiceStore) private var practice
  @Environment(\.gardenStore) private var gardenStore
  @Environment(\.premiumAccess) private var premiumAccess
  @State private var path = NavigationPath()
  /// The plant picker is raised, not pushed — a choice made beside the garden
  /// rather than a place you travel to.
  @State private var isPickingPlant = false
  /// The passport is an object you hold up close, so it takes the whole screen.
  @State private var isShowingPassport = false
  /// The paywall to push once the passport has finished closing.
  @State private var paywallAfterPassport: PaywallSource?

  var body: some View {
    NavigationStack(path: $path) {
      // Derived in body, so reading the journal's observable aggregates keeps
      // the garden live: a session finished anywhere regrows this screen.
      MindGardenHomeView(state: GardenState(practice: practice))
        .toolbar(.hidden, for: .navigationBar)
        .heroRefreshable {
          // One pull refreshes both truths — the journal and the garden.
          async let garden: Void = gardenStore.refresh()
          await practice.refresh()
          await garden
        }
        .navigationDestination(for: DeepSession.self) { session in
          DeepSessionIntroView(session: session)
        }
        // The paywall is a place you go, pushed the way DEEP Sound pushes it.
        .navigationDestination(for: PaywallSource.self) { source in
          PaywallView(source: source) { pop() }
            .toolbarVisibility(.hidden, for: .navigationBar)
        }
    }
    .sheet(isPresented: $isPickingPlant) { PlantPickerCoordinatorView() }
    // SwiftUI's own cover, not a UIKit presentation: it inherits this tab's
    // environment (stores, image loader, locale, premium answer), and hosted
    // SwiftUI buttons stay live in it.
    .fullScreenCover(isPresented: $isShowingPassport, onDismiss: pushPaywallAfterPassport) {
      GrowthPassportCoordinatorView()
    }
    // The plant catalogue carries the server's premium verdicts; a change in
    // the premium answer re-fetches it, picker open or not.
    .onChange(of: premiumAccess.contentEpoch) {
      Task { await gardenStore.reloadCatalog() }
    }
    .environment(\.openDeepSession, { session in path.append(session) })
    .environment(\.openPlantPicker, { isPickingPlant = true })
    .environment(\.openGrowthPassport, { isShowingPassport = true })
    .environment(\.openPaywall, { source in
      // From inside the passport (a lapse the server noticed first), the
      // cover steps aside so the invitation is seen.
      if isShowingPassport {
        paywallAfterPassport = source
        isShowingPassport = false
      } else {
        path.append(source)
      }
    })
    .preferredColorScheme(.light)
  }

  /// Pushing while the cover is still on screen would land the paywall behind it.
  private func pushPaywallAfterPassport() {
    guard let source = paywallAfterPassport else { return }
    paywallAfterPassport = nil
    path.append(source)
  }

  /// Steps back one screen — the paywall's way out, whichever way it ends.
  private func pop() {
    guard !path.isEmpty else { return }
    path.removeLast()
  }
}

extension EnvironmentValues {
  /// Raises the plant picker sheet. The coordinator injects the real
  /// presentation (mirroring `openDeepSession`); the growth card's quiet
  /// "Change" pill calls it from a plain `Button`, so all routing stays in the
  /// coordinator. The no-op default keeps previews hermetic.
  @Entry var openPlantPicker: () -> Void = {}

  /// Raises the Growth Passport over the garden. The coordinator injects the
  /// real presentation; the no-op default keeps previews hermetic.
  @Entry var openGrowthPassport: () -> Void = {}
}

#Preview("Mind Garden") {
  MindGardenCoordinatorView()
    .environment(\.practiceStore, MockPracticeStore())
    .environment(\.gardenStore, .sample)
}

#Preview("Mind Garden — Fresh") {
  MindGardenCoordinatorView()
    .environment(\.practiceStore, MockPracticeStore.fresh)
    .environment(\.gardenStore, .fresh)
}

#if DEBUG
#Preview("Mind Garden — lapsed, growing a premium plant") {
  // The plant stays theirs: no badge, no lock, still growing.
  MindGardenCoordinatorView()
    .environment(\.practiceStore, MockPracticeStore())
    .environment(\.gardenStore, .lapsedGrowingPremium)
    .environment(\.premiumAccess, .free)
}
#endif
