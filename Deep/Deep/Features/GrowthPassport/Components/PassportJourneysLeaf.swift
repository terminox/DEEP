import SwiftUI

struct PassportJourneysLeaf: View {
  let passport: GrowthPassport
  let stamping: PassportStamping

  @Environment(\.locale) private var locale

  private let roundDiameter: CGFloat = 122
  private let ovalSize = CGSize(width: 168, height: 112)

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      PassportLeafHeader(
        eyebrow: "JOURNEYS",
        symbol: "sparkles",
        tint: GardenColor.sunbeam,
        title: Text("Firsts along the way")
      )

      VStack(spacing: 4) {
        HStack(alignment: .top, spacing: 8) {
          firstSession
            .frame(maxWidth: .infinity)
          pause
            .frame(maxWidth: .infinity)
            .offset(y: 18)
        }
        messages
          .padding(.top, 22)
      }
      .frame(maxWidth: .infinity)

      Spacer(minLength: 0)
    }
  }

  // MARK: First DEEP Session

  @ViewBuilder
  private var firstSession: some View {
    if let first = passport.practice.firstSessionOn {
      PassportStampPress(stamping: stamping, order: 0, tilt: PassportJitter.angle(3)) {
        PassportRoundStamp(
          top: String(localized: "FIRST DEEP SESSION", bundle: .localized(for: locale), locale: locale),
          bottom: first.formatted(.year, locale: locale),
          diameter: roundDiameter,
          ink: .journeyInk,
          wear: 2
        ) {
          VStack(spacing: 1) {
            Image(systemName: "wind")
              .font(DeepType.sectionTitle)
            Text(verbatim: first.formatted(.dayMonth, locale: locale).uppercased(with: locale))
              .font(DeepType.caption.weight(.bold).monospacedDigit())
              .lineLimit(1)
              .minimumScaleFactor(0.6)
          }
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("First DEEP Session, \(first.formatted(.long, locale: locale))"))
    } else {
      PassportWaitingRound(
        title: "Still ahead",
        detail: String(localized: "Your first DEEP Session", bundle: .localized(for: locale), locale: locale),
        diameter: roundDiameter
      )
      .rotationEffect(.degrees(PassportJitter.angle(1) / 2))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("Your first DEEP Session, still ahead"))
    }
  }

  // MARK: Global Pause

  @ViewBuilder
  private var pause: some View {
    let attended = passport.pause.attended
    if attended > 0 {
      PassportStampPress(stamping: stamping, order: 1, tilt: PassportJitter.angle(4)) {
        PassportRoundStamp(
          top: String(localized: "PAUSED WITH THE WORLD", bundle: .localized(for: locale), locale: locale),
          bottom: String(localized: "GLOBAL PAUSE", bundle: .localized(for: locale), locale: locale),
          diameter: roundDiameter,
          ink: .pauseInk,
          wear: 1
        ) {
          VStack(spacing: 0) {
            Image(systemName: "globe.asia.australia.fill")
              .font(DeepType.caption)
            Text(attended.formatted(.number.locale(locale)))
              .font(DeepType.sectionTitle.weight(.bold).monospacedDigit())
              .lineLimit(1)
              .minimumScaleFactor(0.6)
            Text(verbatim: PassportCopy.nightLabel(attended, locale: locale).uppercased(with: locale))
              .font(DeepType.micro)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
            if let first = passport.pause.firstOn {
              Text(verbatim: first.formatted(.medium, locale: locale).uppercased(with: locale))
                .font(DeepType.micro.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
          }
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: pauseSummary(attended)))
    } else {
      PassportWaitingRound(
        title: "Still ahead",
        detail: String(localized: "Your first Global Pause", bundle: .localized(for: locale), locale: locale),
        diameter: roundDiameter
      )
      .rotationEffect(.degrees(PassportJitter.angle(2) / 2))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text("Your first Global Pause, still ahead"))
    }
  }

  private func pauseSummary(_ attended: Int) -> String {
    let nights = PassportCopy.nights(attended, locale: locale)
    let bundle = Bundle.localized(for: locale)
    guard let first = passport.pause.firstOn else {
      return String(localized: "Global Pause, \(nights)", bundle: bundle, locale: locale)
    }
    let date = first.formatted(.long, locale: locale)
    return String(localized: "Global Pause, \(nights) since \(date)", bundle: bundle, locale: locale)
  }

  // MARK: Peace messages

  @ViewBuilder
  private var messages: some View {
    let count = passport.peaceMessages.count
    if count > 0 {
      PassportStampPress(stamping: stamping, order: 2, tilt: PassportJitter.angle(5)) {
        VStack(spacing: 3) {
          Image(systemName: "envelope.fill")
            .font(DeepType.body)
          Text(verbatim: PassportCopy.peaceMessages(count, locale: locale).uppercased(with: locale))
            .font(DeepType.micro.weight(.bold))
            .tracking(.passportStampTracking)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
          if let first = passport.peaceMessages.firstOn {
            Text("SINCE \(first.formatted(.medium, locale: locale).uppercased(with: locale))")
              .font(DeepType.micro.monospacedDigit())
              .lineLimit(1)
              .minimumScaleFactor(0.7)
          }
        }
        .padding(.horizontal, 26)
        .frame(width: ovalSize.width, height: ovalSize.height)
        .background {
          ZStack {
            Ellipse().stroke(lineWidth: 2).padding(1)
            Ellipse().stroke(lineWidth: 0.8).padding(6)
          }
        }
        .foregroundStyle(.messageInk)
        .mask { PassportTexture.wearImage(3).resizable() }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: messageSummary(count)))
    } else {
      PassportWaitingSlot(outline: Ellipse(), title: "Your first peace message")
        .frame(width: ovalSize.width, height: ovalSize.height)
        .rotationEffect(.degrees(PassportJitter.angle(6) / 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Your first peace message, still ahead"))
    }
  }

  private func messageSummary(_ count: Int) -> String {
    let messages = PassportCopy.peaceMessages(count, locale: locale)
    guard let first = passport.peaceMessages.firstOn else { return messages }
    let date = first.formatted(.long, locale: locale)
    return String(localized: "\(messages) since \(date)", bundle: .localized(for: locale), locale: locale)
  }
}

#if DEBUG
#Preview("Journeys, six months") {
  PassportLeafPreview {
    PassportJourneysLeaf(passport: .sixMonths, stamping: .inked)
  }
}

#Preview("Journeys, first week") {
  PassportLeafPreview {
    PassportJourneysLeaf(passport: .firstWeek, stamping: .inked)
  }
}

#Preview("Journeys, none yet") {
  PassportLeafPreview {
    PassportJourneysLeaf(passport: .newcomer, stamping: .inked)
  }
}
#endif
