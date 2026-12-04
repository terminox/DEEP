import SwiftUI

struct PassportDocumentCover: View {
  let document: PassportDocument
  let artwork: PassportArtwork

  private var locale: Locale { document.locale }
  private var plant: PassportPlant? { document.passport.selectedPlant }

  var body: some View {
    ZStack {
      // Paper first: the wash above is translucent, and an opaque render
      // would otherwise lay it over black.
      Color.moonCream
      LinearGradient(
        colors: [.moonCream, Color.softLilac.opacity(0.35), GardenColor.meadow.opacity(0.55)],
        startPoint: .top,
        endPoint: .bottom
      )
      RadialGradient(
        colors: [Color.blushPowder.opacity(0.45), Color.blushPowder.opacity(0)],
        center: UnitPoint(x: 0.5, y: 0.12),
        startRadius: 0,
        endRadius: 260
      )

      VStack(spacing: 0) {
        PassportWordmark(height: 40)
          .foregroundStyle(.irisDusk)
          .padding(.top, 64)
        Text("GROWTH PASSPORT")
          .font(.printCoverLabel)
          .capsTracking(.passportCoverTracking)
          .foregroundStyle(.deepPlum)
          .padding(.top, 14)
        Text("A record of practice, growth and kindness")
          .font(.printCoverSubtitle)
          .foregroundStyle(.driftGrey)
          .padding(.top, 12)

        Spacer(minLength: 0)

        PassportPrintedPortrait(stage: plant?.currentStage, palette: plant?.palette, artwork: artwork, diameter: 280, feathered: true)

        if let stage = plant?.currentStage {
          Text(verbatim: stage.name)
            .font(.printCoverStage)
            .foregroundStyle(.deepPlum)
            .padding(.top, 12)
        }
        if let plant {
          Text(verbatim: plant.tagline)
            .font(.printCoverBody)
            .foregroundStyle(.driftGrey)
            .padding(.top, 6)
        }

        Spacer(minLength: 0)

        VStack(spacing: 6) {
          Text("THIS PASSPORT BELONGS TO")
            .font(.printEyebrow)
            .capsTracking(.passportPrintTracking)
            .foregroundStyle(.driftGrey)
          Text(verbatim: document.passport.holder.name)
            .font(.printCoverName)
            .foregroundStyle(.deepPlum)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.6)
          Text("Growing with DEEP since \(document.passport.holder.memberSince.formatted(.monthYear, locale: locale))")
            .font(.printCoverBody)
            .foregroundStyle(.driftGrey)
        }
        .padding(.bottom, 64)
      }
      .padding(.horizontal, 56)
    }
    .frame(width: PassportA4.size.width, height: PassportA4.size.height)
    .environment(\.locale, locale)
  }
}

/// Every page carries the verification footer so any single sheet can be
/// checked on its own.
struct PassportDocumentPortfolio: View {
  let document: PassportDocument
  let blocks: [PassportDocumentBlock]
  let artwork: PassportArtwork
  let pageNumber: Int

  private var locale: Locale { document.locale }
  private var passport: GrowthPassport { document.passport }

  var body: some View {
    ZStack(alignment: .top) {
      Color.moonCream
      RadialGradient(
        colors: [Color.softLilac.opacity(0.35), Color.softLilac.opacity(0)],
        center: .topTrailing,
        startRadius: 0,
        endRadius: 420
      )

      VStack(alignment: .leading, spacing: PassportA4.sectionSpacing) {
        header
          .frame(height: PassportA4.headerHeight)
        VStack(alignment: .leading, spacing: PassportA4.sectionSpacing) {
          if blocks.isEmpty {
            Text("This passport is just beginning.")
              .font(.printTitle)
              .foregroundStyle(.deepPlum)
          }
          ForEach(blocks, id: \.self) { block in
            section(block)
              .frame(height: block.height(in: passport), alignment: .top)
          }
        }
        .frame(height: PassportA4.contentHeight, alignment: .top)
        footer
          .frame(height: PassportA4.footerHeight)
      }
      .padding(.horizontal, PassportA4.horizontalMargin)
      .padding(.vertical, PassportA4.verticalMargin)
    }
    .frame(width: PassportA4.size.width, height: PassportA4.size.height)
    .environment(\.locale, locale)
  }

  private var header: some View {
    HStack(alignment: .center) {
      VStack(alignment: .leading, spacing: 4) {
        PassportWordmark(height: 18)
          .foregroundStyle(.irisDusk)
        Text("GROWTH PASSPORT")
          .font(.printFine)
          .capsTracking(.passportPrintTracking)
          .foregroundStyle(.driftGrey)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 2) {
        Text(verbatim: passport.holder.name)
          .font(.printName)
          .foregroundStyle(.deepPlum)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
        Text("Since \(passport.holder.memberSince.formatted(.monthYear, locale: locale))")
          .font(.printCaption)
          .foregroundStyle(.driftGrey)
      }
    }
  }

  @ViewBuilder
  private func section(_ block: PassportDocumentBlock) -> some View {
    switch block {
    case .garden(let plants):
      VStack(alignment: .leading, spacing: 0) {
        eyebrow("MIND GARDEN", symbol: "leaf.fill", tint: GardenColor.fern)
        VStack(spacing: PassportDocumentBlock.plantRowSpacing) {
          ForEach(plants) { plant in
            plantRow(plant)
              .frame(height: PassportDocumentBlock.plantRowHeight)
          }
        }
      }
    case .practice:
      VStack(alignment: .leading, spacing: 0) {
        eyebrow("PRACTICE", symbol: "wind", tint: .lavenderMist)
        practice
          .frame(height: PassportDocumentBlock.practiceHeight)
      }
    case .compassion:
      VStack(alignment: .leading, spacing: 0) {
        eyebrow("COMPASSION", symbol: "heart.fill", tint: .heartInk)
        compassion
          .frame(height: PassportDocumentBlock.compassionPanelHeight(causes: passport.compassion.count))
      }
    case .journeys:
      VStack(alignment: .leading, spacing: 0) {
        eyebrow("JOURNEYS", symbol: "sparkles", tint: GardenColor.sunbeam)
        journeys
          .frame(height: PassportDocumentBlock.journeysHeight)
      }
    }
  }

  private func eyebrow(_ title: LocalizedStringKey, symbol: String, tint: Color) -> some View {
    HStack(spacing: 6) {
      Image(systemName: symbol)
        .font(.printEyebrow)
        .foregroundStyle(tint)
      Text(title)
        .font(.printEyebrow)
        .capsTracking(.passportPrintTracking)
        .foregroundStyle(.deepPlum)
    }
    .frame(height: PassportDocumentBlock.eyebrowHeight, alignment: .top)
  }

  // MARK: Garden

  private func plantRow(_ plant: PassportPlant) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(verbatim: plant.name)
          .font(.printTitle)
          .foregroundStyle(.deepPlum)
        Text(verbatim: plant.tagline)
          .font(.printCaption)
          .foregroundStyle(.driftGrey)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text(verbatim: sunlightLine(plant))
          .font(.printCaption)
          .foregroundStyle(GardenColor.sunbeam)
      }
      HStack(alignment: .top, spacing: 8) {
        ForEach(plant.stages) { stage in
          VStack(spacing: 4) {
            PassportPrintedPortrait(stage: stage, palette: plant.palette, artwork: artwork, diameter: 44)
              .opacity(stage.isReached ? 1 : 0.32)
              .grayscale(stage.isReached ? 0 : 0.8)
            Text(verbatim: stage.name)
              .font(.printBody)
              .foregroundStyle(.deepPlum)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
            stageDate(stage)
              .font(.printFine)
              .foregroundStyle(.driftGrey)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
          }
          .frame(maxWidth: .infinity)
        }
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.passportLight.opacity(0.6), in: RoundedRectangle(cornerRadius: .passportPrintPanel, style: .continuous))
  }

  @ViewBuilder
  private func stageDate(_ stage: PassportStage) -> some View {
    switch stage.reach {
    case .ahead: Text("Still growing")
    case .reached(nil): Text("Reached")
    case .reached(let day?): Text(verbatim: day.formatted(.medium, locale: locale))
    }
  }

  private func sunlightLine(_ plant: PassportPlant) -> String {
    let bundle = Bundle.localized(for: locale)
    let sunlight = plant.sunlight.formatted(.number.locale(locale))
    guard let next = plant.nextStage, let goal = plant.nextThreshold else {
      return String(localized: "Fully grown, \(sunlight) sunlight", bundle: bundle, locale: locale)
    }
    let goalText = goal.formatted(.number.locale(locale))
    return String(localized: "\(sunlight)/\(goalText) sunlight to \(next.name)", bundle: bundle, locale: locale)
  }

  // MARK: Practice

  private var practice: some View {
    HStack(spacing: 10) {
      ForEach(PassportCopy.practiceFacts(passport.practice), id: \.fact) { entry in
        VStack(spacing: 2) {
          Text(entry.count.formatted(.number.locale(locale)))
            .font(.printFigure)
            .foregroundStyle(.deepPlum)
          Text(verbatim: PassportCopy.practiceLabel(entry.fact, count: entry.count, locale: locale))
            .font(.printCaption)
            .foregroundStyle(.driftGrey)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.passportLight.opacity(0.6), in: RoundedRectangle(cornerRadius: .passportPrintPanel, style: .continuous))
      }
    }
  }

  // MARK: Compassion

  private var compassion: some View {
    let total = max(passport.heartsSent, 1)
    return HStack(alignment: .center, spacing: 18) {
      ZStack {
        CompassionRing(
          segments: passport.compassion.map { cause in
            RingSegment(
              share: Double(cause.hearts) / Double(total),
              colors: (cause.category?.palette ?? .dusk).colors
            )
          },
          lineWidth: 8
        )
        VStack(spacing: 0) {
          Text(passport.heartsSent.formatted(.number.locale(locale)))
            .font(.printFigure)
            .foregroundStyle(.deepPlum)
          Text("hearts sent")
            .font(.printFine)
            .foregroundStyle(.driftGrey)
        }
      }
      .frame(width: PassportDocumentBlock.ringDiameter, height: PassportDocumentBlock.ringDiameter)

      VStack(alignment: .leading, spacing: 0) {
        ForEach(passport.compassion) { cause in
          HStack(spacing: 6) {
            Circle()
              .fill(LinearGradient(
                colors: (cause.category?.palette ?? .dusk).colors,
                startPoint: .top,
                endPoint: .bottom
              ))
              .frame(width: 8, height: 8)
            Text(verbatim: cause.label)
              .font(.printBody)
              .foregroundStyle(.deepPlum)
              .lineLimit(1)
            if let partner = cause.category?.partner.name {
              Text("with \(partner)")
                .font(.printCaption)
                .foregroundStyle(.driftGrey)
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let first = cause.firstGivenOn {
              Text("since \(first.formatted(.medium, locale: locale))")
                .font(.printFine)
                .foregroundStyle(.driftGrey)
            }
            Text(cause.hearts.formatted(.number.locale(locale)))
              .font(.printBody)
              .foregroundStyle(.deepPlum)
              .monospacedDigit()
              .frame(minWidth: 32, alignment: .trailing)
          }
          .frame(height: PassportDocumentBlock.causeRowHeight)
        }
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .background(Color.passportLight.opacity(0.6), in: RoundedRectangle(cornerRadius: .passportPrintPanel, style: .continuous))
  }

  // MARK: Journeys

  private var journeys: some View {
    HStack(spacing: 10) {
      journey(
        symbol: "wind",
        title: "First DEEP Session",
        detail: passport.practice.firstSessionOn.map { $0.formatted(.medium, locale: locale) }
      )
      journey(
        symbol: "globe.asia.australia.fill",
        title: "Global Pause",
        detail: passport.pause.attended > 0 ? journeyDetail(
          PassportCopy.nights(passport.pause.attended, locale: locale),
          since: passport.pause.firstOn
        ) : nil
      )
      journey(
        symbol: "envelope.fill",
        title: "Peace messages",
        detail: passport.peaceMessages.count > 0 ? journeyDetail(
          PassportCopy.peaceMessages(passport.peaceMessages.count, locale: locale),
          since: passport.peaceMessages.firstOn
        ) : nil
      )
    }
  }

  private func journeyDetail(_ figure: String, since day: CalendarDay?) -> String {
    guard let day else { return figure }
    let date = day.formatted(.medium, locale: locale)
    return String(localized: "\(figure) since \(date)", bundle: .localized(for: locale), locale: locale)
  }

  private func journey(symbol: String, title: LocalizedStringKey, detail: String?) -> some View {
    HStack(spacing: 8) {
      Image(systemName: symbol)
        .font(.printBody)
        .foregroundStyle(detail == nil ? Color.driftGrey.opacity(0.5) : GardenColor.sunbeam)
        .frame(width: 18)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.printBody)
          .foregroundStyle(.deepPlum)
        Group {
          if let detail {
            Text(verbatim: detail)
          } else {
            Text("Still ahead")
          }
        }
        .font(.printFine)
        .foregroundStyle(.driftGrey)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(10)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.passportLight.opacity(0.6), in: RoundedRectangle(cornerRadius: .passportPrintPanel, style: .continuous))
  }

  // MARK: Footer

  private var footer: some View {
    HStack(alignment: .center, spacing: 14) {
      if let issue = document.issue {
        PassportQRCode(text: issue.verifyURL.absoluteString)
          .frame(width: 60, height: 60)
          .accessibilityLabel(Text("Verification code"))
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: issue.displayCode)
            .font(.printCode)
            .foregroundStyle(.deepPlum)
          Text("Issued by DEEP on \(issuedOn(issue))")
            .font(.printCaption)
            .foregroundStyle(.deepPlum)
          Text("Check this passport at \(Self.readable(issue.verifyURL))")
            .font(.printFine)
            .foregroundStyle(.driftGrey)
          Text("Figures recorded by the DEEP app from the member's own practice. Name as given by the member.")
            .font(.printFine)
            .foregroundStyle(.driftGrey)
            .fixedSize(horizontal: false, vertical: true)
        }
      } else {
        RoundedRectangle(cornerRadius: .passportPrintSheet, style: .continuous)
          .strokeBorder(.waitingInk, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
          .frame(width: 60, height: 60)
        Text("A verification code and QR are added when you export.")
          .font(.printCaption)
          .foregroundStyle(.driftGrey)
      }
      Spacer(minLength: 0)
      Text("\(pageNumber) of \(document.pageCount)")
        .font(.printFine)
        .foregroundStyle(.driftGrey)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
  }

  private func issuedOn(_ issue: PassportIssueReference) -> String {
    var format = Date.FormatStyle.dateTime.day().month(.wide).year()
    format.timeZone = TimeZone(identifier: passport.timeZone) ?? .gmt
    format.calendar = locale.calendar
    return issue.issuedAt.formatted(format.locale(locale))
  }

  static func readable(_ url: URL) -> String {
    let string = url.absoluteString
    guard let range = string.range(of: "://") else { return string }
    return String(string[range.upperBound...])
  }
}

struct PassportPrintedPortrait: View {
  let stage: PassportStage?
  let palette: ArtworkPalette?
  let artwork: PassportArtwork
  let diameter: CGFloat
  var feathered = false

  var body: some View {
    Group {
      if let image = artwork.image(for: stage?.artURL) {
        Image(uiImage: image)
          .resizable()
          .scaledToFill()
      } else {
        ZStack {
          LinearGradient(
            colors: (palette ?? .mist).colors,
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
          Image(systemName: "leaf.fill")
            .resizable()
            .scaledToFit()
            .frame(width: diameter * 0.34)
            .foregroundStyle(Color.passportLight.opacity(0.85))
        }
      }
    }
    .frame(width: diameter, height: diameter)
    .clipShape(Circle())
    .overlay {
      if !feathered {
        Circle().fill(
          RadialGradient(
            colors: [Color.softLilac.opacity(0), Color.softLilac.opacity(0.22)],
            center: .center,
            startRadius: diameter * 0.3,
            endRadius: diameter / 2
          )
        )
      }
    }
    .mask {
      if feathered {
        RadialGradient(
          colors: [.black, .black, .black.opacity(0)],
          center: .center,
          startRadius: 0,
          endRadius: diameter / 2
        )
      } else {
        Circle()
      }
    }
  }
}

#if DEBUG
#Preview("Printed cover") {
  PassportDocumentCover(document: PassportDocument(issue: .sample()), artwork: .empty)
    .scaleEffect(0.6)
}

#Preview("Printed portfolio") {
  let document = PassportDocument(issue: .sample(.twoYears))
  PassportDocumentPortfolio(document: document, blocks: document.portfolioPages[0], artwork: .empty, pageNumber: 2)
    .scaleEffect(0.6)
}
#endif
