import SwiftUI

struct PassportCompassionLeaf: View {
  let passport: GrowthPassport
  let stamping: PassportStamping

  @Environment(\.locale) private var locale

  private enum Slot: Hashable {
    case cause(PassportCause)
    case room
  }

  /// The open slot keeps the count even so the visas pair up.
  private var slots: [Slot] {
    var slots = passport.compassion.map(Slot.cause)
    if slots.isEmpty || (slots.count % 2 == 1 && slots.count < CompassionLibrary.categories.count) {
      slots.append(.room)
    }
    return slots
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      PassportLeafHeader(
        eyebrow: "COMPASSION",
        symbol: "heart.fill",
        tint: .heartInk,
        title: Text("Where your hearts went")
      )

      HStack(spacing: 8) {
        Image(systemName: "heart.fill")
          .foregroundStyle(.heartInk)
          .accessibilityHidden(true)
        Group {
          if passport.compassion.isEmpty {
            Text("Hearts you send to a cause are stamped here.")
          } else {
            Text(verbatim: PassportCopy.heartsSummary(
              hearts: passport.heartsSent,
              causes: passport.compassion.count,
              locale: locale
            ))
          }
        }
        .foregroundStyle(.deepPlum)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .font(DeepType.caption)
      .accessibilityElement(children: .combine)

      visas
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 4)
    }
  }

  private var visas: some View {
    let slots = slots
    let rows = stride(from: 0, to: slots.count, by: 2).map { Array(slots[$0..<min($0 + 2, slots.count)]) }
    let rowHeight = PassportVisaStamp.size.height - 6
    return GeometryReader { proxy in
      let needed = CGFloat(rows.count) * rowHeight + 6
      let scale = min(1, proxy.size.height / max(needed, 1))
      Grid(horizontalSpacing: 4, verticalSpacing: -6) {
        ForEach(rows.indices, id: \.self) { row in
          GridRow {
            ForEach(rows[row].indices, id: \.self) { column in
              cell(rows[row][column], order: row * 2 + column)
                .gridCellColumns(rows[row].count == 1 ? 2 : 1)
            }
          }
        }
      }
      .scaleEffect(scale, anchor: .top)
      .frame(width: proxy.size.width, alignment: .top)
    }
  }

  @ViewBuilder
  private func cell(_ slot: Slot, order: Int) -> some View {
    switch slot {
    case .cause(let cause):
      PassportStampPress(stamping: stamping, order: order, tilt: PassportJitter.angle(order + 1)) {
        PassportVisaStamp(cause: cause, locale: locale, wear: order)
      }
      .offset(x: PassportJitter.nudge(order))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(verbatim: PassportCopy.causeSummary(cause, locale: locale)))
    case .room:
      PassportWaitingSlot(
        outline: RoundedRectangle(cornerRadius: .passportVisa, style: .continuous),
        title: "Room for your next cause"
      )
      .frame(width: PassportVisaStamp.size.width, height: PassportVisaStamp.size.height)
      .rotationEffect(.degrees(PassportJitter.angle(order) / 2))
    }
  }
}

#if DEBUG
#Preview("Compassion, three causes") {
  PassportLeafPreview {
    PassportCompassionLeaf(passport: .sixMonths, stamping: .inked)
  }
}

#Preview("Compassion, every cause") {
  PassportLeafPreview {
    PassportCompassionLeaf(passport: .twoYears, stamping: .inked)
  }
}

#Preview("Compassion, none yet") {
  PassportLeafPreview {
    PassportCompassionLeaf(passport: .newcomer, stamping: .inked)
  }
}
#endif
