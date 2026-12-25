import SwiftUI

/// The way to invite someone, at the top of the Friends list. The same card the
/// Mood tab opens on: a label, one serif line, a caption, and a halo.
struct InviteFriendsCard: View {
  let giftHearts: Int
  let invite: () -> Void

  private static let haloDiameter: CGFloat = 70

  var body: some View {
    Button(action: invite) {
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 5) {
          Text("INVITE")
            .font(DeepType.micro)
            .tracking(.microTracking)
            .foregroundStyle(.driftGrey)
          Text("Practise beside a friend")
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
            .fixedSize(horizontal: false, vertical: true)
          caption
            .font(DeepType.caption)
            .foregroundStyle(.driftGrey)
            .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)

        halo
      }
      .padding(20)
      .frostedCard()
      .contentShape(RoundedRectangle(cornerRadius: .card, style: .continuous))
    }
    .buttonStyle(.softPress)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isButton)
  }

  private var caption: Text {
    giftHearts > 0
      ? Text("You both receive \(giftHearts) hearts after their first practice.")
      : Text("Send a quiet invitation to someone you care about.")
  }

  private var halo: some View {
    ZStack {
      CompassionRing(
        segments: [RingSegment(share: 1, colors: [.lavenderMist, .blushPowder])],
        lineWidth: 3.5,
        gap: 0
      )
      CompassionMotif(
        symbol: "person.2.fill",
        palette: .dusk,
        cornerRadius: .chip,
        symbolScale: 0.38
      )
      .padding(8)
    }
    .frame(width: Self.haloDiameter, height: Self.haloDiameter)
    .accessibilityHidden(true)
  }
}

#Preview("Invite friends") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: .rhythm) {
      InviteFriendsCard(giftHearts: 5) {}
      InviteFriendsCard(giftHearts: 0) {}
    }
    .padding(.edge)
  }
}
