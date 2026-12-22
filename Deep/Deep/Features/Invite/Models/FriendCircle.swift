import Foundation

/// Someone the member joined DEEP with. `id` is the *invitation's* id: a
/// member's own id never leaves the server.
struct Friend: Identifiable, Hashable, Sendable {
  let id: String
  let displayName: String
  let joinedAt: Date
}

/// Everything the server says about the member's invites, from one call.
struct FriendCircle: Equatable, Sendable {
  /// The member's own code, the same for as long as the account lives.
  var code: InviteCode?
  /// Hearts each side receives after a friend's first practice. Zero while the
  /// gift is switched off.
  var giftHearts = 0
  /// Hearts this member has already received through invites.
  var heartsReceived = 0
  /// True for a new member nobody has invited yet.
  var canAcceptInvite = false
  var invitedBy: Friend?
  /// Friends who joined through this member, newest first.
  var friends: [Friend] = []
}

enum InviteRefusal: Equatable {
  case unknownCode
  case ownCode
  case tooLate
  case alreadyJoined
  case tooSoon
  case unreachable

  init(_ error: any Error) {
    guard case let APIError.http(_, code, _) = error else {
      self = .unreachable
      return
    }
    switch code {
    case "invite_not_found": self = .unknownCode
    case "own_invite": self = .ownCode
    case "invite_not_eligible": self = .tooLate
    case "already_invited": self = .alreadyJoined
    case "rate_limited": self = .tooSoon
    default: self = .unreachable
    }
  }

  /// Whether asking again with the same code can never work.
  var isFinal: Bool {
    switch self {
    case .unknownCode, .ownCode, .tooLate, .alreadyJoined: true
    case .tooSoon, .unreachable: false
    }
  }

  var message: String {
    switch self {
    case .unknownCode:
      String(localized: "We couldn't find that invite. Check the code and try again.", bundle: .app, locale: .app)
    case .ownCode:
      String(localized: "That's your own invite. It's for sharing with a friend.", bundle: .app, locale: .app)
    case .tooLate:
      String(localized: "Invites are for the first week on DEEP.", bundle: .app, locale: .app)
    case .alreadyJoined:
      String(localized: "You've already joined through a friend.", bundle: .app, locale: .app)
    case .tooSoon:
      String(localized: "Please wait a moment before trying again.", bundle: .app, locale: .app)
    case .unreachable:
      String(localized: "We couldn't reach DEEP just now. Check your connection and try again.", bundle: .app, locale: .app)
    }
  }
}
