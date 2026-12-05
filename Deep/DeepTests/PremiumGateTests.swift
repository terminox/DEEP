import Testing
import Foundation
@testable import Deep

/// Every membership lock rule: the server's verdict first, the client rule as
/// the fallback for content cached without one, and membership unlocking all
/// of it.
@MainActor
struct PremiumGateTests {
  /// A track with streamable audio unless `withheld`, the way the server
  /// sends one it doesn't hold back.
  private static func track(
    _ id: String,
    tier: AccessTier = .free,
    locked: Bool? = nil,
    withheld: Bool = false
  ) -> SoundTrack {
    SoundTrack(
      id: id,
      title: id,
      duration: 60,
      audioURL: withheld ? nil : URL(string: "https://example.test/\(id).mp3"),
      accessTier: tier,
      isLocked: locked
    )
  }

  private static func collection(
    tier: AccessTier = .free,
    locked: Bool? = nil,
    tracks: [SoundTrack]
  ) -> SoundCollection {
    SoundCollection(
      id: "c",
      title: "C",
      subtitle: "",
      palette: .mist,
      imageURL: nil,
      accessTier: tier,
      isLocked: locked,
      tracks: tracks
    )
  }

  // MARK: - Tracks

  @Test("A free track in a free collection is open")
  func freeTrackOpen() {
    let free = Self.track("a")
    #expect(!PremiumGate.isLocked(free, in: Self.collection(tracks: [free]), member: .free))
  }

  @Test("A premium track is locked for the free plan, open for a member")
  func premiumTrack() {
    let premium = Self.track("a", tier: .premium)
    let home = Self.collection(tracks: [premium])
    #expect(PremiumGate.isLocked(premium, in: home, member: .free))
    #expect(!PremiumGate.isLocked(premium, in: home, member: .premium))
  }

  @Test("A free track is locked by the premium collection it sits in")
  func lockedByCollection() {
    let free = Self.track("a")
    let premiumHome = Self.collection(tier: .premium, tracks: [free])
    #expect(PremiumGate.isLocked(free, in: premiumHome, member: .free))
    #expect(!PremiumGate.isLocked(free, in: premiumHome, member: .premium))
  }

  @Test("The server's verdict can add a lock the client rule wouldn't")
  func serverVerdictAddsLock() {
    let withheld = Self.track("b", locked: true)
    #expect(PremiumGate.isLocked(withheld, in: Self.collection(tracks: [withheld]), member: .free))
  }

  @Test("An open verdict cached while a member never unlocks after a lapse")
  func staleOpenVerdictDoesNotUnlock() {
    // Fetched while a member: the server said open and sent the audio.
    let cached = Self.track("a", tier: .premium, locked: false)
    let home = Self.collection(tier: .premium, locked: false, tracks: [cached])
    #expect(PremiumGate.isLocked(cached, in: home, member: .free))
    #expect(PremiumGate.isLocked(home, member: .free))
    #expect(PremiumGate.playable(home, member: .free).isEmpty)
  }

  @Test("Membership unlocks visually even when the server still says locked")
  func membershipBeatsStaleVerdict() {
    let stale = Self.track("a", tier: .premium, locked: true)
    #expect(!PremiumGate.isLocked(stale, in: Self.collection(tracks: [stale]), member: .premium))
  }

  @Test("A collection's server verdict reaches a track that has none")
  func collectionVerdictReachesTrack() {
    let free = Self.track("a")
    let lockedHome = Self.collection(locked: true, tracks: [free])
    #expect(PremiumGate.isLocked(free, in: lockedHome, member: .free))
  }

  // MARK: - Collections

  @Test("A collection reads locked from its flag or a locking verdict")
  func collectionLock() {
    #expect(!PremiumGate.isLocked(Self.collection(tracks: []), member: .free))
    #expect(PremiumGate.isLocked(Self.collection(tier: .premium, tracks: []), member: .free))
    #expect(PremiumGate.isLocked(Self.collection(locked: true, tracks: []), member: .free))
    #expect(!PremiumGate.isLocked(Self.collection(tier: .premium, tracks: []), member: .premium))
  }

  @Test("A free collection holding a premium track is not itself locked")
  func mixedCollectionNotLocked() {
    let home = Self.collection(tracks: [Self.track("a"), Self.track("b", tier: .premium)])
    #expect(!PremiumGate.isLocked(home, member: .free))
  }

  // MARK: - Queues

  @Test("The playable queue drops locked tracks and keeps order")
  func playableFilter() {
    let home = Self.collection(tracks: [
      Self.track("a"),
      Self.track("b", tier: .premium),
      Self.track("c"),
    ])
    #expect(PremiumGate.playable(home, member: .free).map(\.track.id) == ["a", "c"])
    #expect(PremiumGate.playable(home, member: .premium).map(\.track.id) == ["a", "b", "c"])
  }

  @Test("A premium collection's queue is empty for the free plan")
  func premiumCollectionQueueEmpty() {
    let home = Self.collection(tier: .premium, tracks: [Self.track("a"), Self.track("b")])
    #expect(PremiumGate.playable(home, member: .free).isEmpty)
  }

  @Test("Mixed-origin playlist entries are each judged by their own collection")
  func playlistEntries() {
    let free = Self.track("a")
    let entries = [
      SoundQueueEntry(track: free, collection: Self.collection(tracks: [])),
      SoundQueueEntry(track: Self.track("b"), collection: Self.collection(tier: .premium, tracks: [])),
    ]
    #expect(PremiumGate.playable(entries, member: .free).map(\.track.id) == ["a"])
  }

  // MARK: - Withheld audio

  @Test("A premium track the server sent without audio never starts, even for a member")
  func withheldNeverStarts() {
    let withheld = Self.track("a", tier: .premium, withheld: true)
    let home = Self.collection(tracks: [withheld])
    #expect(PremiumGate.isWithheld(withheld, in: home))
    #expect(!PremiumGate.canStart(withheld, in: home, member: .premium))
    #expect(PremiumGate.playable(home, member: .premium).isEmpty)
  }

  @Test("A free track without audio is fixture content, not a withholding")
  func freeWithoutAudioIsNotWithheld() {
    let fixture = Self.track("a", withheld: true)
    let home = Self.collection(tracks: [fixture])
    #expect(!PremiumGate.isWithheld(fixture, in: home))
    #expect(PremiumGate.canStart(fixture, in: home, member: .free))
  }

  @Test("A track withheld inside a premium collection is withheld by it")
  func withheldByCollection() {
    let free = Self.track("a", withheld: true)
    #expect(PremiumGate.isWithheld(free, in: Self.collection(tier: .premium, tracks: [free])))
  }

  // MARK: - Cache compatibility

  @Test("A track cached before isLocked existed still decodes, as unknown")
  func legacyTrackDecodes() throws {
    let legacy = Data("""
    {"id":"t","title":"T","duration":60,"kind":{"instrumental":{}},"isPremium":true}
    """.utf8)
    let track = try JSONDecoder().decode(SoundTrack.self, from: legacy)
    #expect(track.isLocked == nil)
    // An earlier build's `isPremium` only ever meant DEEP Premium.
    #expect(track.accessTier == .premium)
  }

  // MARK: - Tiers

  @Test(
    "Content opens exactly when the member's tier reaches it",
    arguments: AccessTier.allCases
  )
  func memberTierAgainstContentTier(member: AccessTier) {
    for content in AccessTier.allCases {
      let track = Self.track("a", tier: content)
      let home = Self.collection(tracks: [track])
      #expect(PremiumGate.isLocked(track, in: home, member: member) == (member < content))
      #expect(PremiumGate.isLocked(Self.collection(tier: content, tracks: []), member: member) == (member < content))
    }
  }

  @Test("A DEEP Supporter member opens Supporter sounds but not DEEP Premium ones")
  func supporterMember() {
    let supporterTrack = Self.track("s", tier: .supporter)
    let premiumTrack = Self.track("p", tier: .premium)
    let home = Self.collection(tracks: [supporterTrack, premiumTrack])
    #expect(!PremiumGate.isLocked(supporterTrack, in: home, member: .supporter))
    #expect(PremiumGate.isLocked(premiumTrack, in: home, member: .supporter))
    #expect(PremiumGate.playable(home, member: .supporter).map(\.track.id) == ["s"])
  }

  @Test("A track asks for the higher of its own tier and its collection's")
  func effectiveTierIsTheMax() {
    let free = Self.track("f")
    let premium = Self.track("p", tier: .premium)
    let supporterHome = Self.collection(tier: .supporter, tracks: [free, premium])
    #expect(PremiumGate.tier(of: free, in: supporterHome) == .supporter)
    #expect(PremiumGate.tier(of: premium, in: supporterHome) == .premium)
    #expect(PremiumGate.isLocked(free, in: supporterHome, member: .free))
    #expect(!PremiumGate.isLocked(free, in: supporterHome, member: .supporter))
    #expect(PremiumGate.isLocked(premium, in: supporterHome, member: .supporter))
  }

  @Test("A run with nothing to play asks for the lowest tier that opens part of it")
  func requiredTierToPlay() {
    let supporter = Self.track("s", tier: .supporter)
    let premium = Self.track("p", tier: .premium)
    let mixed = PremiumGate.entries(of: Self.collection(tracks: [premium, supporter]))
    #expect(PremiumGate.requiredTier(toPlay: mixed, member: .free) == .supporter)
    // A DEEP Supporter member already has the Supporter sound: only DEEP
    // Premium is left to open.
    #expect(PremiumGate.requiredTier(toPlay: mixed, member: .supporter) == .premium)
    let premiumOnly = PremiumGate.entries(of: Self.collection(tier: .premium, tracks: [supporter]))
    #expect(PremiumGate.requiredTier(toPlay: premiumOnly, member: .free) == .premium)
    // Nothing out of reach (audio withheld) still asks for a membership.
    #expect(PremiumGate.requiredTier(toPlay: [], member: .free) == .supporter)
  }

  @Test("The Growth Passport is DEEP Premium only")
  func passportIsPremiumOnly() {
    #expect(PremiumGate.isGrowthPassportLocked(member: .free))
    #expect(PremiumGate.isGrowthPassportLocked(member: .supporter))
    #expect(!PremiumGate.isGrowthPassportLocked(member: .premium))
  }

  @Test("A Supporter plant opens for DEEP Supporter and DEEP Premium alike")
  func supporterPlant() {
    var fern = Plant.oakFixture
    fern.accessTier = .supporter
    let moonflower = Plant.moonflowerFixture
    #expect(PremiumGate.isLocked(fern, growing: nil, member: .free))
    #expect(!PremiumGate.isLocked(fern, growing: nil, member: .supporter))
    #expect(!PremiumGate.isLocked(fern, growing: nil, member: .premium))
    #expect(PremiumGate.isLocked(moonflower, growing: nil, member: .supporter))
    // Grandfathered: the plant already growing never locks.
    #expect(!PremiumGate.isLocked(moonflower, growing: moonflower.id, member: .supporter))
  }

  @Test("A collection cached by an earlier build as premium decodes as DEEP Premium")
  func legacyCollectionDecodes() throws {
    let legacy = Data("""
    {"id":"c","title":"C","subtitle":"","palette":"tide","isPremium":true,"tracks":[]}
    """.utf8)
    #expect(try JSONDecoder().decode(SoundCollection.self, from: legacy).accessTier == .premium)
  }

  @Test("A track round-trips through the cache with its tier")
  func trackRoundTrips() throws {
    let track = Self.track("a", tier: .supporter, locked: false)
    #expect(try JSONDecoder().decode(SoundTrack.self, from: JSONEncoder().encode(track)) == track)
  }

  @Test("Content DTOs read accessTier, and fall back to isPremium from an older server")
  func contentDTOTiers() throws {
    let current = try JSONDecoder().decode(TrackDTO.self, from: Data("""
    {"id":"t","title":"T","durationSeconds":60,"kind":"INSTRUMENTAL","audioUrl":null,
    "accessTier":"SUPPORTER","isPremium":true,"isLocked":true,"displayOrder":0}
    """.utf8))
    #expect(APISoundContentRepository.track(from: current).accessTier == .supporter)
    let older = try JSONDecoder().decode(TrackDTO.self, from: Data("""
    {"id":"t","title":"T","durationSeconds":60,"kind":"INSTRUMENTAL","audioUrl":null,
    "isPremium":true,"displayOrder":0}
    """.utf8))
    #expect(APISoundContentRepository.track(from: older).accessTier == .premium)
    #expect(AccessTier(wire: nil, isPremium: false) == .free)
    #expect(AccessTier(wire: "PLATINUM", isPremium: true) == .premium)
  }

  @Test("Play on a collection with nothing in it asks for the collection's own tier")
  func emptyCollectionAsksForItsTier() {
    #expect(PremiumGate.requiredTier(toPlay: Self.collection(tier: .premium, tracks: []), member: .free) == .premium)
    #expect(PremiumGate.requiredTier(toPlay: Self.collection(tier: .supporter, tracks: []), member: .free) == .supporter)
    // A free collection still asks for a membership, never for nothing.
    #expect(PremiumGate.requiredTier(toPlay: Self.collection(tracks: []), member: .free) == .supporter)
  }
}
