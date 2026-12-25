import LinkPresentation
import SwiftUI
import UIKit

struct InviteShareSheet: UIViewControllerRepresentable {
  let invite: SharedInvite

  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: invite.activityItems, applicationActivities: nil)
  }

  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SharedInvite: Identifiable {
  let id = UUID()
  let title: String
  let url: URL
  /// Nil if the card couldn't be drawn. The link still goes.
  let card: UIImage?

  var activityItems: [Any] {
    guard let card else { return [url] }
    return [InviteCardItem(card: card, title: title, url: url), url]
  }
}

/// The card, for every app that can carry a picture and a link together.
final class InviteCardItem: NSObject, UIActivityItemSource {
  /// Where the link goes alone, because a card without its link invites nobody.
  /// Whether LINE's share extension keeps both is unconfirmed, and it draws the
  /// card's art from the page's preview. Copy would put the picture first, and
  /// many apps paste only the first thing they find.
  private static let linkOnly = [
    "jp.naver.line",
    UIActivity.ActivityType.copyToPasteboard.rawValue.lowercased()
  ]

  private let card: UIImage
  private let title: String
  private let url: URL

  init(card: UIImage, title: String, url: URL) {
    self.card = card
    self.title = title
    self.url = url
  }

  func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any {
    card
  }

  func activityViewController(
    _ controller: UIActivityViewController,
    itemForActivityType activityType: UIActivity.ActivityType?
  ) -> Any? {
    guard let app = activityType?.rawValue.lowercased() else { return card }
    return Self.linkOnly.contains { app.hasPrefix($0) } ? nil : card
  }

  func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
    let metadata = LPLinkMetadata()
    metadata.title = title
    metadata.originalURL = url
    metadata.iconProvider = NSItemProvider(object: card)
    return metadata
  }
}

#Preview("Share an invite") {
  InviteShareSheet(
    invite: SharedInvite(title: "Breathe with me", url: InviteLink.basePlaceholder, card: nil)
  )
}
