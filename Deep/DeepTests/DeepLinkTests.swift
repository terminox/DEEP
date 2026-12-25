import Foundation
import Testing
@testable import Deep

/// The links the app opens itself at. What it guards: the lounge link and the
/// invites a member shares must open however a messenger has dressed them up,
/// and no other page on the site (a passport check, the privacy policy) may be
/// pulled into the app.
@MainActor
struct DeepLinkTests {
  private let lounge = URL(string: "https://deeppeace.space/lounge")!
  private let invite = URL(string: "https://deeppeace.space/invite")!

  private func link(_ string: String) -> DeepLink? {
    DeepLink(url: URL(string: string)!, loungeURL: lounge, inviteURL: invite)
  }

  private func makeInbox() -> DeepLinkInbox {
    DeepLinkInbox(loungeURL: lounge, inviteURL: invite)
  }

  @Test(arguments: [
    "https://deeppeace.space/lounge",
    "https://deeppeace.space/lounge/",
    "https://DeepPeace.Space/lounge",
    "https://deeppeace.space/lounge?utm_source=line",
    "https://deeppeace.space/lounge#join",
  ])
  func opensTheLounge(_ string: String) {
    #expect(link(string) == .fukuLounge)
  }

  @Test(arguments: [
    "http://deeppeace.space/lounge",
    "https://example.com/lounge",
    "https://www.deeppeace.space.evil.com/lounge",
    "https://deeppeace.space/",
    "https://deeppeace.space/verify/ABCD-1234",
    "https://deeppeace.space/privacy",
    "https://deeppeace.space/lounge/extra",
    "https://deeppeace.space/loungeroom",
    "https://deeppeace.space/invite",
    "https://deeppeace.space/invited/session",
    "http://deeppeace.space/invite/session/K7M2Q9XH",
    "https://example.com/invite/session/K7M2Q9XH",
  ])
  func ignoresEverythingElse(_ string: String) {
    #expect(link(string) == nil)
  }

  @Test func inboxHandsALinkOverOnce() {
    let inbox = makeInbox()
    inbox.receive(lounge)
    #expect(inbox.pending == .fukuLounge)
    #expect(inbox.take() == .fukuLounge)
    #expect(inbox.pending == nil)
    #expect(inbox.take() == nil)
  }

  @Test func anUnknownLinkLeavesTheWaitingOneAlone() {
    let inbox = makeInbox()
    inbox.receive(lounge)
    inbox.receive(URL(string: "https://deeppeace.space/privacy")!)
    #expect(inbox.pending == .fukuLounge)
  }

  @Test func anInviteReplacesTheWaitingLink() {
    let inbox = makeInbox()
    inbox.receive(lounge)
    inbox.receive(URL(string: "https://deeppeace.space/invite/garden/K7M2Q9XH")!)
    #expect(inbox.pending == .invite(InviteLink(destination: .garden, code: InviteCode("K7M2Q9XH"))))
  }

  /// The shipping build's link has to be one the app itself opens, or the
  /// share pill would send people to a page instead of the lounge.
  @Test func theSharedLinkOpensTheLounge() {
    let shipped = AppConfig.current.loungeURL
    #expect(
      DeepLink(url: shipped, loungeURL: shipped, inviteURL: AppConfig.current.inviteURL) == .fukuLounge
    )
    #expect(shipped.host() == "deeppeace.space")
  }
}
