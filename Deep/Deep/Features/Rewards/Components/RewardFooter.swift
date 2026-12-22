import SwiftUI

/// What a reward step stands on: the way forward and, on the last step, a quiet
/// way to bring a friend.
struct RewardFooter: View {
  let buttonTitle: String
  let isFinal: Bool
  let onContinue: () -> Void

  var body: some View {
    VStack(spacing: 4) {
      RewardContinueButton(verbatim: buttonTitle, isFinal: isFinal, action: onContinue)
      if isFinal {
        ShareInviteButton(destination: .session)
      }
    }
    .padding(.horizontal, .edge)
    .padding(.bottom, isFinal ? 4 : .rhythm)
  }
}

#Preview("Reward footer") {
  VStack(spacing: .rhythm) {
    RewardFooter(buttonTitle: "Continue", isFinal: false) {}
    RewardFooter(buttonTitle: "Carry this calm", isFinal: true) {}
  }
  .background(.moonCream)
}
