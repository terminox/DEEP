import Foundation

/// The backend seam for invites and the friends they bring. `InviteStore`
/// depends on this protocol so previews and tests run against
/// `MockFriendsRemote` with no network — the `ModerationRemote` pattern.
///
/// Every call needs a signed-in member.
@MainActor
protocol FriendsRemote: AnyObject {
  func circle() async throws -> FriendCircle
  /// Joins the member to whoever owns `code`. Idempotent server-side.
  func accept(_ code: InviteCode) async throws -> FriendCircle
  /// Takes a friend away from both people, for good.
  func remove(friendID: String) async throws
}

// MARK: - API

@MainActor
final class APIFriendsRemote: FriendsRemote {
  private let client: APIClient

  init(client: APIClient) {
    self.client = client
  }

  func circle() async throws -> FriendCircle {
    let dto: FriendCircleDTO = try await client.request("/me/friends")
    return Self.circle(from: dto)
  }

  func accept(_ code: InviteCode) async throws -> FriendCircle {
    let dto: FriendCircleDTO = try await client.request(
      "/me/invite/accept",
      method: "POST",
      body: InviteAcceptRequestDTO(code: code.value)
    )
    return Self.circle(from: dto)
  }

  func remove(friendID: String) async throws {
    try await client.request(
      "/me/friends/\(friendID)",
      method: "DELETE",
      as: OKResponseDTO.self
    )
  }

  // MARK: Mapping

  static func circle(from dto: FriendCircleDTO) -> FriendCircle {
    FriendCircle(
      code: InviteCode(dto.code),
      giftHearts: dto.giftHearts,
      heartsReceived: dto.heartsReceived,
      canAcceptInvite: dto.canAcceptInvite,
      invitedBy: dto.invitedBy.map(friend(from:)),
      friends: dto.friends.map(friend(from:))
    )
  }

  private static func friend(from dto: FriendDTO) -> Friend {
    Friend(
      id: dto.id,
      displayName: dto.displayName,
      joinedAt: isoFormatter.date(from: dto.joinedAt) ?? .now
    )
  }

  private static let isoFormatter: ISO8601DateFormatter = {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter
  }()
}

// MARK: - Mock

/// Hermetic stand-in for previews and tests: one circle in memory, a scripted
/// answer for accepting, and a record of what was asked.
@MainActor
final class MockFriendsRemote: FriendsRemote {
  var current: FriendCircle
  /// Thrown by the next accepts until cleared.
  var acceptFailure: (any Error)?
  var failsFetch = false
  var failsRemove = false

  private(set) var acceptedCodes: [InviteCode] = []
  private(set) var removedIDs: [String] = []

  init(_ circle: FriendCircle = .alone) {
    self.current = circle
  }

  func circle() async throws -> FriendCircle {
    if failsFetch { throw APIError.transport("offline") }
    return current
  }

  func accept(_ code: InviteCode) async throws -> FriendCircle {
    acceptedCodes.append(code)
    if let acceptFailure { throw acceptFailure }
    current.canAcceptInvite = false
    current.invitedBy = Friend(id: "invited-by", displayName: "Mali", joinedAt: .now)
    return current
  }

  func remove(friendID: String) async throws {
    if failsRemove { throw APIError.transport("offline") }
    removedIDs.append(friendID)
    current.friends.removeAll { $0.id == friendID }
    if current.invitedBy?.id == friendID { current.invitedBy = nil }
  }
}

extension FriendCircle {
  static let alone = FriendCircle(code: InviteCode("K7M2Q9XH"), giftHearts: 5)

  /// A new member who can still say who invited them.
  static let newcomer = FriendCircle(
    code: InviteCode("K7M2Q9XH"), giftHearts: 5, canAcceptInvite: true
  )

  static let sample = FriendCircle(
    code: InviteCode("K7M2Q9XH"),
    giftHearts: 5,
    heartsReceived: 10,
    invitedBy: Friend(id: "i-0", displayName: "Mali", joinedAt: Date().addingTimeInterval(-86_400 * 40)),
    friends: [
      Friend(id: "i-1", displayName: "Haruki", joinedAt: Date().addingTimeInterval(-3600)),
      Friend(id: "i-2", displayName: "Camille", joinedAt: Date().addingTimeInterval(-86_400 * 12)),
    ]
  )
}
