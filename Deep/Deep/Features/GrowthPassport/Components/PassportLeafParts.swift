import SwiftUI

struct PassportEyebrow: View {
  let title: LocalizedStringKey
  let symbol: String
  let tint: Color

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: symbol)
        .font(DeepType.micro)
        .foregroundStyle(tint)
        .accessibilityHidden(true)
      Text(title)
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}

struct PassportLeafHeader: View {
  let eyebrow: LocalizedStringKey
  let symbol: String
  let tint: Color
  let title: Text

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      PassportEyebrow(title: eyebrow, symbol: symbol, tint: tint)
      title
        .font(DeepType.displayTitle)
        .foregroundStyle(.deepPlum)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .accessibilityAddTraits(.isHeader)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct PassportField<Value: View>: View {
  let label: LocalizedStringKey
  @ViewBuilder let value: Value

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(label)
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
      value
    }
    .accessibilityElement(children: .combine)
  }
}

struct PassportTextField: View {
  let label: LocalizedStringKey
  let text: String

  var body: some View {
    PassportField(label: label) {
      Text(verbatim: text)
        .font(DeepType.body)
        .foregroundStyle(.deepPlum)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
  }
}

struct PassportWordmark: View {
  var height: CGFloat

  var body: some View {
    Image("OnboardingLogoText")
      .renderingMode(.template)
      .resizable()
      .scaledToFit()
      .frame(height: height)
      .accessibilityLabel(Text(verbatim: "DEEP"))
  }
}

struct PassportPortrait: View {
  let plant: PassportPlant?
  var diameter: CGFloat = 84

  var body: some View {
    Group {
      if let plant, let stage = plant.currentStage {
        PlantGrowthHalo(
          stage: PlantStage(
            id: "\(plant.id)-\(stage.index)",
            name: stage.name,
            threshold: stage.sunlightRequired,
            mascotURL: stage.artURL
          ),
          palette: plant.palette,
          progress: plant.growthProgress,
          portraitDiameter: diameter
        )
      } else {
        Image(systemName: "leaf.fill")
          .font(DeepType.displayTitle)
          .foregroundStyle(GardenColor.fern)
          .frame(width: diameter, height: diameter)
          .background(GardenColor.meadow.opacity(0.55), in: Circle())
          .padding(8.5)
      }
    }
    .accessibilityHidden(true)
  }
}

enum PassportStageGlyph {
  static func symbol(for stage: PassportStage, of count: Int) -> String {
    let symbols = ["leaf.fill", "camera.macro", "tree", "tree.fill"]
    guard count > 1 else { return symbols[0] }
    let step = Double(stage.index) / Double(count - 1) * Double(symbols.count - 1)
    return symbols[min(max(Int(step.rounded()), 0), symbols.count - 1)]
  }
}
