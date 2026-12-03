import SwiftUI
import UIKit

// Nothing here is needed outside this feature, so none of it is promoted to
// `DeepTheme`.

// MARK: - Palette (single source of truth)

private struct PassportColorToken {
  let base: Color
  var mix: (toward: Color, amount: Double)? = nil

  var color: Color {
    guard let mix else { return base }
    return base.mix(with: mix.toward, by: mix.amount)
  }
}

private enum PassportPalette {
  static let leather = PassportColorToken(base: GardenColor.sage)
  static let leatherShade = PassportColorToken(base: GardenColor.sage, mix: (GardenColor.fern, 0.62))
  static let foil = PassportColorToken(base: .moonCream)
  static let foilShade = PassportColorToken(base: .peachCloud, mix: (.moonCream, 0.35))
  static let deboss = PassportColorToken(base: GardenColor.fern, mix: (GardenColor.sage, 0.3))
  static let pressShadow = PassportColorToken(base: GardenColor.fern, mix: (.deepPlum, 0.5))
  /// Pure light, for sheen, thread and the paper's lit edge. The one colour
  /// outside the palette, because a highlight is the absence of tint.
  static let light = PassportColorToken(base: .white)

  static let paper = PassportColorToken(base: .moonCream)
  static let pageBlock = PassportColorToken(base: .moonCream, mix: (.peachCloud, 0.35))
  static let pageEdge = PassportColorToken(base: .moonCream, mix: (.peachCloud, 0.18))

  // Inks, each deepened toward plum so it reads on cream paper
  static let gardenInk = PassportColorToken(base: GardenColor.fern, mix: (.deepPlum, 0.22))
  static let issueInk = PassportColorToken(base: .irisDusk, mix: (.deepPlum, 0.18))
  static let pauseInk = PassportColorToken(base: .skyWash, mix: (.deepPlum, 0.48))
  static let journeyInk = PassportColorToken(base: GardenColor.sunbeam, mix: (.deepPlum, 0.12))
  static let heartInk = PassportColorToken(base: .blushPowder, mix: (.deepPlum, 0.3))
  static let messageInk = PassportColorToken(base: .lavenderMist, mix: (.deepPlum, 0.32))
  static let causeInkDepth = 0.42
}

// MARK: - SwiftUI colours

extension ShapeStyle where Self == Color {
  static var passportLeather: Color { PassportPalette.leather.color }
  static var passportLeatherShade: Color { PassportPalette.leatherShade.color }
  static var passportFoil: Color { PassportPalette.foil.color }
  static var passportFoilShade: Color { PassportPalette.foilShade.color }
  static var passportDeboss: Color { PassportPalette.deboss.color }
  static var passportPressShadow: Color { PassportPalette.pressShadow.color }
  static var passportLight: Color { PassportPalette.light.color }
  static var passportPaper: Color { PassportPalette.paper.color }
  static var passportPageBlock: Color { PassportPalette.pageBlock.color }
  static var passportPageEdge: Color { PassportPalette.pageEdge.color }
  static var gardenInk: Color { PassportPalette.gardenInk.color }
  static var issueInk: Color { PassportPalette.issueInk.color }
  static var pauseInk: Color { PassportPalette.pauseInk.color }
  static var journeyInk: Color { PassportPalette.journeyInk.color }
  static var heartInk: Color { PassportPalette.heartInk.color }
  static var messageInk: Color { PassportPalette.messageInk.color }
  static var waitingInk: Color { Color.driftGrey.opacity(0.45) }
}

extension ShapeStyle where Self == LinearGradient {
  static var passportFoilGradient: LinearGradient {
    LinearGradient(colors: [.passportFoil, .passportFoilShade], startPoint: .top, endPoint: .bottom)
  }
}

extension ArtworkPalette {
  var passportInk: LinearGradient {
    LinearGradient(
      colors: colors.map { $0.mix(with: .deepPlum, by: PassportPalette.causeInkDepth) },
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }
}

// MARK: - UIKit colours

/// The grain textures are drawn with Core Graphics, so they read the same
/// tokens as UIKit colours.
extension UIColor {
  static var passportGrainWarm: UIColor { .peachCloud }
  static var passportGrainCool: UIColor { .driftGrey }
  static var passportGrainLight: UIColor { UIColor(PassportPalette.light.color) }
  static var passportGrainDark: UIColor { .deepPlum }
}

// MARK: - Motion

extension Animation {
  static let passportCoverSwing = Animation.breath(over: 0.95)
  static let passportPageTurn = Animation.exhale
  /// Bringing a page close, laying the book flat, and the view following a
  /// turned page across the spine.
  static let passportZoom = Animation.exhale
  static let passportStampPress = Animation.bloom
  static let passportCrossFade = Animation.exhale
}

extension TimeInterval {
  static let passportStampLead: TimeInterval = 0.25
  static let passportStampStagger: TimeInterval = 0.2
}

// MARK: - Radii

extension CGFloat {
  static let passportPageSpine: CGFloat = 4
  static let passportPageEdge: CGFloat = 16
  static let passportCoverSpine: CGFloat = 7
  static let passportCoverEdge: CGFloat = 18
  static let passportStitchEdge: CGFloat = 10
  static let passportVisa: CGFloat = 7
  static let passportVisaInner: CGFloat = 4
  static let passportPrintPanel: CGFloat = 16
  static let passportPrintSheet: CGFloat = 6
}

// MARK: - Tracking

extension CGFloat {
  static let passportCoverTracking: CGFloat = 4
  static let passportNameTracking: CGFloat = 3
  static let passportStampTracking: CGFloat = 0.7
  static let passportPrintTracking: CGFloat = 2.2
}

/// Wide letterspacing for capitals, which Thai has none of: spaced out, a Thai
/// word breaks apart between its consonants and its marks, so it is set solid.
private struct CapsTracking: ViewModifier {
  let value: CGFloat
  @Environment(\.locale) private var locale

  func body(content: Content) -> some View {
    content.tracking(locale.language.languageCode == .thai ? 0 : value)
  }
}

extension View {
  func capsTracking(_ value: CGFloat) -> some View {
    modifier(CapsTracking(value: value))
  }
}

// MARK: - Print type

/// One printed type style. A4 is 595pt wide, so the phone's type scale reads
/// tiny on paper: the printed passport sets fixed sizes, here and only here,
/// and they never follow Dynamic Type.
private struct PassportPrintTypeToken {
  let size: CGFloat
  var weight: Font.Weight = .regular
  var design: Font.Design = .default
  var italic = false

  var font: Font {
    let font = Font.system(size: size, weight: weight, design: design)
    return italic ? font.italic() : font
  }
}

private enum PassportPrintType {
  static let coverName = PassportPrintTypeToken(size: 32, weight: .light, design: .serif)
  static let coverStage = PassportPrintTypeToken(size: 30, weight: .light, design: .serif)
  static let coverSubtitle = PassportPrintTypeToken(size: 15, weight: .light, design: .serif, italic: true)
  static let coverLabel = PassportPrintTypeToken(size: 13, weight: .medium)
  static let coverBody = PassportPrintTypeToken(size: 13)
  static let name = PassportPrintTypeToken(size: 18, weight: .light, design: .serif)
  static let figure = PassportPrintTypeToken(size: 22, weight: .light, design: .serif)
  static let title = PassportPrintTypeToken(size: 13, weight: .light, design: .serif)
  static let eyebrow = PassportPrintTypeToken(size: 9, weight: .semibold)
  static let body = PassportPrintTypeToken(size: 10, weight: .medium)
  static let caption = PassportPrintTypeToken(size: 9)
  static let fine = PassportPrintTypeToken(size: 8)
  static let code = PassportPrintTypeToken(size: 11, weight: .semibold, design: .monospaced)
}

extension Font {
  static var printCoverName: Font { PassportPrintType.coverName.font }
  static var printCoverStage: Font { PassportPrintType.coverStage.font }
  static var printCoverSubtitle: Font { PassportPrintType.coverSubtitle.font }
  static var printCoverLabel: Font { PassportPrintType.coverLabel.font }
  static var printCoverBody: Font { PassportPrintType.coverBody.font }
  static var printName: Font { PassportPrintType.name.font }
  static var printFigure: Font { PassportPrintType.figure.font }
  static var printTitle: Font { PassportPrintType.title.font }
  static var printEyebrow: Font { PassportPrintType.eyebrow.font }
  static var printBody: Font { PassportPrintType.body.font }
  static var printCaption: Font { PassportPrintType.caption.font }
  static var printFine: Font { PassportPrintType.fine.font }
  static var printCode: Font { PassportPrintType.code.font }
}
