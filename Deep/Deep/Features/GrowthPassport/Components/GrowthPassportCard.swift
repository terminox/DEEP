import SwiftUI

struct GrowthPassportCard: View {
  var isLocked = false
  var action: () -> Void = {}

  var body: some View {
    Button(action: action) {
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 5) {
          Text("GROWTH PASSPORT")
            .font(DeepType.micro)
            .tracking(.microTracking)
            .foregroundStyle(.driftGrey)
          Text("Your Growth Passport")
            .font(DeepType.displayTitle)
            .foregroundStyle(.deepPlum)
          Text("Every form, cause and pause, stamped and ready to share")
            .font(DeepType.caption)
            .foregroundStyle(.driftGrey)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        bookCircle
          .premiumLockBadge(isLocked, diameter: 24, inset: -4)
      }
      .padding(20)
      .frostedCard()
    }
    .buttonStyle(.softPress)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(isLocked ? "Growth Passport, part of DEEP Premium" : "Open your Growth Passport"))
    .accessibilityAddTraits(.isButton)
  }

  private var bookCircle: some View {
    Image(systemName: "book.closed.fill")
      .font(DeepType.sectionTitle)
      .foregroundStyle(.white)
      .frame(width: 54, height: 54)
      .background(
        Circle().fill(LinearGradient(
          colors: [.lavenderMist, .softLilac],
          startPoint: .topLeading, endPoint: .bottomTrailing
        ))
      )
      .shadow(color: .lavenderMist.opacity(0.4), radius: 12, x: 0, y: 6)
  }
}

#Preview("Growth Passport card") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: 16) {
      GrowthPassportCard()
      GrowthPassportCard(isLocked: true)
    }
    .padding(.edge)
  }
}
