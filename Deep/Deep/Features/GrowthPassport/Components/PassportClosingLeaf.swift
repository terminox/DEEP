import SwiftUI

struct PassportClosingLeaf: View {
  let passport: GrowthPassport
  let stamping: PassportStamping

  @Environment(\.locale) private var locale
  @Environment(\.openPassportExport) private var openPassportExport

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      PassportEyebrow(title: "THIS PASSPORT", symbol: "seal.fill", tint: .irisDusk)

      VStack(alignment: .leading, spacing: 8) {
        Text("Growing with DEEP since \(passport.holder.memberSince.formatted(.monthYear, locale: locale))")
          .font(DeepType.displayTitle)
          .foregroundStyle(.deepPlum)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Group {
          if passport.stampCount > 0 {
            Text(verbatim: PassportCopy.stampSummary(passport.stampCount, locale: locale))
          } else {
            Text("Your first stamp is on its way.")
          }
        }
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
      }

      PassportStampPress(stamping: stamping, order: 0, tilt: 10) {
        PassportRoundStamp(
          top: String(localized: "GROWTH PASSPORT", bundle: .localized(for: locale), locale: locale),
          bottom: String(localized: "WITH CARE", bundle: .localized(for: locale), locale: locale),
          diameter: 112,
          ink: .issueInk,
          wear: 1
        ) {
          Text(verbatim: "DEEP")
            .font(DeepType.caption.weight(.bold))
            .tracking(.passportCoverTracking)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .accessibilityHidden(true)

      Text("Exporting creates a record anyone holding the document can check at deeppeace.space.")
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
        .fixedSize(horizontal: false, vertical: true)

      RewardContinueButton(
        "Export passport",
        accessibilityHint: "Creates a PDF of your passport to print or share",
        action: openPassportExport
      )
    }
  }
}

extension EnvironmentValues {
  @Entry var openPassportExport: () -> Void = {}
}

#if DEBUG
#Preview("Closing") {
  PassportLeafPreview {
    PassportClosingLeaf(passport: .sixMonths, stamping: .inked)
  }
}

#Preview("Closing, nothing yet") {
  PassportLeafPreview {
    PassportClosingLeaf(passport: .unplanted, stamping: .inked)
  }
}
#endif
