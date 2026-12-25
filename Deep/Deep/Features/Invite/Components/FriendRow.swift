import SwiftUI

/// One friend: their initial, their name, and how they came to be here. The
/// frosted row the playlist uses, with its menu in plain sight: leaving someone
/// is a privacy choice, so it can't hide behind a long press.
struct FriendRow: View {
  let friend: Friend
  let hasInvitedMember: Bool
  let remove: () -> Void

  private static let portraitDiameter: CGFloat = 48

  var body: some View {
    HStack(spacing: 14) {
      portrait
      VStack(alignment: .leading, spacing: 3) {
        Text(verbatim: friend.displayName)
          .font(DeepType.body.weight(.medium))
          .foregroundStyle(.deepPlum)
          .lineLimit(2)
        Group {
          if hasInvitedMember {
            Text("Invited you")
          } else {
            Text("Joined \(friend.joinedAt, format: .dateTime.day().month(.wide).year())")
          }
        }
        .font(DeepType.caption)
        .foregroundStyle(.driftGrey)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      menu
    }
    .padding(12)
    .frostedCard()
    .accessibilityElement(children: .combine)
    .accessibilityAction(named: "Remove friend", remove)
  }

  private var menu: some View {
    Menu {
      Button(action: remove) {
        Label("Remove friend", systemImage: "person.badge.minus")
      }
    } label: {
      Image(systemName: "ellipsis")
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
    .menuIndicator(.hidden)
    .accessibilityHidden(true)
  }

  private var portrait: some View {
    Text(verbatim: friend.initial)
      .font(DeepType.displayTitle)
      .foregroundStyle(.white)
      .dynamicTypeSize(.large)
      .frame(width: Self.portraitDiameter, height: Self.portraitDiameter)
      .background {
        Circle()
          .fill(
            LinearGradient(
              colors: [.softLilac, .lavenderMist],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
          .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
      }
      .accessibilityHidden(true)
  }
}

extension Friend {
  /// The letter their name starts with. Thai writes some vowels before the
  /// consonant they follow, so "เมย์" begins with ม.
  var initial: String {
    let name = displayName.trimmingCharacters(in: .whitespaces)
    let letter = name.first { !"เแโใไ".contains($0) } ?? name.first
    return letter.map { String($0).uppercased() } ?? ""
  }
}

#Preview("Friend rows") {
  ZStack {
    AtmosphereBackground()
    VStack(spacing: 14) {
      ForEach(FriendCircle.sample.friends) { friend in
        FriendRow(friend: friend, hasInvitedMember: false) {}
      }
      FriendRow(
        friend: Friend(id: "i", displayName: "เมย์", joinedAt: .now),
        hasInvitedMember: true
      ) {}
    }
    .padding(.edge)
  }
}
