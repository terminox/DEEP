import SwiftUI

struct PassportGardenLeaf: View {
  let plant: PassportPlant
  let stamping: PassportStamping

  @Environment(\.locale) private var locale

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      PassportLeafHeader(
        eyebrow: "MIND GARDEN",
        symbol: "leaf.fill",
        tint: GardenColor.fern,
        title: Text("Forms of your \(plant.name.lowercased(with: locale))")
      )

      PassportStageField(plant: plant, stamping: stamping)
        .frame(maxHeight: .infinity)

      sunlight
    }
  }

  private var sunlight: some View {
    HStack(spacing: 8) {
      Image(systemName: "sun.max.fill")
        .foregroundStyle(GardenColor.sunbeam)
        .accessibilityHidden(true)
      Group {
        if let next = plant.nextStage, let goal = plant.nextThreshold {
          Text("\(Text(verbatim: "\(plant.sunlight.formatted(.number.locale(locale)))/\(goal.formatted(.number.locale(locale)))").fontWeight(.semibold).monospacedDigit()) sunlight to \(next.name)")
        } else {
          Text("Fully grown, with \(Text(plant.sunlight.formatted(.number.locale(locale))).fontWeight(.semibold).monospacedDigit()) sunlight gathered")
        }
      }
      .foregroundStyle(.deepPlum)
      .lineLimit(2)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .font(DeepType.caption)
    .accessibilityElement(children: .combine)
  }
}

private struct PassportStageField: View {
  let plant: PassportPlant
  let stamping: PassportStamping

  private let largest: CGFloat = 124
  private let tuck: CGFloat = 12

  var body: some View {
    GeometryReader { proxy in
      let stages = plant.stages
      if stages.count <= 3 {
        let diameter = min(largest, (proxy.size.height + tuck * CGFloat(max(stages.count - 1, 0))) / CGFloat(max(stages.count, 1)))
        VStack(spacing: -tuck) {
          ForEach(stages) { stage in
            stamp(stage, diameter: diameter)
              .frame(maxWidth: .infinity, alignment: stage.index % 2 == 0 ? .leading : .trailing)
              .padding(.horizontal, 14)
          }
        }
        .frame(width: proxy.size.width, height: proxy.size.height)
      } else {
        let rows = (stages.count + 1) / 2
        let diameter = min(largest, proxy.size.height / CGFloat(rows), (proxy.size.width - 24) / 2)
        Grid(horizontalSpacing: 8, verticalSpacing: 0) {
          ForEach(0..<rows, id: \.self) { row in
            GridRow {
              ForEach(stages[(row * 2)..<min(row * 2 + 2, stages.count)]) { stage in
                stamp(stage, diameter: diameter)
                  // The right-hand column sits a touch lower, so the grid
                  // reads as pressed by hand rather than ruled.
                  .offset(y: stage.index % 2 == 1 ? diameter * 0.08 : 0)
              }
            }
          }
        }
        .frame(width: proxy.size.width, height: proxy.size.height)
      }
    }
  }

  @ViewBuilder
  private func stamp(_ stage: PassportStage, diameter: CGFloat) -> some View {
    PassportStageStamp(stage: stage, stageCount: plant.stages.count, diameter: diameter, stamping: stamping)
  }
}

private struct PassportStageStamp: View {
  let stage: PassportStage
  let stageCount: Int
  let diameter: CGFloat
  let stamping: PassportStamping

  @Environment(\.locale) private var locale

  var body: some View {
    Group {
      if stage.isReached {
        PassportStampPress(stamping: stamping, order: stage.index, tilt: PassportJitter.angle(stage.index)) {
          PassportRoundStamp(
            top: stage.name.uppercased(with: locale),
            bottom: String(localized: "MIND GARDEN", bundle: .localized(for: locale), locale: locale),
            diameter: diameter,
            ink: .gardenInk,
            wear: stage.index
          ) {
            VStack(spacing: 1) {
              Image(systemName: PassportStageGlyph.symbol(for: stage, of: stageCount))
                .font(DeepType.caption)
              if let day = stage.reachedOn {
                Text(verbatim: day.formatted(.dayMonth, locale: locale).uppercased(with: locale))
                  .font(DeepType.caption.weight(.bold).monospacedDigit())
                  .lineLimit(1)
                  .minimumScaleFactor(0.6)
                Text(verbatim: day.formatted(.year, locale: locale))
                  .font(DeepType.micro.monospacedDigit())
              }
            }
          }
        }
      } else {
        PassportWaitingRound(title: "Still growing", detail: stage.name, diameter: diameter)
          .rotationEffect(.degrees(PassportJitter.angle(stage.index) / 2))
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: PassportCopy.stageSummary(stage, locale: locale)))
  }
}

#if DEBUG
#Preview("Garden, three forms") {
  PassportLeafPreview {
    PassportGardenLeaf(plant: GrowthPassport.sixMonths.plants[0], stamping: .inked)
  }
}

#Preview("Garden, four forms") {
  PassportLeafPreview {
    PassportGardenLeaf(plant: GrowthPassport.twoYears.plants[1], stamping: .inked)
  }
}

#Preview("Garden, fully grown") {
  PassportLeafPreview {
    PassportGardenLeaf(plant: GrowthPassport.twoYears.plants[0], stamping: .inked)
  }
}
#endif
