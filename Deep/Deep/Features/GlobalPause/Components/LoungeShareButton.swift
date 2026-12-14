import SwiftUI

/// The lounge's SHARE pill: sends a friend the lounge link through the system
/// share sheet. The link opens Fuku's Lounge for anyone who has DEEP and is
/// signed in, and the store page for anyone who hasn't got it (the web page
/// at the link does that part). Wears the ON AIR badge's capsule, so the two
/// read as one row of lounge chrome.
struct LoungeShareButton: View {
  @Environment(\.loungeURL) private var loungeURL

  var body: some View {
    ShareLink(
      item: loungeURL,
      subject: Text("DJ Fuku's Lounge"),
      message: Text("Come pause with me in DJ Fuku's Lounge on DEEP.")
    ) {
      HStack(spacing: 4) {
        Image(systemName: "square.and.arrow.up")
          .font(.system(size: 8, weight: .semibold))
          .accessibilityHidden(true)

        Text("SHARE")
          .font(DeepType.micro)
          .tracking(.microTracking)
      }
      .foregroundStyle(.deepPlum)
      .loungePill()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Share Fuku's Lounge")
  }
}

#Preview("Share pill") {
  ZStack {
    AtmosphereBackground()
    HStack {
      OnAirPill()
      LoungeShareButton()
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
    .padding(.horizontal, .edge)
  }
  .environment(\.loungeURL, URL(string: "https://example.com/lounge")!)
}
