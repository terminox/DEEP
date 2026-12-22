import SwiftUI

/// The quiet way to share from the end of a practice. It sits under the
/// ritual's own button and never competes with it.
struct ShareInviteButton: View {
  let destination: InviteDestination

  @State private var isSharing = false

  var body: some View {
    Button {
      isSharing = true
    } label: {
      Text("Invite a friend")
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.softPress)
    .shareInviteSheet(destination, isPresented: $isSharing)
  }
}

extension View {
  func shareInviteSheet(
    _ destination: InviteDestination,
    isPresented: Binding<Bool>
  ) -> some View {
    sheet(isPresented: isPresented) { ShareCardSheet(destination: destination) }
  }
}

#Preview("Invite a friend") {
  VStack {
    RewardContinueButton("Carry this calm", isFinal: true) {}
    ShareInviteButton(destination: .session)
  }
  .padding(.edge)
  .background(.moonCream)
}
