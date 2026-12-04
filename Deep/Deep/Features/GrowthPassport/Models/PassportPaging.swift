import Foundation

/// Which half of an open spread a page lies on.
nonisolated enum PassportPageSide: Hashable, Sendable {
  case left
  case right
}

/// Where the open booklet is, as one value.
///
/// Pages are printed on both sides of each sheet: page `2s` is the front of
/// sheet `s` and page `2s + 1` its back. Spread `p` shows page `2p - 1` on the
/// left (the cover lining when `p` is 0) and page `2p` on the right (the back
/// endpaper when there is no such page).
///
/// Pages are tracked by identity, so a record that reloads with plants added or
/// removed never moves a stamp onto another page.
nonisolated struct PassportPaging: Equatable, Sendable {
  enum Rest: Hashable {
    /// Both pages of a spread, lying flat.
    case flat(spread: Int)
    /// One page brought close.
    case close(page: Int)
  }

  private(set) var pageIDs: [String]
  private(set) var rest: Rest
  /// How far a finger has carried the book toward a neighbouring rest:
  /// positive toward the next, negative toward the previous.
  private(set) var travel: Double = 0
  private(set) var visited: Set<String> = []
  /// The pages the latest settle inked for the first time, in reading order.
  private(set) var arrivals: [String] = []

  init(pageIDs: [String], openAt rest: Rest? = nil) {
    self.pageIDs = pageIDs
    self.rest = .flat(spread: 0)
    self.rest = clamped(rest ?? .flat(spread: 0))
    if rest != nil { markSettled() }
  }

  // MARK: Shape of the booklet

  var lastPage: Int { max(pageIDs.count - 1, 0) }
  var lastSpread: Int { pageIDs.count / 2 }

  /// The page on one side of a spread, or nil for the lining or the endpaper.
  func page(on side: PassportPageSide, ofSpread spread: Int) -> Int? {
    let page = side == .left ? 2 * spread - 1 : 2 * spread
    return pageIDs.indices.contains(page) ? page : nil
  }

  static func spread(of page: Int) -> Int { (page + 1) / 2 }
  static func side(of page: Int) -> PassportPageSide { page % 2 == 1 ? .left : .right }

  // MARK: Where the reader is

  var isClose: Bool {
    if case .close = rest { return true }
    return false
  }

  var spread: Int { Self.spread(of: rest) }

  /// The pages in view, left then right.
  var visiblePages: [Int] {
    switch rest {
    case .flat(let spread):
      [page(on: .left, ofSpread: spread), page(on: .right, ofSpread: spread)].compactMap { $0 }
    case .close(let page):
      [page]
    }
  }

  func isVisited(_ pageID: String) -> Bool { visited.contains(pageID) }

  // MARK: Animatable readings

  /// Fractional sheets turned: 1.4 means sheet 1 is 40% over.
  var sheets: Double { reading(Self.sheets) }

  /// 0 when the right page fills the view, 1 when the left one does. Meaningful
  /// only while a page is held close.
  var camera: Double { reading(Self.camera) }

  private func reading(_ value: (Rest) -> Double) -> Double {
    let here = value(rest)
    guard travel != 0, let neighbour = travel > 0 ? neighbour(after: rest) : neighbour(before: rest) else { return here }
    return here + (value(neighbour) - here) * abs(travel)
  }

  private static func sheets(_ rest: Rest) -> Double { Double(spread(of: rest)) }

  private static func camera(_ rest: Rest) -> Double {
    if case .close(let page) = rest, side(of: page) == .left { return 1 }
    return 0
  }

  private static func spread(of rest: Rest) -> Int {
    switch rest {
    case .flat(let spread): spread
    case .close(let page): spread(of: page)
    }
  }

  // MARK: Moves

  /// A whole spread lying flat, one page held close.
  func neighbour(after rest: Rest) -> Rest? {
    switch rest {
    case .flat(let spread): spread < lastSpread ? .flat(spread: spread + 1) : nil
    case .close(let page): page < lastPage ? .close(page: page + 1) : nil
    }
  }

  func neighbour(before rest: Rest) -> Rest? {
    switch rest {
    case .flat(let spread): spread > 0 ? .flat(spread: spread - 1) : nil
    case .close(let page): page > 0 ? .close(page: page - 1) : nil
    }
  }

  var canGoNext: Bool { neighbour(after: rest) != nil }
  var canGoPrevious: Bool { neighbour(before: rest) != nil }

  mutating func next() {
    if let next = neighbour(after: rest) { settle(on: next) }
  }

  mutating func previous() {
    if let previous = neighbour(before: rest) { settle(on: previous) }
  }

  /// Lying flat, brings the page on `side` close; held close, lays the book
  /// flat on that page's spread. The lining and the endpaper are not pages, so
  /// a tap on them does nothing.
  mutating func toggleZoom(on side: PassportPageSide) {
    switch rest {
    case .flat(let spread):
      if let page = page(on: side, ofSpread: spread) { settle(on: .close(page: page)) }
    case .close(let page):
      settle(on: .flat(spread: Self.spread(of: page)))
    }
  }

  /// One rest either way is as far as a drag goes. `fraction` is the finger's
  /// travel in page widths, negative when it moves left.
  mutating func scrub(byFraction fraction: Double) {
    let low: Double = canGoPrevious ? -1 : 0
    let high: Double = canGoNext ? 1 : 0
    travel = min(max(-fraction, low), high)
  }

  func releaseTarget(fling: Double) -> Rest {
    if travel > 0.4 || (fling > 0.7 && travel > 0.05) {
      return neighbour(after: rest) ?? rest
    } else if travel < -0.4 || (fling < -0.7 && travel < -0.05) {
      return neighbour(before: rest) ?? rest
    }
    return rest
  }

  mutating func settle(on target: Rest) {
    rest = clamped(target)
    travel = 0
  }

  /// Inks the pages in view. A move that finishes after the book has moved on,
  /// or while a finger is mid-drag, inks nothing new.
  mutating func markSettled() {
    guard travel == 0 else { return }
    let fresh = visiblePages.map { pageIDs[$0] }.filter { !visited.contains($0) }
    guard !fresh.isEmpty else { return }
    arrivals = fresh
    visited.formUnion(fresh)
  }

  /// Keeps the reader on the same page when the record reloads, or as near to
  /// it as the new booklet allows.
  mutating func update(pageIDs newIDs: [String]) {
    guard newIDs != pageIDs else { return }
    let anchor = visiblePages.last.map { pageIDs[$0] }
    let moved = anchor.flatMap(newIDs.firstIndex(of:))
    pageIDs = newIDs
    travel = 0
    switch rest {
    case .flat(let spread):
      rest = clamped(.flat(spread: moved.map(Self.spread(of:)) ?? spread))
    case .close(let page):
      rest = clamped(.close(page: moved ?? page))
    }
  }

  private func clamped(_ rest: Rest) -> Rest {
    switch rest {
    case .flat(let spread): .flat(spread: min(max(spread, 0), lastSpread))
    case .close(let page): .close(page: min(max(page, 0), lastPage))
    }
  }
}
