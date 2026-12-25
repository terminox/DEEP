#if DEBUG
import DialKit
import SwiftUI

// PROTOTYPE, throwaway. Round 2, Home only: which background and which framing of
// Mekha should the DEEP Session card use? A variant is a recipe for these dials.

enum MekhaHomeVariant: String, CaseIterable, Codable {
  case today, b0, b1, b2, b3, b4, b5, c1, c2

  var label: String {
    switch self {
    case .today: "Today"
    case .b0: "B0 Original"
    case .b1: "B1 Rising"
    case .b2: "B2 Leaning in"
    case .b3: "B3 Close-up"
    case .b4: "B4 In the clouds"
    case .b5: "B5 Other side"
    case .c1: "C1 Peeking over"
    case .c2: "C2 On the play button"
    }
  }

  /// What Garden and Compassion show, which still carry round 1.
  var family: MekhaVariant {
    switch self {
    case .today: .today
    case .b0, .b1, .b2, .b3, .b4, .b5: .skies
    case .c1, .c2: .perch
    }
  }

  var scene: (position: MekhaPosition, backdrop: MekhaBackdrop) {
    switch self {
    case .today, .b0, .c1, .c2: (.seated, .dusk)
    case .b1: (.rising, .painted)
    case .b2: (.leaning, .dusk)
    case .b3: (.closeUp, .morning)
    case .b4: (.clouds, .night)
    case .b5: (.otherSide, .rings)
    }
  }

  func stepped(by offset: Int) -> Self {
    let all = Self.allCases
    let index = all.firstIndex(of: self) ?? 0
    return all[(index + offset + all.count) % all.count]
  }
}

enum MekhaBackdrop: String, CaseIterable, Codable {
  case dusk, painted, night, morning, rings

  var label: String {
    switch self {
    case .dusk: "Dusk"
    case .painted: "Painted sky"
    case .night: "Moonlit night"
    case .morning: "Pale morning"
    case .rings: "Breathing rings"
    }
  }

  /// Pale backdrops carry plum words, deep ones white.
  var isPale: Bool { self == .painted || self == .morning }

  var defaultScrim: Double {
    switch self {
    case .dusk: 0.55
    case .painted: 0.4
    case .night: 0.2
    case .morning: 0.3
    case .rings: 0.6
    }
  }
}

enum MekhaPosition: String, CaseIterable, Codable {
  case seated, rising, leaning, closeUp, clouds, otherSide

  var label: String {
    switch self {
    case .seated: "Seated right"
    case .rising: "Rising from below"
    case .leaning: "Leaning in"
    case .closeUp: "Close-up"
    case .clouds: "Behind clouds"
    case .otherSide: "Seated left"
    }
  }

  var framing: MekhaFraming {
    switch self {
    case .seated: MekhaFraming(size: 154, inset: 84, lift: 12)
    case .rising: MekhaFraming(size: 200, inset: 102, lift: -70)
    case .leaning: MekhaFraming(size: 204, inset: 46, lift: -36, tilt: -12)
    case .closeUp: MekhaFraming(size: 270, inset: 68, lift: -70)
    case .clouds: MekhaFraming(size: 176, inset: 92, lift: -10)
    case .otherSide: MekhaFraming(size: 146, inset: 82, lift: 12)
    }
  }
}

/// Where Mekha sits in the card, in points. `inset` runs from the card's side to
/// Mekha's centre, `lift` from its bottom edge to Mekha's feet.
struct MekhaFraming: Codable, Equatable {
  var size: Double
  var inset: Double
  var lift: Double
  var tilt = 0.0
}

struct MekhaMotion: Codable, Equatable {
  var isOn = true
  var breath = 0.035
  var sway = 4.0
}

struct MekhaDials: Codable, Equatable {
  var variant = MekhaHomeVariant.b1
  var backdrop = MekhaBackdrop.painted
  var position = MekhaPosition.rising
  var pose = MekhaPose.calm
  var framing = MekhaPosition.rising.framing
  var mirrored = false
  var cardHeight = 184.0
  var scrim = 0.4
  var clouds = 0.7
  var motion = MekhaMotion()

  var perchSize = 98.0
  /// From the card's trailing edge to Mekha's centre.
  var perchInset = 98.0
  /// How much of Mekha shows above the card's edge.
  var perchPeek = 0.6

  var screen = MekhaScreen.home
  var day = MekhaDay.inProgress

  static func recipe(_ variant: MekhaHomeVariant, screen: MekhaScreen = .home, day: MekhaDay = .inProgress) -> Self {
    var dials = Self(variant: variant, screen: screen, day: day)
    let scene = variant.scene
    dials.position = scene.position
    dials.framing = scene.position.framing
    dials.backdrop = scene.backdrop
    dials.scrim = scene.backdrop.defaultScrim
    switch variant {
    case .c1:
      dials.pose = .point
    case .c2:
      dials.perchSize = 68
      dials.perchInset = 48
    default:
      break
    }
    return dials
  }

  /// Picking a variant, position or backdrop also brings the values that suit it.
  func settled(after old: Self) -> Self {
    if variant != old.variant { return .recipe(variant, screen: screen, day: day) }
    var next = self
    if position != old.position { next.framing = position.framing }
    if backdrop != old.backdrop { next.scrim = backdrop.defaultScrim }
    return next
  }

  // DialKit's picker edits strings.
  private static func bridged<Value: RawRepresentable<String>>(_ raw: String, _ current: Value) -> Value {
    Value(rawValue: raw) ?? current
  }
  var variantID: String {
    get { variant.rawValue }
    set { variant = Self.bridged(newValue, variant) }
  }
  var backdropID: String {
    get { backdrop.rawValue }
    set { backdrop = Self.bridged(newValue, backdrop) }
  }
  var positionID: String {
    get { position.rawValue }
    set { position = Self.bridged(newValue, position) }
  }
  var poseID: String {
    get { pose.rawValue }
    set { pose = Self.bridged(newValue, pose) }
  }
  var screenID: String {
    get { screen.rawValue }
    set { screen = Self.bridged(newValue, screen) }
  }
  var dayID: String {
    get { day.rawValue }
    set { day = Self.bridged(newValue, day) }
  }

  static func controls(isHarness: Bool) -> [DialControl<Self>] {
    let preview: [DialControl<Self>] = isHarness ? [
      .group("preview", label: "Preview", collapsed: true, children: [
        .select("screen", keyPath: \.screenID, label: "Screen",
                options: MekhaScreen.allCases.map { DialOption($0.rawValue, label: $0.rawValue.capitalized) }),
        .select("day", keyPath: \.dayID, label: "Day",
                options: MekhaDay.allCases.map { DialOption($0.rawValue, label: $0.title) })
      ])
    ] : []
    return [
      .select("variant", keyPath: \.variantID, label: "Variant",
              options: MekhaHomeVariant.allCases.map { DialOption($0.rawValue, label: $0.label) }),
      .action("next", label: "Next variant"),
      .action("previous", label: "Previous variant"),
      .group("scene", label: "B: scene", children: [
        .select("backdrop", keyPath: \.backdropID, label: "Background",
                options: MekhaBackdrop.allCases.map { DialOption($0.rawValue, label: $0.label) }),
        .select("position", keyPath: \.positionID, label: "Position",
                options: MekhaPosition.allCases.map { DialOption($0.rawValue, label: $0.label) }),
        .slider("cardHeight", keyPath: \.cardHeight, label: "Card height", range: 134...260, step: 2, unit: "pt"),
        .slider("scrim", keyPath: \.scrim, label: "Text scrim", range: 0...1, step: 0.05),
        .slider("clouds", keyPath: \.clouds, label: "Drawn clouds", range: 0...1, step: 0.05)
      ]),
      .group("mekha", label: "B: Mekha", children: [
        .slider("size", keyPath: \.framing.size, label: "Size", range: 60...400, step: 2, unit: "pt"),
        .slider("inset", keyPath: \.framing.inset, label: "In from the side", range: -80...300, step: 2, unit: "pt"),
        .slider("lift", keyPath: \.framing.lift, label: "Up and down", range: -240...120, step: 2, unit: "pt"),
        .slider("tilt", keyPath: \.framing.tilt, label: "Tilt", range: -40...40, step: 1, unit: "°")
      ]),
      .group("perch", label: "C: Mekha", collapsed: true, children: [
        .slider("perchSize", keyPath: \.perchSize, label: "Size", range: 40...180, step: 2, unit: "pt"),
        .slider("perchInset", keyPath: \.perchInset, label: "Along the edge", range: 20...340, step: 2, unit: "pt"),
        .slider("perchPeek", keyPath: \.perchPeek, label: "C1 peek", range: 0.2...1, step: 0.02)
      ]),
      .group("character", label: "Pose and motion", collapsed: true, children: [
        .select("pose", keyPath: \.poseID, label: "Pose",
                options: MekhaPose.allCases.map { DialOption($0.rawValue, label: $0.rawValue.capitalized) }),
        .toggle("mirrored", keyPath: \.mirrored, label: "Face the other way"),
        .toggle("moves", keyPath: \.motion.isOn, label: "Breathing"),
        .slider("breath", keyPath: \.motion.breath, label: "Breath depth", range: 0...0.15, step: 0.005),
        .slider("sway", keyPath: \.motion.sway, label: "Sprout sway", range: 0...20, step: 1, unit: "°")
      ])
    ] + preview + [.action("reset", label: "Reset this variant")]
  }
}
#endif
