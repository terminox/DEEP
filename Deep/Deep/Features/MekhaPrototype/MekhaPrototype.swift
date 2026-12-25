#if DEBUG
import Combine
import DialKit
import SwiftUI

// PROTOTYPE, throwaway. How should Mekha live in DEEP's cards? Tuned live from a
// DialKit panel, or opened with `-mekhaPrototype today|B0…B5|C1|C2`.
//
// `-mekhaScreen home|garden|compassion` and `-mekhaState firstDay|inProgress|fullDay`
// choose what the no-login harness opens on. `-mekhaBackdrop` and `-mekhaPosition`
// override the recipe; `-hidePrototypeSwitcher YES` clears the panel for screenshots.
// `-mekhaVariant B4` picks the variant in the signed-in app instead of the harness.

/// The three families every card can answer to. Home refines them in `MekhaHomeVariant`.
enum MekhaVariant {
  case today, skies, perch
}

enum MekhaScreen: String, CaseIterable, Identifiable, Codable {
  case home, garden, compassion
  var id: Self { self }
}

enum MekhaDay: String, CaseIterable, Identifiable, Codable {
  case firstDay, inProgress, fullDay

  var id: Self { self }

  var title: String {
    switch self {
    case .firstDay: "First day"
    case .inProgress: "In progress"
    case .fullDay: "Full day"
    }
  }
}

/// One shared selection rather than an environment value: UIKit hosts each tab
/// separately, so an environment value would need threading through the shell.
/// Holds the panel for the app's lifetime too; one owned by a view can be torn
/// down mid-update, and DialKit then aborts the app.
@Observable
final class MekhaPrototype {
  static let shared = MekhaPrototype()

  private(set) var dials: MekhaDials
  var isTuning: Bool
  let isHarness: Bool
  let hidesSwitcher: Bool

  @ObservationIgnored private let panel: DialPanelState<MekhaDials>
  @ObservationIgnored private var mirror: AnyCancellable?

  var variant: MekhaVariant { dials.variant.family }

  private init(defaults: UserDefaults = .standard) {
    let argument = defaults.string(forKey: "mekhaPrototype")
    let isHarness = argument != nil
    var dials = MekhaDials.recipe(
      (argument ?? defaults.string(forKey: "mekhaVariant"))
        .flatMap { MekhaHomeVariant(rawValue: $0.lowercased()) } ?? .b1,
      screen: defaults.string(forKey: "mekhaScreen").flatMap(MekhaScreen.init) ?? .home,
      day: defaults.string(forKey: "mekhaState").flatMap(MekhaDay.init) ?? .inProgress
    )
    if let position = defaults.string(forKey: "mekhaPosition").flatMap(MekhaPosition.init) {
      dials.position = position
      dials.framing = position.framing
    }
    if let backdrop = defaults.string(forKey: "mekhaBackdrop").flatMap(MekhaBackdrop.init) {
      dials.backdrop = backdrop
      dials.scrim = backdrop.defaultScrim
    }
    self.isHarness = isHarness
    self.dials = dials
    hidesSwitcher = defaults.bool(forKey: "hidePrototypeSwitcher")
    isTuning = defaults.bool(forKey: "mekhaTuning")
    panel = DialPanelState(
      name: "Mekha",
      initial: dials,
      controls: MekhaDials.controls(isHarness: isHarness),
      onAction: { action in MainActor.assumeIsolated { MekhaPrototype.shared.perform(action) } }
    )
    self.dials = panel.values
    mirror = panel.$values.dropFirst().sink { [weak self] values in
      MainActor.assumeIsolated { self?.receive(values) }
    }
  }

  private func receive(_ values: MekhaDials) {
    guard values != dials else { return }
    let settled = values.settled(after: dials)
    dials = settled
    guard settled != values else { return }
    // `$values` fires before the panel has stored the edit.
    Task { panel.updateValues { $0 = settled } }
  }

  private func perform(_ action: String) {
    let next: MekhaHomeVariant
    switch action {
    case "next": next = dials.variant.stepped(by: 1)
    case "previous": next = dials.variant.stepped(by: -1)
    case "reset": next = dials.variant
    default: return
    }
    panel.updateValues { $0 = .recipe(next, screen: dials.screen, day: dials.day) }
  }
}
#endif
