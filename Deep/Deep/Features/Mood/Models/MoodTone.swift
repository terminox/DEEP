import SwiftUI

/// How a day felt, as a colour. Five, in this order, and never a score: the
/// app never ranks, counts or averages them, so nothing here is comparable.
enum MoodTone: String, CaseIterable, Codable, Sendable {
  case heavy
  case tender
  case steady
  case light
  case bright

  /// Each tone is one of the palette's own pastels, so a month of them reads as
  /// the rest of DEEP does.
  var color: Color {
    switch self {
    case .heavy: .irisDusk
    case .tender: .lavenderMist
    case .steady: .softLilac
    case .light: .blushPowder
    case .bright: .peachCloud
    }
  }

  var name: String {
    switch self {
    case .heavy: String(localized: "Heavy", bundle: .app, locale: .app)
    case .tender: String(localized: "Tender", bundle: .app, locale: .app)
    case .steady: String(localized: "Steady", bundle: .app, locale: .app)
    case .light: String(localized: "Light", bundle: .app, locale: .app)
    case .bright: String(localized: "Bright", bundle: .app, locale: .app)
    }
  }

  /// A whole sentence per tone rather than an interpolated adjective: Thai, and
  /// most languages, do not build this line the way English does.
  var todayLine: String {
    switch self {
    case .heavy: String(localized: "Today feels heavy", bundle: .app, locale: .app)
    case .tender: String(localized: "Today feels tender", bundle: .app, locale: .app)
    case .steady: String(localized: "Today feels steady", bundle: .app, locale: .app)
    case .light: String(localized: "Today feels light", bundle: .app, locale: .app)
    case .bright: String(localized: "Today feels bright", bundle: .app, locale: .app)
    }
  }
}
