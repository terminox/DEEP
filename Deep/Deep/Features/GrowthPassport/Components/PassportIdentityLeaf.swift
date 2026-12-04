import SwiftUI

/// No machine-readable zone. A real one encodes checksums, and the record has
/// nothing to compute them from; a row of chevrons that only looks like one
/// would be the one invented thing on a document meant to be checked.
struct PassportIdentityLeaf: View {
  let passport: GrowthPassport
  let latestIssue: PassportIssueReference?
  let stamping: PassportStamping

  @Environment(\.locale) private var locale

  private var plant: PassportPlant? { passport.selectedPlant }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .center) {
        PassportEyebrow(title: "GROWTH PASSPORT", symbol: "leaf.fill", tint: GardenColor.fern)
          .frame(maxWidth: .infinity, alignment: .leading)
        PassportWordmark(height: 20)
          .foregroundStyle(.irisDusk)
      }

      HStack(alignment: .top, spacing: 14) {
        PassportPortrait(plant: plant)

        VStack(alignment: .leading, spacing: 10) {
          PassportField(label: "PASSPORT NO.") {
            if let latestIssue {
              Text(verbatim: latestIssue.displayCode)
                .font(DeepType.sectionTitle.monospaced())
                .foregroundStyle(.deepPlum)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            } else {
              Text("Given when you export")
                .font(DeepType.caption)
                .foregroundStyle(.driftGrey)
            }
          }
          PassportField(label: "NAME") {
            Text(verbatim: passport.holder.name)
              .font(DeepType.displayTitle)
              .foregroundStyle(.deepPlum)
              .lineLimit(2)
              .minimumScaleFactor(0.7)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
        GridRow {
          PassportTextField(label: "MEMBER SINCE", text: passport.holder.memberSince.formatted(.medium, locale: locale))
          if let plant {
            PassportTextField(label: "PLANT", text: plant.name)
          }
        }
        if let plant {
          GridRow {
            PassportTextField(label: "CURRENT FORM", text: plant.currentStage?.name ?? plant.name)
              .gridCellColumns(2)
          }
          GridRow {
            PassportTextField(label: "CHARACTER", text: plant.tagline)
              .gridCellColumns(2)
          }
        }
      }

      practice

      Spacer(minLength: 0)
    }
    .overlay(alignment: .bottomTrailing) {
      PassportStampPress(stamping: stamping, order: 1, tilt: -12) {
        PassportRoundStamp(
          top: String(localized: "ISSUED BY DEEP", bundle: .localized(for: locale), locale: locale),
          bottom: passport.holder.memberSince.formatted(.year, locale: locale),
          diameter: 86,
          ink: .issueInk,
          wear: 3
        ) {
          Text(verbatim: passport.holder.memberSince.formatted(.dayMonth, locale: locale).uppercased(with: locale))
            .font(DeepType.micro.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
      }
      .padding(.bottom, 6)
      .padding(.trailing, 6)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("Issued by DEEP, member since \(passport.holder.memberSince.formatted(.long, locale: locale))"))
    }
  }

  private var practice: some View {
    let facts = PassportCopy.practiceFacts(passport.practice)
    return HStack(alignment: .top, spacing: 8) {
      if facts.isEmpty {
        Text("Your first DEEP Session will be counted here.")
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      ForEach(facts, id: \.fact) { entry in
        VStack(alignment: .leading, spacing: 2) {
          Text(entry.count.formatted(.number.locale(locale)))
            .font(DeepType.sectionTitle.weight(.semibold).monospacedDigit())
            .foregroundStyle(.deepPlum)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          Text(verbatim: PassportCopy.practiceLabel(entry.fact, count: entry.count, locale: locale))
            .font(DeepType.caption)
            .foregroundStyle(.driftGrey)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .background(Color.softLilac.opacity(0.24), in: RoundedRectangle(cornerRadius: .tile, style: .continuous))
  }
}

#if DEBUG
#Preview("Identity") {
  PassportLeafPreview {
    PassportIdentityLeaf(passport: .sixMonths, latestIssue: .sample, stamping: .inked)
  }
}

#Preview("Identity, never exported, first week") {
  PassportLeafPreview {
    PassportIdentityLeaf(passport: .newcomer, latestIssue: nil, stamping: .inked)
  }
}

#Preview("Identity, Thai") {
  PassportLeafPreview {
    PassportIdentityLeaf(passport: .sixMonthsThai, latestIssue: .sample, stamping: .inked)
  }
  .environment(\.locale, Locale(identifier: "th"))
}
#endif
