import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Deep

/// Codes and links, read the way people and messengers mangle them.
@MainActor
struct InviteLinkTests {
  private let base = InviteLink.basePlaceholder

  private func link(_ string: String) -> InviteLink? {
    InviteLink(url: URL(string: string)!, baseURL: base)
  }

  @Test(arguments: ["K7M2Q9XH", "k7m2-q9xh", " K7M2 Q9XH ", "K7M2–Q9XH".replacingOccurrences(of: "–", with: "-")])
  func readsACodeHoweverItWasTyped(_ typed: String) {
    #expect(InviteCode(typed)?.value == "K7M2Q9XH")
  }

  @Test func readsLookAlikesAsTheServerDoes() {
    #expect(InviteCode("OIL00000") == InviteCode("01100000"))
  }

  @Test(arguments: ["", "K7M2Q9X", "K7M2Q9XHH", "K7M2Q9X!", "K7M2Q9XU", "เชิญเพื่อน"])
  func refusesWhatCannotBeACode(_ typed: String) {
    #expect(InviteCode(typed) == nil)
  }

  @Test func showsACodeInTwoHalves() {
    #expect(InviteCode("K7M2Q9XH")?.display == "K7M2-Q9XH")
  }

  @Test(arguments: InviteDestination.allCases)
  func aSharedLinkOpensWhatWasShared(_ destination: InviteDestination) {
    for code in [InviteCode("K7M2Q9XH"), nil] {
      let sent = InviteLink(destination: destination, code: code)
      #expect(InviteLink(url: sent.url(from: base), baseURL: base) == sent)
    }
  }

  @Test func ignoresTrackingAndTrailingSlashes() {
    let expected = InviteLink(destination: .session, code: InviteCode("K7M2Q9XH"))
    #expect(link("https://DeepPeace.Space/invite/session/k7m2-q9xh/?openExternalBrowser=1#x") == expected)
  }

  @Test func anOddInviteStillOpensSomewhere() {
    #expect(link("https://deeppeace.space/invite/moonwalk/K7M2Q9XH")
      == InviteLink(destination: .home, code: InviteCode("K7M2Q9XH")))
    #expect(link("https://deeppeace.space/invite/garden/broken") == InviteLink(destination: .garden))
  }

  @Test func readsAPastedLinkOrCode() {
    #expect(InviteLink(pasted: "https://deeppeace.space/invite/garden/K7M2Q9XH\n", baseURL: base)
      == InviteLink(destination: .garden, code: InviteCode("K7M2Q9XH")))
    #expect(InviteLink(pasted: "k7m2-q9xh", baseURL: base)
      == InviteLink(destination: .home, code: InviteCode("K7M2Q9XH")))
    #expect(InviteLink(pasted: "https://example.com/recipe", baseURL: base) == nil)
  }

  @Test func theShippedLinkIsTheOneTheWebServes() {
    #expect(AppConfig.current.inviteURL.absoluteString == "https://deeppeace.space/invite")
  }
}

/// The invite's life on the device: kept until answered, sent only once agreed,
/// and gone with the account.
@MainActor
struct InviteStoreTests {
  private let code = InviteCode("AAAABBBB")!
  private let defaults = UserDefaults(suiteName: "deep.invite.tests.\(UUID().uuidString)")!

  private func makeStore(
    _ circle: FriendCircle = .newcomer
  ) -> (store: InviteStore, remote: MockFriendsRemote) {
    let remote = MockFriendsRemote(circle)
    return (InviteStore(remote: remote, baseURL: InviteLink.basePlaceholder, defaults: defaults), remote)
  }

  @Test func anInviteSurvivesARelaunchBeforeSignUp() {
    makeStore().store.keepForLater(InviteLink(destination: .garden, code: code))

    let relaunched = makeStore().store
    #expect(relaunched.invitation?.code == code)
    #expect(relaunched.takeLanding() == .garden)
    #expect(relaunched.takeLanding() == nil)
  }

  @Test func nothingIsSentBeforeTheyAgree() async {
    let (store, remote) = makeStore()
    store.keep(code)
    await store.refresh()
    #expect(remote.acceptedCodes.isEmpty)
    #expect(store.offer == code)
  }

  @Test func decliningForgetsTheInvite() async {
    let (store, remote) = makeStore()
    store.keep(code)
    store.decline()
    store.agree()
    await store.refresh()
    #expect(remote.acceptedCodes.isEmpty)
    #expect(makeStore().store.invitation == nil)
  }

  @Test func anAgreedInviteIsSentAgainAfterAnOutage() async {
    let (store, remote) = makeStore()
    store.keep(code)
    store.agree()
    remote.acceptFailure = APIError.transport("offline")
    await store.acceptAgreed()
    #expect(store.invitation?.isAgreed == true)

    remote.acceptFailure = nil
    let (relaunched, second) = makeStore()
    await relaunched.refresh()
    #expect(second.acceptedCodes == [code])
    #expect(relaunched.circle?.invitedBy != nil)
    #expect(relaunched.invitation == nil)
  }

  @Test func aWrongCodeFromSignUpIsExplainedLater() async {
    let (store, remote) = makeStore()
    store.keep(code)
    store.agree()
    remote.acceptFailure = APIError.http(status: 404, code: "invite_not_found", message: "")
    await store.acceptAgreed()
    #expect(store.invitation == nil)
    #expect(store.signUpRefusal == .unknownCode)
  }

  @Test func anEstablishedMemberIsNeverAsked() async {
    let (store, _) = makeStore(.alone)
    store.keep(code)
    await store.refresh()
    #expect(store.offer == nil)
    #expect(store.invitation == nil)
  }

  @Test func openingYourOwnInviteAsksNothing() async {
    let (store, _) = makeStore()
    store.keep(FriendCircle.newcomer.code!)
    await store.refresh()
    #expect(store.offer == nil)
    store.keep(FriendCircle.newcomer.code!)
    #expect(store.invitation == nil)
  }

  @Test func aLinkCarriesTheCodeOnceItIsKnown() async {
    let (store, remote) = makeStore()
    #expect(store.url(to: .session).absoluteString == "https://deeppeace.space/invite/session")
    await store.refresh()
    #expect(store.url(to: .session).lastPathComponent == "K7M2Q9XH")

    remote.failsFetch = true
    #expect(makeStore().store.url(to: .home).lastPathComponent == "K7M2Q9XH")
  }

  @Test func aNewFriendIsNewsOnce() async {
    let (store, remote) = makeStore(.sample)
    await store.refresh()
    #expect(store.news == nil)

    let nid = Friend(id: "i-9", displayName: "Nid", joinedAt: .now)
    remote.current.friends.insert(nid, at: 0)
    await store.refresh()
    #expect(store.news == .joined([nid]))

    store.acknowledgeNews()
    await store.refresh()
    #expect(store.news == nil)
  }

  @Test func heartsAreNewsOnceAfterTheFriendWhoBroughtThem() async {
    let (store, remote) = makeStore(.alone)
    await store.refresh()
    let nid = Friend(id: "i-9", displayName: "Nid", joinedAt: .now)
    remote.current.friends = [nid]
    remote.current.heartsReceived = 5
    await store.refresh()
    #expect(store.news == .joined([nid]))
    store.acknowledgeNews()
    #expect(store.news == .hearts(5))
    store.acknowledgeNews()
    await store.refresh()
    #expect(store.news == nil)
  }

  @Test func heartsFromAFriendRefreshTheBalance() async {
    let (store, remote) = makeStore(.alone)
    var arrivals = 0
    store.heartsArrived = { arrivals += 1 }
    await store.refresh()
    #expect(arrivals == 0)
    remote.current.heartsReceived = 5
    await store.refresh()
    await store.refresh()
    #expect(arrivals == 1)
  }

  @Test func aRefusedRemovalPutsTheFriendBack() async {
    let (store, remote) = makeStore(.sample)
    await store.refresh()
    let friend = store.circle!.friends[0]
    remote.failsRemove = true
    await #expect(throws: APIError.self) { try await store.remove(friend) }
    #expect(store.circle?.friends.first == friend)

    remote.failsRemove = false
    try? await store.remove(friend)
    #expect(store.circle?.friends.contains(friend) == false)
  }

  @Test func signingOutLeavesNothingForTheNextMember() async {
    let (store, _) = makeStore(.sample)
    await store.refresh()
    store.keepForLater(InviteLink(destination: .garden, code: code))
    store.resetLocalState()

    let next = makeStore().store
    #expect(store.circle == nil)
    #expect(next.invitation == nil)
    #expect(next.takeLanding() == nil)
    #expect(next.url(to: .home).lastPathComponent == "home")
  }
}

@MainActor
struct ShareCardTests {
  /// Shaped like the real art: a 9:16 scene, edge to edge.
  private static func scene(_ color: UIColor) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: 90, height: 160)).image { context in
      color.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 90, height: 160))
    }
  }

  @Test(arguments: InviteDestination.allCases)
  func drawsEveryCardAtFullSize(_ destination: InviteDestination) throws {
    for language in ["en", "th"] {
      let image = try #require(
        ShareCardView.image(
          for: destination,
          scene: destination == .garden ? Self.scene(.systemGreen) : nil,
          locale: Locale(identifier: language)
        )
      )
      #expect(image.size.width * image.scale == 1080)
      #expect(image.size.height * image.scale == (destination == .garden ? 1620 : 1350))
      if let folder = ProcessInfo.processInfo.environment["INVITE_CARD_DIR"] {
        try image.pngData()?.write(
          to: URL(fileURLWithPath: folder).appending(path: "\(destination.rawValue)-\(language).png")
        )
      }
    }
  }

  @Test func theGardensSceneFillsTheCardAndClearsTheWords() throws {
    func pixels(over color: UIColor) throws -> (corner: [UInt8], foot: [UInt8]) {
      let card = try #require(
        ShareCardView.image(for: .garden, scene: Self.scene(color), locale: Locale(identifier: "en"))
      )
      return (try pixel(of: card, x: 0.01, y: 0.01), try pixel(of: card, x: 0.03, y: 0.9))
    }
    let black = try pixels(over: .black)
    let white = try pixels(over: .white)
    #expect(black.corner.allSatisfy { $0 < 8 })
    #expect(white.corner.allSatisfy { $0 > 247 })
    // Even over the darkest scene, the words stand on pale ground.
    #expect(black.foot.allSatisfy { $0 > 180 })
  }

  private func pixel(of image: UIImage, x: CGFloat, y: CGFloat) throws -> [UInt8] {
    let source = try #require(image.cgImage)
    let point = CGRect(
      x: Int(CGFloat(source.width) * x), y: Int(CGFloat(source.height) * y), width: 1, height: 1
    )
    let one = try #require(source.cropping(to: point))
    var rgba = [UInt8](repeating: 0, count: 4)
    let context = try #require(CGContext(
      data: &rgba, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(one, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return Array(rgba.prefix(3))
  }

  @Test func lineAndCopyGetTheLinkAlone() {
    let item = InviteCardItem(card: UIImage(), title: "", url: InviteLink.basePlaceholder)
    let controller = UIActivityViewController(activityItems: [], applicationActivities: nil)
    func sent(to app: String) -> Any? {
      item.activityViewController(controller, itemForActivityType: .init(app))
    }
    #expect(sent(to: "jp.naver.line.Share") == nil)
    #expect(sent(to: UIActivity.ActivityType.copyToPasteboard.rawValue) == nil)
    #expect(sent(to: UIActivity.ActivityType.message.rawValue) is UIImage)
  }
}
