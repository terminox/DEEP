import SwiftUI

/// The You tab's Friends subtab: a way to invite someone, and the people the
/// member joined DEEP with. Names and when they came, nothing about how anyone
/// practises.
///
/// Content only, like `PlaylistView`: the header, pills, scroll and atmosphere
/// belong to `YouView`.
struct FriendsView: View {
  @Environment(\.inviteStore) private var store

  @State private var isSharing = false
  @State private var isEnteringCode = false
  @State private var leaving: Friend?
  @State private var removeFailed = false

  var body: some View {
    VStack(spacing: .rhythm) {
      InviteFriendsCard(giftHearts: store.circle?.giftHearts ?? 0) { isSharing = true }

      content

      if store.circle?.canAcceptInvite == true {
        codeEntry
      }
    }
    .padding(.horizontal, .edge)
    .animation(.bloom, value: store.circle)
    .animation(.bloom, value: store.loadFailed)
    .task { await store.refreshIfNeeded() }
    .shareInviteSheet(.home, isPresented: $isSharing)
    .sheet(isPresented: $isEnteringCode) {
      InviteCodeSheet(buttonTitle: "Join my friend") { await store.accept($0) }
    }
    .alert(
      Text("Remove \(leaving?.displayName ?? "")?"),
      isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } }),
      presenting: leaving
    ) { friend in
      Button("Remove") { remove(friend) }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("You'll leave each other's friends. This can't be undone.")
    }
    .alert("We couldn't do that just now. Please try again.", isPresented: $removeFailed) {
      Button("OK", role: .cancel) {}
    }
  }

  @ViewBuilder
  private var content: some View {
    if let circle = store.circle {
      if circle.friends.isEmpty, circle.invitedBy == nil {
        empty
      } else {
        LazyVStack(spacing: 14) {
          ForEach(circle.friends) { friend in
            FriendRow(friend: friend, hasInvitedMember: false) { leaving = friend }
          }
          if let inviter = circle.invitedBy {
            FriendRow(friend: inviter, hasInvitedMember: true) { leaving = inviter }
          }
        }
      }
    } else if store.loadFailed {
      failure
    } else {
      skeleton
    }
  }

  private var empty: some View {
    Text("When a friend joins through your invite, you'll see them here.")
      .font(DeepType.caption)
      .foregroundStyle(.driftGrey)
      .multilineTextAlignment(.center)
      .frame(maxWidth: 260)
      .frame(maxWidth: .infinity)
      .padding(.top, .rhythm)
  }

  private var codeEntry: some View {
    VStack(spacing: 4) {
      if let refusal = store.signUpRefusal {
        Text(refusal.message)
          .font(DeepType.caption)
          .foregroundStyle(.driftGrey)
          .multilineTextAlignment(.center)
      }
      Button {
        isEnteringCode = true
      } label: {
        Text("I have an invite code")
          .font(DeepType.caption.weight(.medium))
          .foregroundStyle(.deepPlum)
          .frame(maxWidth: .infinity, minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.softPress)
    }
  }

  private var failure: some View {
    VStack(spacing: 14) {
      Text("We couldn't reach your friends just now.")
        .font(DeepType.body)
        .foregroundStyle(.driftGrey)
        .multilineTextAlignment(.center)
      Button {
        Task { await store.refresh() }
      } label: {
        Text("Try again")
          .font(DeepType.body.weight(.medium))
          .foregroundStyle(.deepPlum)
          .padding(.horizontal, 22)
          .padding(.vertical, 12)
          .frostedCard(cornerRadius: .chip)
      }
      .buttonStyle(.softPress)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, .rhythm)
  }

  private var skeleton: some View {
    HStack(spacing: 14) {
      SkeletonBlock(cornerRadius: .chip)
        .frame(width: 48, height: 48)
      VStack(alignment: .leading, spacing: 8) {
        SkeletonTextLine(width: 120)
        SkeletonTextLine(width: 90)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(12)
    .frostedCard()
    .skeletonBreath()
    .accessibilityHidden(true)
  }

  private func remove(_ friend: Friend) {
    Task {
      do {
        try await store.remove(friend)
      } catch {
        removeFailed = true
      }
    }
  }
}

#if DEBUG
#Preview("Friends") {
  FriendsPreview(store: .preview(.sample))
}

#Preview("Friends — none yet, can still accept") {
  FriendsPreview(store: .preview(.newcomer))
}

#Preview("Friends — unreachable") {
  FriendsPreview(store: .preview(isOffline: true))
}

private struct FriendsPreview: View {
  let store: InviteStore

  var body: some View {
    ScrollView {
      FriendsView()
        .padding(.vertical, .rhythm)
    }
    .background { AtmosphereBackground() }
    .environment(\.inviteStore, store)
  }
}
#endif
