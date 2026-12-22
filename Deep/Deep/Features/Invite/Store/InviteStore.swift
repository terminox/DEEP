import SwiftUI
import Observation

/// Invites, in both directions: the link this member sends, the friends it
/// brought, and an invite that brought *this* person here and is still waiting
/// for an account or an answer.
///
/// An invite arrives before there is anyone to attach it to: from a tapped
/// link, a pasted one or a typed code, often on a phone that has only just
/// installed DEEP. So it is kept on the device until it is settled. Nothing is
/// sent until the person has agreed, because accepting shows their name to
/// whoever invited them.
@MainActor
@Observable
final class InviteStore {
  /// An invite waiting on this device.
  struct Invitation: Equatable, Codable {
    let code: InviteCode
    /// Whether the person has said yes. An agreed invite is sent, and sent
    /// again on the next refresh if the network was away.
    var isAgreed = false
  }

  /// What the member hasn't heard yet. DEEP sends no push for either.
  enum News: Equatable {
    case joined([Friend])
    case hearts(Int)
  }

  private enum Key {
    static let invitation = "deep.invite.invitation"
    static let landing = "deep.invite.landing"
    static let code = "deep.invite.code"
    static let knownFriends = "deep.invite.knownFriends"
    static let knownHearts = "deep.invite.knownHearts"
  }

  /// The web address every invite link starts with.
  let baseURL: URL

  /// Nil until the first load lands.
  private(set) var circle: FriendCircle?
  /// The first load failed and there is nothing to show.
  private(set) var loadFailed = false
  private(set) var invitation: Invitation?
  private(set) var news: News?
  /// Why an invite agreed to at sign-up came to nothing, for the Friends list
  /// to explain. Sign-up itself never waits on the answer.
  private(set) var signUpRefusal: InviteRefusal?

  /// Called when invites have brought hearts since the last answer, so the
  /// balance on screen can catch up.
  @ObservationIgnored var heartsArrived: () -> Void = {}

  @ObservationIgnored private let remote: any FriendsRemote
  @ObservationIgnored private let defaults: UserDefaults
  /// Moves on at every reset, so an answer meant for the last member is dropped.
  @ObservationIgnored private var account = 0
  /// Friends taken away on this phone, so an answer already on its way can't
  /// bring one back.
  @ObservationIgnored private var removedIDs: Set<String> = []

  init(remote: any FriendsRemote, baseURL: URL, defaults: UserDefaults = .standard) {
    self.remote = remote
    self.baseURL = baseURL
    self.defaults = defaults
    self.invitation = defaults.data(forKey: Key.invitation)
      .flatMap { try? JSONDecoder().decode(Invitation.self, from: $0) }
  }

  // MARK: - Sending

  /// The link to share, carrying the member's code once it is known. The code
  /// is remembered, so an offline share still says who it is from.
  func url(to destination: InviteDestination) -> URL {
    let code = circle?.code ?? defaults.string(forKey: Key.code).flatMap(InviteCode.init)
    return InviteLink(destination: destination, code: code).url(from: baseURL)
  }

  // MARK: - Receiving

  /// The invite to ask a signed-in member about: one they haven't answered and
  /// can still accept.
  var offer: InviteCode? {
    guard let invitation, !invitation.isAgreed, circle?.canAcceptInvite == true else { return nil }
    return invitation.code
  }

  /// Keeps an invite until it can be answered.
  func keep(_ code: InviteCode) {
    guard code != circle?.code, invitation?.code != code else { return }
    signUpRefusal = nil
    setInvitation(Invitation(code: code))
  }

  /// Keeps an invite that arrived during onboarding, and where it should land
  /// once onboarding is done.
  func keepForLater(_ link: InviteLink) {
    defaults.set(link.destination.rawValue, forKey: Key.landing)
    if let code = link.code { keep(code) }
  }

  /// Hands over where the invite lands, once.
  func takeLanding() -> InviteDestination? {
    defer { defaults.removeObject(forKey: Key.landing) }
    return defaults.string(forKey: Key.landing).flatMap(InviteDestination.init(rawValue:))
  }

  /// The person saw what accepting shares and carried on.
  func agree() {
    guard var invitation else { return }
    invitation.isAgreed = true
    setInvitation(invitation)
  }

  func decline() {
    setInvitation(nil)
  }

  /// Sends the agreed invite. A refusal that can't change ends it; anything
  /// else leaves it for the next refresh.
  func acceptAgreed() async {
    guard let invitation, invitation.isAgreed else { return }
    let member = account
    guard let refusal = await accept(invitation.code),
          refusal.isFinal, member == account
    else { return }
    setInvitation(nil)
    signUpRefusal = refusal
  }

  /// Accepts now, for someone looking at the answer. Nil means there is nothing
  /// to explain: they're joined, or signed out before the answer came.
  func accept(_ code: InviteCode) async -> InviteRefusal? {
    let member = account
    do {
      let circle = try await remote.accept(code)
      guard member == account else { return nil }
      setInvitation(nil)
      signUpRefusal = nil
      apply(circle)
      return nil
    } catch {
      return InviteRefusal(error)
    }
  }

  private func setInvitation(_ invitation: Invitation?) {
    self.invitation = invitation
    if let data = invitation.flatMap({ try? JSONEncoder().encode($0) }) {
      defaults.set(data, forKey: Key.invitation)
    } else {
      defaults.removeObject(forKey: Key.invitation)
    }
  }

  // MARK: - Friends

  /// Sends an agreed invite that is still waiting, then loads the circle. A
  /// failure keeps whatever is already on screen.
  func refresh() async {
    await acceptAgreed()
    let member = account
    do {
      let circle = try await remote.circle()
      guard member == account else { return }
      apply(circle)
    } catch {
      guard member == account else { return }
      loadFailed = circle == nil
    }
  }

  func refreshIfNeeded() async {
    guard circle == nil else { return }
    await refresh()
  }

  /// Takes a friend off the list right away and tells the server. Throws, with
  /// the list as it was, if the server refuses.
  func remove(_ friend: Friend) async throws {
    let member = account
    let before = circle
    removedIDs.insert(friend.id)
    circle = circle.map(withoutRemoved)
    do {
      try await remote.remove(friendID: friend.id)
    } catch {
      guard member == account else { return }
      removedIDs.remove(friend.id)
      circle = before
      throw error
    }
  }

  /// The member has read the news on screen. Anything else waiting comes next.
  func acknowledgeNews() {
    guard let circle, let news else { return }
    switch news {
    case .joined: defaults.set(circle.friends.map(\.id), forKey: Key.knownFriends)
    case .hearts: defaults.set(circle.heartsReceived, forKey: Key.knownHearts)
    }
    self.news = latestNews(in: circle)
  }

  private func latestNews(in circle: FriendCircle) -> News? {
    let known = defaults.stringArray(forKey: Key.knownFriends) ?? []
    let joined = circle.friends.filter { !known.contains($0.id) }
    if !joined.isEmpty { return .joined(joined) }
    let hearts = circle.heartsReceived - defaults.integer(forKey: Key.knownHearts)
    return hearts > 0 ? .hearts(hearts) : nil
  }

  private func apply(_ answer: FriendCircle) {
    let circle = withoutRemoved(answer)
    if circle.heartsReceived > (self.circle?.heartsReceived ?? 0) { heartsArrived() }
    self.circle = circle
    loadFailed = false
    if let code = circle.code { defaults.set(code.value, forKey: Key.code) }

    // The first answer on this phone is where noticing starts: what came before
    // it isn't news.
    if defaults.stringArray(forKey: Key.knownFriends) == nil {
      defaults.set(circle.friends.map(\.id), forKey: Key.knownFriends)
      defaults.set(circle.heartsReceived, forKey: Key.knownHearts)
    }
    news = latestNews(in: circle)

    // An invite nobody has answered is moot once it can't be accepted.
    if let invitation, !invitation.isAgreed,
       !circle.canAcceptInvite || invitation.code == circle.code {
      setInvitation(nil)
    }
  }

  private func withoutRemoved(_ circle: FriendCircle) -> FriendCircle {
    var circle = circle
    circle.friends.removeAll { removedIDs.contains($0.id) }
    if let inviter = circle.invitedBy, removedIDs.contains(inviter.id) { circle.invitedBy = nil }
    return circle
  }

  /// Forgets everything for the signed-out member, so the next account on this
  /// phone starts with no friends, no code and no invite.
  func resetLocalState() {
    account += 1
    circle = nil
    loadFailed = false
    invitation = nil
    news = nil
    signUpRefusal = nil
    removedIDs = []
    for key in [Key.invitation, Key.landing, Key.code, Key.knownFriends, Key.knownHearts] {
      defaults.removeObject(forKey: key)
    }
  }
}

extension EnvironmentValues {
  /// Invites and friends. `AppDependencies` builds the live store; the default
  /// runs on the in-memory mock so previews stay hermetic.
  @Entry var inviteStore: InviteStore = .hermetic
}

extension InviteStore {
  /// One shared instance: `@Entry` asks for its default on every read, and each
  /// preview store opens settings of its own.
  fileprivate static let hermetic = preview()

  /// A store over the in-memory mock with settings of its own, so a preview
  /// never touches the app's.
  static func preview(
    _ circle: FriendCircle = .alone,
    invitation: InviteCode? = nil,
    isOffline: Bool = false
  ) -> InviteStore {
    let suite = "deep.invite.preview.\(UUID().uuidString)"
    let remote = MockFriendsRemote(circle)
    remote.failsFetch = isOffline
    let store = InviteStore(
      remote: remote,
      baseURL: InviteLink.basePlaceholder,
      defaults: UserDefaults(suiteName: suite) ?? .standard
    )
    if let invitation { store.keep(invitation) }
    return store
  }
}
