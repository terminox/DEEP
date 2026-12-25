import Foundation

/// What was shared, and so where its link lands.
enum InviteDestination: String, Codable, CaseIterable, Identifiable {
  /// The DEEP Session start screen.
  case session
  /// The friend's own Mind Garden, never the sender's.
  case garden
  /// The Home tab.
  case home

  var id: Self { self }
}

/// The eight characters that say whose invite this is. Holds only the stored
/// form, so two codes typed differently still compare equal.
struct InviteCode: Hashable, Codable {
  static let length = 8

  private static let alphabet = Set("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

  let value: String

  /// Reads a code the way the server does (`lib/shortCode.ts`): case, hyphens
  /// and spaces are ignored, and I, L and O read as the digits they resemble.
  init?(_ typed: String) {
    let value = typed.uppercased().compactMap { character -> Character? in
      switch character {
      case "-": nil
      case "I", "L": "1"
      case "O": "0"
      case _ where character.isWhitespace: nil
      default: character
      }
    }
    guard value.count == Self.length, value.allSatisfy(Self.alphabet.contains) else { return nil }
    self.value = String(value)
  }

  /// "K7M2Q9XH" → "K7M2-Q9XH".
  var display: String {
    "\(value.prefix(4))-\(value.dropFirst(4))"
  }
}

/// `https://deeppeace.space/invite/<destination>/<CODE>`. The code is optional:
/// sharing never waits on the network, so a link can go out without one and
/// still open the right place.
struct InviteLink: Equatable {
  let destination: InviteDestination
  let code: InviteCode?

  /// What `InviteURL` ships as, for a build that somehow lacks the key — the
  /// same reasoning as `LegalLinks.placeholder`.
  static let basePlaceholder = URL(string: "https://deeppeace.space/invite")!

  init(destination: InviteDestination, code: InviteCode? = nil) {
    self.destination = destination
    self.code = code
  }

  /// Nil unless `url` is under `baseURL`. A destination this build doesn't know
  /// opens Home, and a damaged code is dropped, so an odd invite still opens
  /// the app somewhere sensible.
  init?(url: URL, baseURL: URL) {
    guard url.scheme?.lowercased() == "https",
          let host = url.host()?.lowercased(),
          host == baseURL.host()?.lowercased()
    else { return nil }

    let base = baseURL.pathComponents
    let parts = url.pathComponents
    guard parts.count > base.count, parts.starts(with: base) else { return nil }

    let rest = parts.dropFirst(base.count)
    self.destination = rest.first.flatMap(InviteDestination.init(rawValue:)) ?? .home
    self.code = rest.dropFirst().first.flatMap(InviteCode.init)
  }

  /// Reads whatever the clipboard held: a whole invite link, or a bare code.
  init?(pasted text: String, baseURL: URL) {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if let url = URL(string: text), let link = InviteLink(url: url, baseURL: baseURL) {
      self = link
    } else if let code = InviteCode(text) {
      self.init(destination: .home, code: code)
    } else {
      return nil
    }
  }

  func url(from baseURL: URL) -> URL {
    let page = baseURL.appending(path: destination.rawValue)
    return code.map { page.appending(path: $0.value) } ?? page
  }
}
