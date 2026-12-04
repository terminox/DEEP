import Foundation

/// Decoded and checked once at the network boundary (`APIPassportRemote`);
/// everything past it trusts these types.
///
/// Empty history is a valid record, not an error: zero counts, no dates, no
/// causes, and possibly no plant at all.
struct GrowthPassport: Hashable {
  /// The language the server translated names into and froze them in. A
  /// printed passport is set in this language, whatever the app reads in now.
  let language: PassportLanguage
  let timeZone: String
  let holder: PassportHolder
  /// The selected plant first, then the rest in the order they were first grown.
  let plants: [PassportPlant]
  let practice: PassportPractice
  let pause: PassportPause
  let compassion: [PassportCause]
  let peaceMessages: PassportPeaceMessages

  var selectedPlant: PassportPlant? {
    plants.first(where: \.isSelected) ?? plants.first
  }

  var heartsSent: Int { compassion.reduce(0) { $0 + $1.hearts } }

  var stampCount: Int {
    let stages = plants.reduce(0) { $0 + $1.stages.filter(\.isReached).count }
    let journeys = [practice.sessions > 0, pause.attended > 0, peaceMessages.count > 0].filter { $0 }.count
    return stages + compassion.count + journeys
  }

  /// Computed, never fixed: a member
  /// growing three plants carries three Mind Garden leaves.
  var leaves: [PassportLeaf] {
    [.identity] + plants.map(PassportLeaf.garden) + [.compassion, .journeys, .closing]
  }
}

enum PassportLanguage: String, Hashable {
  case english = "en"
  case thai = "th"

  var locale: Locale {
    switch self {
    case .english: Locale(identifier: "en-US")
    case .thai: Locale(identifier: "th")
    }
  }
}

struct PassportHolder: Hashable {
  let name: String
  let memberSince: CalendarDay
}

struct PassportPlant: Hashable, Identifiable {
  let id: String
  let name: String
  let tagline: String
  let palette: ArtworkPalette
  let isSelected: Bool
  let sunlight: Int
  let nextThreshold: Int?
  let stages: [PassportStage]

  var currentStage: PassportStage? {
    stages.last(where: \.isReached) ?? stages.first
  }

  var nextStage: PassportStage? {
    stages.first { !$0.isReached }
  }

  var growthProgress: Double {
    guard let nextThreshold, let floor = currentStage?.sunlightRequired, nextThreshold > floor else { return 1 }
    return min(1, max(0, Double(sunlight - floor) / Double(nextThreshold - floor)))
  }
}

struct PassportStage: Hashable, Identifiable {
  let index: Int
  let name: String
  let sunlightRequired: Int
  let reach: Reach
  let artURL: URL?

  var id: Int { index }

  var isReached: Bool {
    if case .reached = reach { return true }
    return false
  }

  var reachedOn: CalendarDay? {
    if case .reached(let day) = reach { return day }
    return nil
  }

  /// A stage is either still ahead or reached; only a reached one can carry a
  /// date, and it may not (the ledger can fall short of a threshold).
  enum Reach: Hashable {
    case ahead
    case reached(on: CalendarDay?)
  }
}

struct PassportPractice: Hashable {
  let sessions: Int
  let minutes: Int
  let practiceDays: Int
  let firstSessionOn: CalendarDay?
}

struct PassportPause: Hashable {
  let attended: Int
  let firstOn: CalendarDay?
}

struct PassportCause: Hashable, Identifiable {
  let causeID: String
  let label: String
  let hearts: Int
  let firstGivenOn: CalendarDay?

  var id: String { causeID }

  /// Nil for an id the app does not know, which is drawn from `label` alone.
  var category: CompassionCategory? {
    CompassionLibrary.categories.first { $0.id == causeID }
  }
}

struct PassportPeaceMessages: Hashable {
  let count: Int
  let firstOn: CalendarDay?
}

// MARK: - Issues

struct PassportIssueReference: Hashable {
  let code: String
  let displayCode: String
  let verifyURL: URL
  let issuedAt: Date
}

/// A PDF is only ever drawn from one of these, never from the live record, so
/// print and verify page cannot disagree.
struct PassportIssue: Hashable {
  let reference: PassportIssueReference
  let passport: GrowthPassport
}

struct PassportSnapshot: Hashable {
  let passport: GrowthPassport
  let latestIssue: PassportIssueReference?
}

// MARK: - Leaves

enum PassportLeaf: Hashable, Identifiable {
  case identity
  case garden(PassportPlant)
  case compassion
  case journeys
  case closing

  var id: String {
    switch self {
    case .identity: "identity"
    case .garden(let plant): "garden-\(plant.id)"
    case .compassion: "compassion"
    case .journeys: "journeys"
    case .closing: "closing"
    }
  }
}
