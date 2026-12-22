import SwiftUI

/// What joining through a friend shares, said before it is shared. Sign-up shows
/// it above the form; `InviteOfferSheet` asks the same thing of someone who
/// already has an account.
struct InviteConsentCard: View {
  let mentionsHearts: Bool
  let onDecline: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("A friend invited you")
        .font(DeepType.sectionTitle)
        .foregroundStyle(.deepPlum)
      InviteConsentLines(mentionsHearts: mentionsHearts)
      Button(action: onDecline) {
        Text("Join on my own")
          .font(DeepType.caption.weight(.medium))
          .foregroundStyle(.deepPlum)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.softPress)
      .accessibilityHint("Continues without your friend's invite")
      .padding(.bottom, -10)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(18)
    .frostedCard(cornerRadius: .tile, tint: .blushPowder)
  }
}

struct InviteConsentLines: View {
  let mentionsHearts: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("They'll see your name when you join.")
      if mentionsHearts {
        Text("You'll both receive hearts after your first practice.")
      }
    }
    .font(DeepType.caption)
    .foregroundStyle(.driftGrey)
    .fixedSize(horizontal: false, vertical: true)
  }
}

#Preview("Invite consent") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: .rhythm) {
      InviteConsentCard(mentionsHearts: true) {}
      InviteConsentCard(mentionsHearts: false) {}
    }
    .padding(.edge)
  }
}
