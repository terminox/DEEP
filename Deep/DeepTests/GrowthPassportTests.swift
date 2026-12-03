import Testing
import Foundation
import CoreImage
import PDFKit
@testable import Deep

@MainActor
@Suite(.serialized)
struct GrowthPassportTests {
  // MARK: - Decoding

  private static let contractJSON = """
  {
    "passport": {
      "schemaVersion": 1,
      "locale": "en",
      "timezone": "Asia/Bangkok",
      "holder": { "name": "Mali Srisuk", "memberSince": "2026-04-12" },
      "plants": [
        {
          "plantId": "oak", "name": "Oak", "tagline": "Steady & Strong", "palette": "mist",
          "selected": true, "sunlight": 412, "nextThreshold": 700,
          "stages": [
            { "index": 0, "name": "Oak Seedling", "sunlightRequired": 0, "reached": true, "reachedOn": "2026-04-12", "artUrl": "https://api.test/media/oak-0.png" },
            { "index": 1, "name": "Young Oak", "sunlightRequired": 200, "reached": true, "reachedOn": "2026-07-03", "artUrl": "https://api.test/media/oak-1.png" },
            { "index": 2, "name": "Mature Oak", "sunlightRequired": 700, "reached": false, "reachedOn": null, "artUrl": null }
          ]
        },
        {
          "plantId": "sakura", "name": "Sakura", "tagline": "Gentle & Open", "palette": "not-a-palette",
          "selected": false, "sunlight": 420, "nextThreshold": 900,
          "stages": [
            { "index": 0, "name": "Bud", "sunlightRequired": 0, "reached": true, "reachedOn": "2026-08-01", "artUrl": null },
            { "index": 1, "name": "Budding Branch", "sunlightRequired": 150, "reached": true, "reachedOn": null, "artUrl": null },
            { "index": 2, "name": "Blossoming", "sunlightRequired": 400, "reached": true, "reachedOn": "2026-10-09", "artUrl": null },
            { "index": 3, "name": "Full Bloom", "sunlightRequired": 900, "reached": false, "reachedOn": "2026-11-01", "artUrl": null }
          ]
        }
      ],
      "practice": { "sessions": 96, "minutes": 812, "practiceDays": 71, "firstSessionOn": "2026-04-12" },
      "pause": { "attended": 23, "firstOn": "2026-04-15" },
      "compassion": [
        { "causeId": "peace", "label": "Peace & Well-being", "hearts": 40, "firstGivenOn": "2026-04-15" },
        { "causeId": "lanterns", "label": "Other causes", "hearts": 3, "firstGivenOn": null }
      ],
      "peaceMessages": { "count": 2, "firstOn": "2026-05-10" }
    },
    "latestIssue": {
      "code": "K7M2Q9XH4TAB", "displayCode": "K7M2-Q9XH-4TAB",
      "verifyUrl": "https://deeppeace.space/verify/K7M2-Q9XH-4TAB",
      "issuedAt": "2026-12-03T08:15:00.000Z"
    }
  }
  """

  private static let emptyJSON = """
  {
    "passport": {
      "schemaVersion": 1, "locale": "th", "timezone": "Asia/Bangkok",
      "holder": { "name": "มะลิ", "memberSince": "2026-12-03" },
      "plants": [],
      "practice": { "sessions": 0, "minutes": 0, "practiceDays": 0, "firstSessionOn": null },
      "pause": { "attended": 0, "firstOn": null },
      "compassion": [],
      "peaceMessages": { "count": 0, "firstOn": null }
    },
    "latestIssue": null
  }
  """

  private static func snapshot(from json: String) throws -> PassportSnapshot {
    let dto = try JSONDecoder().decode(PassportResponseDTO.self, from: Data(json.utf8))
    return try PassportMapping.snapshot(from: dto)
  }

  @Test("The contract's record maps into the domain, days and all")
  func decodesContract() throws {
    let snapshot = try Self.snapshot(from: Self.contractJSON)
    let passport = snapshot.passport

    #expect(passport.language == .english)
    #expect(passport.holder.memberSince == CalendarDay(year: 2026, month: 4, day: 12))
    #expect(passport.plants.map(\.id) == ["oak", "sakura"])
    #expect(passport.selectedPlant?.id == "oak")

    let oak = passport.plants[0]
    #expect(oak.stages[1].reach == .reached(on: CalendarDay(year: 2026, month: 7, day: 3)))
    #expect(oak.stages[2].reach == .ahead)
    #expect(oak.stages[0].artURL == URL(string: "https://api.test/media/oak-0.png"))
    #expect(oak.currentStage?.name == "Young Oak")
    #expect(oak.nextStage?.name == "Mature Oak")

    let sakura = passport.plants[1]
    #expect(sakura.palette == .mist, "an unknown palette falls back rather than failing the record")
    #expect(sakura.stages[1].reach == .reached(on: nil), "a reached stage the ledger could not date keeps no date")
    #expect(sakura.stages[3].reach == .ahead, "a date on a stage still ahead is ignored")

    #expect(passport.compassion[0].category?.id == "peace")
    #expect(passport.compassion[1].category == nil)
    #expect(passport.compassion[1].label == "Other causes")
    #expect(passport.heartsSent == 43)

    let issue = try #require(snapshot.latestIssue)
    #expect(issue.displayCode == "K7M2-Q9XH-4TAB")
    #expect(issue.verifyURL.absoluteString == "https://deeppeace.space/verify/K7M2-Q9XH-4TAB")
    #expect(issue.issuedAt == Date(timeIntervalSince1970: 1_796_285_700))
  }

  @Test("An empty history is a valid record")
  func decodesEmptyRecord() throws {
    let snapshot = try Self.snapshot(from: Self.emptyJSON)
    #expect(snapshot.passport.language == .thai)
    #expect(snapshot.passport.plants.isEmpty)
    #expect(snapshot.passport.selectedPlant == nil)
    #expect(snapshot.passport.practice.firstSessionOn == nil)
    #expect(snapshot.passport.stampCount == 0)
    #expect(snapshot.latestIssue == nil)
  }

  @Test("A malformed day rejects the whole record")
  func rejectsMalformedDay() throws {
    let broken = Self.contractJSON.replacingOccurrences(of: "\"memberSince\": \"2026-04-12\"", with: "\"memberSince\": \"12/04/2026\"")
    #expect(throws: PassportMapping.Malformed.self) { try Self.snapshot(from: broken) }
  }

  @Test("Days parse the same under a Thai locale and print in its calendar")
  func daysIgnoreBuddhistCalendar() throws {
    let day = try #require(CalendarDay("2026-07-03"))
    #expect(day.year == 2026)
    #expect(CalendarDay("2026-02-30") == nil)
    #expect(CalendarDay("26-07-03") == nil)

    // The trap this type exists for: a formatter on the Thai locale's
    // Buddhist calendar reads the same string 543 years off.
    let buddhist = DateFormatter()
    buddhist.calendar = Calendar(identifier: .buddhist)
    buddhist.dateFormat = "yyyy-MM-dd"
    let misread = try #require(buddhist.date(from: "2026-07-03"))
    #expect(Calendar(identifier: .gregorian).component(.year, from: misread) == 1483)

    #expect(day.formatted(.year, locale: Locale(identifier: "th")).contains("2569"))
    #expect(day.formatted(.year, locale: Locale(identifier: "en-US")) == "2026")
    #expect(day.formatted(.long, locale: Locale(identifier: "en-US")) == "July 3, 2026")
  }

  // MARK: - Leaves

  @Test("One plant gives one Mind Garden leaf between identity and compassion")
  func leavesForOnePlant() {
    let leaves = GrowthPassport.sixMonths.leaves
    #expect(leaves.map(\.id) == ["identity", "garden-oak", "compassion", "journeys", "closing"])
  }

  @Test("Several plants give a leaf each, the selected plant first")
  func leavesForSeveralPlants() {
    let leaves = GrowthPassport.twoYears.leaves
    #expect(leaves.map(\.id) == ["identity", "garden-oak", "garden-sakura", "garden-lotus", "compassion", "journeys", "closing"])
  }

  @Test("No plant still leaves a whole booklet to open")
  func leavesForNoPlant() {
    #expect(GrowthPassport.unplanted.leaves.map(\.id) == ["identity", "compassion", "journeys", "closing"])
  }

  // MARK: - Paging

  private static let five = ["identity", "garden-oak", "compassion", "journeys", "closing"]
  private static let four = ["identity", "compassion", "journeys", "closing"]
  private static let six = ["identity", "garden-oak", "garden-sakura", "compassion", "journeys", "closing"]

  private static func sides(_ paging: PassportPaging, spread: Int) -> [Int?] {
    [paging.page(on: .left, ofSpread: spread), paging.page(on: .right, ofSpread: spread)]
  }

  @Test("Spreads open on the lining, and an even booklet ends facing the endpaper")
  func pagingSpreads() {
    let odd = PassportPaging(pageIDs: Self.five)
    #expect(odd.lastSpread == 2)
    #expect(Self.sides(odd, spread: 0) == [nil, 0])
    #expect(Self.sides(odd, spread: 1) == [1, 2])
    #expect(Self.sides(odd, spread: 2) == [3, 4])

    let even = PassportPaging(pageIDs: Self.six)
    #expect(even.lastSpread == 3)
    #expect(Self.sides(even, spread: 3) == [5, nil])

    let short = PassportPaging(pageIDs: Self.four)
    #expect(short.lastSpread == 2)
    #expect(Self.sides(short, spread: 0) == [nil, 0])
    #expect(Self.sides(short, spread: 1) == [1, 2])
    #expect(Self.sides(short, spread: 2) == [3, nil])
  }

  @Test("A page held close sits in its spread, on the left when it is odd")
  func pagingPageSides() {
    #expect(PassportPaging.spread(of: 0) == 0)
    #expect(PassportPaging.spread(of: 3) == 2)
    #expect(PassportPaging.spread(of: 4) == 2)
    #expect(PassportPaging.side(of: 3) == .left)
    #expect(PassportPaging.side(of: 4) == .right)
  }

  @Test("Lying flat, a turn moves a whole spread and stops at both ends")
  func pagingFlatMoves() {
    var paging = PassportPaging(pageIDs: Self.five, openAt: .flat(spread: 0))
    paging.previous()
    #expect(paging.rest == .flat(spread: 0))
    paging.next()
    #expect(paging.rest == .flat(spread: 1))
    #expect(paging.visiblePages == [1, 2])
    paging.next()
    paging.next()
    #expect(paging.rest == .flat(spread: 2))
    #expect(!paging.canGoNext)
    paging.previous()
    #expect(paging.rest == .flat(spread: 1))
  }

  @Test("Held close, a step moves one page and stops at both ends")
  func pagingCloseMoves() {
    var paging = PassportPaging(pageIDs: Self.five, openAt: .close(page: 0))
    paging.previous()
    #expect(paging.rest == .close(page: 0))
    paging.next()
    #expect(paging.rest == .close(page: 1))
    #expect(paging.sheets == 1, "from a right page the sheet turns")
    #expect(paging.camera == 1, "and the view follows to its back")
    paging.next()
    #expect(paging.rest == .close(page: 2))
    #expect(paging.sheets == 1, "from a left page nothing turns")
    #expect(paging.camera == 0, "the view slides across to the right page")
    paging.next()
    paging.next()
    paging.next()
    #expect(paging.rest == .close(page: 4))
    #expect(!paging.canGoNext)
    #expect(paging.visiblePages == [4])
  }

  @Test("A tap brings a page close and lays the book flat again; the lining and endpaper are not pages")
  func pagingZoom() {
    var paging = PassportPaging(pageIDs: Self.four, openAt: .flat(spread: 0))
    paging.toggleZoom(on: .left)
    #expect(paging.rest == .flat(spread: 0), "the cover lining")
    paging.toggleZoom(on: .right)
    #expect(paging.rest == .close(page: 0))
    paging.next()
    paging.toggleZoom(on: .right)
    #expect(paging.rest == .flat(spread: 1), "lays flat on the spread of the page held")

    paging.settle(on: .flat(spread: 2))
    paging.toggleZoom(on: .right)
    #expect(paging.rest == .flat(spread: 2), "the back endpaper")
    paging.toggleZoom(on: .left)
    #expect(paging.rest == .close(page: 3))
    #expect(paging.camera == 1)
  }

  @Test("Sheets and camera at each rest")
  func pagingReadings() {
    var paging = PassportPaging(pageIDs: Self.six)
    let expected: [(PassportPaging.Rest, Double, Double)] = [
      (.flat(spread: 0), 0, 0), (.flat(spread: 3), 3, 0),
      (.close(page: 0), 0, 0), (.close(page: 1), 1, 1), (.close(page: 2), 1, 0),
      (.close(page: 5), 3, 1),
    ]
    for (rest, sheets, camera) in expected {
      paging.settle(on: rest)
      #expect(paging.sheets == sheets, "\(rest)")
      #expect(paging.camera == camera, "\(rest)")
    }
  }

  @Test("A drag scrubs toward the neighbour, one rest at most, and not past either end")
  func pagingScrub() {
    var flat = PassportPaging(pageIDs: Self.five, openAt: .flat(spread: 1))
    flat.scrub(byFraction: -0.25)
    #expect(flat.sheets == 1.25)
    flat.scrub(byFraction: -3)
    #expect(flat.sheets == 2)
    flat.scrub(byFraction: 0.5)
    #expect(flat.sheets == 0.5)

    var first = PassportPaging(pageIDs: Self.five, openAt: .flat(spread: 0))
    first.scrub(byFraction: 0.9)
    #expect(first.sheets == 0)
    #expect(first.releaseTarget(fling: -2) == .flat(spread: 0))

    var close = PassportPaging(pageIDs: Self.five, openAt: .close(page: 2))
    close.scrub(byFraction: 0.5)
    #expect(close.sheets == 1, "back toward a left page nothing turns")
    #expect(close.camera == 0.5, "the view slides toward it")
    close.scrub(byFraction: -0.5)
    #expect(close.sheets == 1.5, "toward the next page the sheet turns under the finger")
    #expect(close.camera == 0.5, "and the view follows it")
  }

  @Test("A short drag springs back; a long one or a fling moves")
  func pagingReleaseDecision() {
    var paging = PassportPaging(pageIDs: Self.five, openAt: .flat(spread: 1))
    paging.scrub(byFraction: -0.3)
    #expect(paging.releaseTarget(fling: 0.2) == .flat(spread: 1))
    #expect(paging.releaseTarget(fling: 0.9) == .flat(spread: 2))
    paging.scrub(byFraction: -0.5)
    #expect(paging.releaseTarget(fling: 0) == .flat(spread: 2))
    paging.scrub(byFraction: 0.5)
    #expect(paging.releaseTarget(fling: 0) == .flat(spread: 0))
    paging.scrub(byFraction: 0.04)
    #expect(paging.releaseTarget(fling: -2) == .flat(spread: 1), "a fling needs some travel")

    paging.settle(on: paging.releaseTarget(fling: 0))
    #expect(paging.travel == 0)
  }

  @Test("Lying flat both pages are inked; held close only the page in view")
  func pagingVisitedPerView() {
    var paging = PassportPaging(pageIDs: Self.five)
    #expect(paging.visited.isEmpty, "a closed book has inked nothing")
    paging.markSettled()
    #expect(paging.visited == ["identity"])
    paging.next()
    paging.markSettled()
    #expect(paging.visited == ["identity", "garden-oak", "compassion"])
    #expect(paging.arrivals == ["garden-oak", "compassion"], "in reading order")

    var close = PassportPaging(pageIDs: Self.five, openAt: .close(page: 3))
    #expect(close.visited == ["journeys"])
    close.next()
    close.markSettled()
    #expect(close.visited == ["journeys", "closing"])
    #expect(close.arrivals == ["closing"])
  }

  @Test("A spread turned past in a quick double tap is not inked")
  func pagingInksOnlyTheSettledRest() {
    var paging = PassportPaging(pageIDs: Self.five)
    paging.next()
    paging.next()
    paging.markSettled()
    #expect(paging.visited == ["journeys", "closing"])

    paging.previous()
    paging.scrub(byFraction: 0.5)
    paging.markSettled()
    #expect(paging.visited == ["journeys", "closing"], "a page under a finger is not settled")
  }

  @Test("Stamps are kept by page, so a plant inserted earlier does not move them")
  func pagingVisitedFollowsIdentity() {
    var paging = PassportPaging(pageIDs: Self.five, openAt: .close(page: 0))
    paging.next()
    paging.markSettled()
    paging.update(pageIDs: ["identity", "garden-lotus", "garden-oak", "compassion", "journeys", "closing"])
    #expect(paging.isVisited("identity"))
    #expect(paging.isVisited("garden-oak"))
    #expect(!paging.isVisited("garden-lotus"))
  }

  @Test("A reload keeps the reader on the same page")
  func pagingFollowsItsPage() {
    var close = PassportPaging(pageIDs: Self.five, openAt: .close(page: 2))
    close.update(pageIDs: Self.six)
    #expect(close.rest == .close(page: 3), "compassion moved one page on")

    var flat = PassportPaging(pageIDs: Self.five, openAt: .flat(spread: 1))
    flat.update(pageIDs: Self.six)
    #expect(flat.rest == .flat(spread: 2), "compassion is now on spread 2")
  }

  @Test("A record that reloads shorter pulls the book back onto a rest that exists")
  func pagingClampsOnShrink() {
    var close = PassportPaging(pageIDs: Self.six, openAt: .close(page: 2))
    close.update(pageIDs: Self.four)
    #expect(close.rest == .close(page: 2), "garden-sakura is gone, so the book stays put")

    var flat = PassportPaging(pageIDs: Self.six, openAt: .flat(spread: 3))
    flat.update(pageIDs: ["identity", "compassion", "journeys"])
    #expect(flat.rest == .flat(spread: 1), "closing is gone, so the last spread")
    #expect(flat.travel == 0)
  }

  // MARK: - Copy

  @Test("Counts read correctly for one and for many in English")
  func pluralCopy() {
    let english = Locale(identifier: "en-US")
    #expect(PassportCopy.heartsSummary(hearts: 1, causes: 1, locale: english) == "1 heart sent to 1 cause")
    #expect(PassportCopy.heartsSummary(hearts: 90, causes: 3, locale: english) == "90 hearts sent to 3 causes")
    #expect(PassportCopy.stampSummary(1, locale: english) == "1 stamp in this passport so far")
    #expect(PassportCopy.stampSummary(23, locale: english) == "23 stamps in this passport so far")
    #expect(PassportCopy.peaceMessages(1, locale: english) == "1 peace message")
    #expect(PassportCopy.peaceMessages(2, locale: english) == "2 peace messages")
    #expect(PassportCopy.practiceLabel(.sessions, count: 1, locale: english) == "DEEP Session")
    #expect(PassportCopy.practiceLabel(.sessions, count: 5, locale: english) == "DEEP Sessions")
  }

  @Test("A stage reads as one sentence to VoiceOver")
  func stageSummary() {
    let english = Locale(identifier: "en-US")
    let stages = GrowthPassport.twoYears.plants[1].stages
    #expect(PassportCopy.stageSummary(stages[1], locale: english) == "Budding Branch, reached December 20, 2025")
    #expect(PassportCopy.stageSummary(stages[2], locale: english) == "Blossoming, reached")
    #expect(PassportCopy.stageSummary(stages[3], locale: english) == "Full Bloom, still growing")
  }

  // MARK: - Store

  @Test("Loading lands on the record")
  func storeLoads() async {
    let store = PassportStore(remote: MockPassportRemote(passport: .sixMonths))
    #expect(store.state == .loading)
    await store.load()
    #expect(store.snapshot?.passport == .sixMonths)
  }

  @Test("premium_locked is its own outcome, even over a passport on screen")
  func storePremiumLocked() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    let store = PassportStore(remote: remote)
    await store.load()
    remote.fetchFailure = .premiumLocked
    await store.load()
    #expect(store.state == .failed(.premiumLocked))
  }

  @Test("An outage fails a first load but keeps a passport already shown")
  func storeOutage() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    remote.fetchFailure = .unavailable
    let store = PassportStore(remote: remote)
    await store.load()
    #expect(store.state == .failed(.unavailable))

    remote.fetchFailure = nil
    await store.load()
    #expect(store.snapshot != nil, "a retry after a failure recovers")

    remote.fetchFailure = .unavailable
    await store.load()
    #expect(store.snapshot?.passport == .sixMonths)
  }

  @Test("Issuing moves the booklet's passport number to the new issue")
  func storeIssueUpdatesNumber() async throws {
    let store = PassportStore(remote: MockPassportRemote(passport: .sixMonths))
    await store.load()
    #expect(store.snapshot?.latestIssue == nil)
    let issue = try await store.issue(holderName: "Maliwan Srisuk")
    #expect(issue.passport.holder.name == "Maliwan Srisuk")
    #expect(store.snapshot?.latestIssue == issue.reference)
  }

  @Test("Signing out forgets the passport")
  func storeReset() async {
    let store = PassportStore(remote: MockPassportRemote(passport: .sixMonths))
    await store.load()
    store.resetLocalState()
    #expect(store.state == .loading)
  }

  @Test("A premium_locked answer to an export is recorded as the passport's locked outcome")
  func storeIssuePremiumLocked() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    let store = PassportStore(remote: remote)
    await store.load()
    remote.issueFailure = .premiumLocked
    await #expect(throws: PassportRemoteError.premiumLocked) {
      try await store.issue(holderName: "Mali")
    }
    #expect(store.state == .failed(.premiumLocked))
  }

  @Test("Signing out through the account store forgets the passport")
  func signOutThroughAccountStoreResetsPassport() async {
    let tokens = KeychainTokenStore(service: "deep.tests.\(UUID().uuidString)")
    defer { tokens.clear() }
    let client = APIClient(baseURL: URL(string: "http://localhost:1")!, tokens: tokens)
    let accountStore = APIAccountStore(
      client: client,
      defaults: UserDefaults(suiteName: "deep.tests.passport.\(UUID().uuidString)")!
    )
    let passportStore = PassportStore(remote: MockPassportRemote(passport: .sixMonths))
    AppDependencies.followIdentity(
      of: accountStore,
      premiumAccess: .free,
      passportStore: passportStore,
      revenueCat: nil
    )
    await passportStore.load()
    #expect(passportStore.snapshot != nil)

    await accountStore.logOut()

    #expect(passportStore.state == .loading)
  }

  @Test("API errors map to what the screens tell apart")
  func remoteErrorMapping() {
    #expect(APIPassportRemote.remoteError(from: APIError.http(status: 403, code: "premium_locked", message: "")) == .premiumLocked)
    #expect(APIPassportRemote.remoteError(from: APIError.http(status: 429, code: "rate_limited", message: "")) == .rateLimited)
    #expect(APIPassportRemote.remoteError(from: APIError.http(status: 500, code: "internal", message: "")) == .unavailable)
    #expect(APIPassportRemote.remoteError(from: APIError.transport("offline")) == .unavailable)
    #expect(APIPassportRemote.remoteError(from: PassportMapping.Malformed(field: "x")) == .unavailable)
  }

  // MARK: - Export flow

  private struct RenderFailure: Error {}

  @Test("Export issues, renders from the issue, then is ready with the file")
  func exportSucceeds() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    var renderedNames: [String] = []
    let flow = PassportExportFlow(
      issue: { name throws(PassportRemoteError) in try await remote.issuePassport(holderName: name) },
      render: { issue in
        renderedNames.append(issue.passport.holder.name)
        return URL(fileURLWithPath: "/tmp/\(issue.reference.code).pdf")
      }
    )
    #expect(flow.state == .editing)
    await flow.export(holderName: "  Maliwan Srisuk  ")
    #expect(remote.issuedNames == ["Maliwan Srisuk"], "the printed name is trimmed")
    #expect(renderedNames == ["Maliwan Srisuk"], "the PDF is drawn from the issue")
    guard case .ready(let file) = flow.state else {
      Issue.record("expected ready, got \(flow.state)")
      return
    }
    #expect(file.issue.displayCode == "K7M2-Q9XH-4TAB")
    flow.edit()
    #expect(flow.state == .editing)
  }

  @Test("A name that is empty or too long never reaches the server")
  func exportRejectsBadNames() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    let flow = PassportExportFlow(
      issue: { name throws(PassportRemoteError) in try await remote.issuePassport(holderName: name) },
      render: { _ in URL(fileURLWithPath: "/tmp/x.pdf") }
    )
    await flow.export(holderName: "   ")
    await flow.export(holderName: String(repeating: "a", count: 61))
    #expect(remote.issuedNames.isEmpty)
    #expect(flow.state == .editing)
    #expect(PassportExportFlow.isValidName(String(repeating: "a", count: 60)))
  }

  @Test("Each failure is told apart", arguments: [
    (PassportRemoteError.premiumLocked, PassportExportFailure.premiumLocked),
    (.rateLimited, .rateLimited),
    (.unavailable, .unavailable),
  ])
  func exportFailures(remoteError: PassportRemoteError, expected: PassportExportFailure) async {
    let remote = MockPassportRemote(passport: .sixMonths)
    remote.issueFailure = remoteError
    let flow = PassportExportFlow(
      issue: { name throws(PassportRemoteError) in try await remote.issuePassport(holderName: name) },
      render: { _ in URL(fileURLWithPath: "/tmp/x.pdf") }
    )
    await flow.export(holderName: "Mali")
    #expect(flow.state == .failed(expected))
  }

  @Test("A PDF that cannot be drawn is a rendering failure")
  func exportRenderingFailure() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    let flow = PassportExportFlow(
      issue: { name throws(PassportRemoteError) in try await remote.issuePassport(holderName: name) },
      render: { _ in throw RenderFailure() }
    )
    await flow.export(holderName: "Mali")
    #expect(flow.state == .failed(.rendering))
  }

  @Test("Two taps on export issue once")
  func exportTwiceIssuesOnce() async {
    let remote = MockPassportRemote(passport: .sixMonths)
    remote.delay = .milliseconds(50)
    let flow = PassportExportFlow(
      issue: { name throws(PassportRemoteError) in try await remote.issuePassport(holderName: name) },
      render: { _ in URL(fileURLWithPath: "/tmp/x.pdf") }
    )
    async let first: Void = flow.export(holderName: "Mali")
    async let second: Void = flow.export(holderName: "Mali")
    _ = await (first, second)
    #expect(remote.issuedNames == ["Mali"])
  }

  @Test("A cancelled export leaves the flow ready to start again", arguments: [true, false])
  func cancelledExportResets(duringIssue: Bool) async {
    let remote = MockPassportRemote(passport: .sixMonths)
    if duringIssue { remote.delay = .seconds(5) }
    let flow = PassportExportFlow(
      issue: { name throws(PassportRemoteError) in try await remote.issuePassport(holderName: name) },
      render: { _ in
        try await Task.sleep(for: .seconds(5))
        return URL(fileURLWithPath: "/tmp/x.pdf")
      }
    )
    let task = Task { await flow.export(holderName: "Mali") }
    while flow.state != .issuing { await Task.yield() }
    if !duringIssue { try? await Task.sleep(for: .milliseconds(50)) }
    task.cancel()
    await task.value
    #expect(flow.state == .editing)
  }

  // MARK: - Printed document

  @Test("Every plant is printed once and no page overflows")
  func paginationFits() {
    for passport in [GrowthPassport.firstWeek, .sixMonths, .twoYears, .crowded, .unplanted] {
      let pages = PassportDocumentBlock.paginate(passport, capacity: PassportA4.contentHeight)
      var printed: [String] = []
      for page in pages {
        let used = page.map { $0.height(in: passport) }.reduce(0, +)
          + CGFloat(max(page.count - 1, 0)) * PassportA4.sectionSpacing
        #expect(used <= PassportA4.contentHeight, "a page of \(passport.holder.name) overflows: \(used)")
        for case .garden(let plants) in page { printed += plants.map(\.id) }
      }
      #expect(printed == passport.plants.map(\.id))
    }
    #expect(PassportDocumentBlock.paginate(.sixMonths, capacity: PassportA4.contentHeight).count == 1)
    #expect(PassportDocumentBlock.paginate(.crowded, capacity: PassportA4.contentHeight).count > 1)
  }

  @Test("The PDF is a real A4 file with a page per planned page", arguments: [
    GrowthPassport.sixMonths, .crowded, .unplanted,
  ])
  func rendersPDF(passport: GrowthPassport) async throws {
    let issue = PassportIssue.sample(passport)
    let url = try await PassportPDFRenderer.render(issue, artwork: .empty)
    let document = try #require(PDFDocument(url: url), "the file opens as a PDF")
    #expect(document.pageCount == PassportDocument(issue: issue).pageCount)
    #expect(document.pageCount >= 2)
    let box = try #require(document.page(at: 0)?.bounds(for: .mediaBox))
    #expect(box.size == PassportA4.size)
  }

  @Test("The file name keeps only A-Z, 0-9 and the dash of the server's code", arguments: [
    ("K7M2-Q9XH-4TAB", "DEEP Growth Passport K7M2-Q9XH-4TAB.pdf"),
    ("../../K7M2-Q9XH", "DEEP Growth Passport K7M2-Q9XH.pdf"),
    ("K7M2/Q9 XH\\4TAB.pdf", "DEEP Growth Passport K7M2Q9XH4TAB.pdf"),
    ("../../etc/passwd", "DEEP Growth Passport.pdf"),
    ("", "DEEP Growth Passport.pdf"),
    ("../ \u{0E1B}", "DEEP Growth Passport.pdf"),
  ])
  func exportFileName(code: String, expected: String) {
    #expect(PassportPDFRenderer.fileName(displayCode: code) == expected)
  }

  @Test("Exporting clears what earlier exports left in the feature's folder")
  func exportClearsStaleFiles() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "GrowthPassport", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let stale = folder.appending(path: "DEEP Growth Passport OLD1.pdf")
    try Data("old".utf8).write(to: stale)

    let url = try await PassportPDFRenderer.render(.sample(.sixMonths), artwork: .empty)

    #expect(!FileManager.default.fileExists(atPath: stale.path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == [url.lastPathComponent])
  }

  @Test("The QR decodes back to the issue's verify link")
  func qrRoundTrips() throws {
    let link = PassportIssueReference.sample.verifyURL.absoluteString
    let image = try #require(PassportQRCode.image(for: link)?.cgImage)
    // Scaled up with a quiet zone, the way it is printed.
    let printed = CIImage(cgImage: image)
      .transformed(by: CGAffineTransform(scaleX: 10, y: 10))
      .composited(over: CIImage(color: .white).cropped(to: CGRect(x: -40, y: -40, width: 400, height: 400)))
    let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: nil))
    let decoded = detector.features(in: printed).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
    #expect(decoded == [link])
  }
}
