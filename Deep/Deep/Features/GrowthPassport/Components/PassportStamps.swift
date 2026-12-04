import SwiftUI
import UIKit

enum PassportStamping: Equatable {
  case blank
  case pressing
  case inked
}

struct PassportStampPress<Content: View>: View {
  let stamping: PassportStamping
  var order = 0
  var tilt: Double = 0
  @ViewBuilder let content: Content

  @State private var pressed = false
  @Environment(\.passportStampOrderOffset) private var orderOffset

  private var showsInk: Bool { pressed || stamping == .inked }

  var body: some View {
    content
      .rotationEffect(.degrees(tilt + (showsInk ? 0 : 6)))
      .scaleEffect(showsInk ? 1 : 1.18)
      .opacity(showsInk ? 0.85 : 0)
      .blendMode(.multiply)
      .sensoryFeedback(.impact(weight: .light), trigger: pressed) { _, isPressed in isPressed }
      .task(id: stamping) {
        guard stamping == .pressing, !pressed else { return }
        try? await Task.sleep(for: .seconds(.passportStampLead + Double(order + orderOffset) * .passportStampStagger))
        guard !Task.isCancelled else { return }
        withAnimation(.passportStampPress) { pressed = true }
      }
  }
}

extension EnvironmentValues {
  /// Stamps already queued ahead of this page's, so two pages arriving
  /// together press one after the other instead of all at once.
  @Entry var passportStampOrderOffset = 0
}

struct PassportRoundStamp<Centre: View>: View {
  let top: String
  let bottom: String
  let diameter: CGFloat
  let ink: Color
  var wear = 0
  @ViewBuilder let centre: Centre

  var body: some View {
    let band = diameter / 2 - 11
    ZStack {
      Circle().strokeBorder(lineWidth: 2.4)
      Circle().inset(by: 21).strokeBorder(lineWidth: 1)
      PassportArcText(text: top, radius: band)
      PassportArcText(text: bottom, radius: band, isBottom: true)
      Image(systemName: "sparkle")
        .imageScale(.small)
        .offset(x: -band)
      Image(systemName: "sparkle")
        .imageScale(.small)
        .offset(x: band)
      centre
        .frame(maxWidth: diameter - 52)
    }
    .font(DeepType.micro)
    .foregroundStyle(ink)
    .frame(width: diameter, height: diameter)
    .mask { PassportTexture.wearImage(wear).resizable() }
  }
}

/// Each glyph is advanced by its own measured width, so a narrow Thai vowel
/// and a wide Latin capital both sit evenly. Iterating Swift `Character`s keeps
/// Thai tone marks and above or below vowels in the same cluster as their
/// consonant, so no mark is ever set apart from its letter. Words longer than
/// the band allows are scaled down to fit rather than wrapped.
struct PassportArcText: View {
  let text: String
  let radius: CGFloat
  var isBottom = false
  /// The widest the words may spread, in degrees, so they clear the side marks.
  var maxSweep: Double = 140

  var body: some View {
    let glyphs = text.map(String.init)
    let font = UIFont.passportStampGlyph
    let widths = glyphs.map { ($0 as NSString).size(withAttributes: [.font: font]).width + .passportStampTracking }
    let natural = widths.reduce(0, +)
    let sweep = Double(natural / radius) * 180 / .pi
    let scale = min(1, maxSweep / max(sweep, 0.001))
    let centres = widths.indices.map { index in
      (widths[..<index].reduce(0, +) + widths[index] / 2 - natural / 2) * scale
    }
    ZStack {
      ForEach(glyphs.indices, id: \.self) { index in
        let offset = Double(centres[index] / radius) * 180 / .pi
        let theta = isBottom ? 90 - offset : -90 + offset
        let radians = theta * .pi / 180
        Text(verbatim: glyphs[index])
          .font(Font(font))
          .scaleEffect(scale)
          .fixedSize()
          .rotationEffect(.degrees(isBottom ? theta - 90 : theta + 90))
          .offset(x: radius * cos(radians), y: radius * sin(radians))
      }
    }
    .accessibilityHidden(true)
  }
}

struct PassportVisaStamp: View {
  let cause: PassportCause
  let locale: Locale
  var wear = 0

  static let size = CGSize(width: 150, height: 102)

  var body: some View {
    let category = cause.category
    VStack(alignment: .leading, spacing: 2) {
      HStack(alignment: .top, spacing: 5) {
        Image(systemName: category?.symbol ?? "heart.fill")
        Text(verbatim: cause.label.uppercased(with: locale))
          .tracking(.passportStampTracking)
          .lineLimit(2)
          .minimumScaleFactor(0.75)
      }
      .font(DeepType.micro.weight(.bold))
      if let partner = category?.partner.name {
        Text(verbatim: partner)
          .font(DeepType.caption)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      }
      Spacer(minLength: 2)
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Image(systemName: "heart.fill")
          .font(DeepType.micro)
        Text(cause.hearts.formatted(.number.locale(locale)))
          .font(DeepType.sectionTitle.weight(.bold).monospacedDigit())
        Text("HEARTS SENT")
          .font(DeepType.micro)
          .tracking(.passportStampTracking)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      }
      if let first = cause.firstGivenOn {
        Text("SINCE \(first.formatted(.medium, locale: locale).uppercased(with: locale))")
          .font(DeepType.micro.monospacedDigit())
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
    }
    .padding(.horizontal, 11)
    .padding(.vertical, 9)
    .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    .overlay {
      RoundedRectangle(cornerRadius: .passportVisa, style: .continuous).strokeBorder(lineWidth: 1.8)
    }
    .overlay {
      RoundedRectangle(cornerRadius: .passportVisaInner, style: .continuous).inset(by: 4).strokeBorder(lineWidth: 0.7)
    }
    .foregroundStyle((category?.palette ?? .dusk).passportInk)
    .mask { PassportTexture.wearImage(wear).resizable() }
  }
}

struct PassportWaitingRound: View {
  let title: LocalizedStringKey
  let detail: String
  let diameter: CGFloat

  @Environment(\.locale) private var locale

  var body: some View {
    ZStack {
      Circle()
        .strokeBorder(.waitingInk, style: StrokeStyle(lineWidth: 1.2, dash: [3, 5]))
      VStack(spacing: 3) {
        Text(title)
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
        Text(verbatim: detail.uppercased(with: locale))
          .font(DeepType.micro)
          .tracking(.passportStampTracking)
          .foregroundStyle(Color.driftGrey.opacity(0.75))
          .lineLimit(2)
          .minimumScaleFactor(0.8)
      }
      .multilineTextAlignment(.center)
      .padding(16)
    }
    .frame(width: diameter, height: diameter)
  }
}

struct PassportWaitingSlot<Outline: Shape>: View {
  let outline: Outline
  let title: LocalizedStringKey

  var body: some View {
    ZStack {
      outline.stroke(.waitingInk, style: StrokeStyle(lineWidth: 1.2, dash: [3, 5]))
      Text(title)
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
    }
  }
}

extension UIFont {
  /// Measured and drawn from one font so the spacing the arc computes is
  /// the spacing the arc computes is the spacing it draws.
  static var passportStampGlyph: UIFont {
    let size = UIFont.preferredFont(
      forTextStyle: .caption2,
      compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)
    ).pointSize
    return .systemFont(ofSize: size, weight: .semibold)
  }
}

#Preview("Stamps") {
  VStack(spacing: 24) {
    HStack(spacing: 16) {
      PassportRoundStamp(top: "YOUNG OAK", bottom: "MIND GARDEN", diameter: 124, ink: .gardenInk) {
        Text(verbatim: "3 JUL")
          .font(DeepType.caption.weight(.bold))
      }
      PassportRoundStamp(top: "โอ๊กหนุ่ม", bottom: "สวนแห่งใจ", diameter: 124, ink: .gardenInk, wear: 1) {
        Text(verbatim: "3 ก.ค.")
          .font(DeepType.caption.weight(.bold))
      }
    }
    PassportVisaStamp(
      cause: PassportCause(causeID: "peace", label: "Peace & Well-being", hearts: 40, firstGivenOn: CalendarDay("2026-04-15")),
      locale: Locale(identifier: "en-US")
    )
    HStack(spacing: 16) {
      PassportWaitingRound(title: "Still growing", detail: "Mature Oak", diameter: 116)
      PassportWaitingSlot(outline: Ellipse(), title: "Your first peace message")
        .frame(width: 140, height: 96)
    }
  }
  .padding()
  .background { PassportPaper() }
}
