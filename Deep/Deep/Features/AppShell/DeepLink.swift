import Foundation
import Observation

/// A place in the app that a link from outside can open. Universal links on
/// `deeppeace.space` arrive here (the domain is claimed in
/// `Config/Deep.entitlements` and proven by the web's
/// `apple-app-site-association`); anything that isn't one of these is ignored.
enum DeepLink: Equatable {
  /// Fuku's Lounge, the link the lounge's own share pill sends.
  case fukuLounge

  /// What `LoungeURL` ships as, for a build that somehow lacks the key — the
  /// same reasoning as `LegalLinks.placeholder`.
  static let loungePlaceholder = URL(string: "https://deeppeace.space/lounge")!

  /// Reads `url` against the lounge link the build shares. Only that link
  /// matches: same host, same path with or without a trailing slash. The query
  /// and fragment are ignored, so a link a messenger has tagged still opens.
  init?(url: URL, loungeURL: URL) {
    guard url.scheme?.lowercased() == "https",
          let host = url.host()?.lowercased(),
          host == loungeURL.host()?.lowercased(),
          Self.trimmed(url.path()) == Self.trimmed(loungeURL.path())
    else { return nil }
    self = .fukuLounge
  }

  private static func trimmed(_ path: String) -> String {
    path.hasSuffix("/") ? String(path.dropLast()) : path
  }
}

/// Holds the one link the app was opened with until the shell can follow it.
///
/// A link can land before the app knows who is using it: on a cold launch
/// `AppRootView` is still restoring the session. So the link waits here, and
/// whoever settles the question either follows it (`MainTabController`, once
/// the signed-in shell is up) or drops it (`AppRootView`, when the answer is
/// onboarding — a signed-out link just opens the app).
@MainActor
@Observable
final class DeepLinkInbox {
  /// The link the lounge shares — the same value links are matched against,
  /// so what one member sends is exactly what another member's app opens.
  let loungeURL: URL
  private(set) var pending: DeepLink?

  init(loungeURL: URL) {
    self.loungeURL = loungeURL
  }

  /// Keeps `url` if it is one of the app's links; anything else is ignored and
  /// leaves an earlier link in place.
  func receive(_ url: URL) {
    guard let link = DeepLink(url: url, loungeURL: loungeURL) else { return }
    pending = link
  }

  /// Hands over the waiting link, once.
  func take() -> DeepLink? {
    defer { pending = nil }
    return pending
  }

  func discard() {
    pending = nil
  }
}
