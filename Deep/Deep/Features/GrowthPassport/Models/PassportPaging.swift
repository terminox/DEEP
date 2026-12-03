import Foundation

/// Leaves are tracked by identity, so a record that reloads with plants added or
/// removed never moves a stamp onto another leaf.
struct PassportPaging: Equatable {
  private(set) var leafIDs: [String]
  private(set) var index: Int
  /// Fractional leaf position: 1.4 means leaf 1 is 40% turned.
  private(set) var position: Double
  private(set) var visited: Set<String>

  init(leafIDs: [String], openAt leaf: Int? = nil) {
    self.leafIDs = leafIDs
    let start = min(max(leaf ?? 0, 0), max(leafIDs.count - 1, 0))
    index = start
    position = Double(start)
    visited = []
    if leaf != nil { markSettled() }
  }

  var lastIndex: Int { max(leafIDs.count - 1, 0) }

  func isVisited(_ leafID: String) -> Bool { visited.contains(leafID) }

  mutating func update(leafIDs newIDs: [String]) {
    guard newIDs != leafIDs else { return }
    let current = leafIDs.indices.contains(index) ? leafIDs[index] : nil
    leafIDs = newIDs
    index = min(max(current.flatMap(newIDs.firstIndex(of:)) ?? index, 0), lastIndex)
    position = Double(index)
  }

  /// One leaf either way is as far as a drag goes.
  mutating func scrub(byFraction fraction: Double) {
    let low = Double(max(index - 1, 0))
    let high = Double(min(index + 1, lastIndex))
    position = min(max(Double(index) - fraction, low), high)
  }

  func releaseTarget(fling: Double) -> Int {
    let travel = position - Double(index)
    var target = index
    if travel > 0.4 || (fling > 0.7 && travel > 0.05) {
      target = index + 1
    } else if travel < -0.4 || (fling < -0.7 && travel < -0.05) {
      target = index - 1
    }
    return clamped(target)
  }

  var nearestLeaf: Int { clamped(Int(position.rounded())) }

  mutating func settle(on target: Int) {
    index = clamped(target)
    position = Double(index)
  }

  /// Inks the leaf the book rests on. A turn that finishes after the book has
  /// moved on, or while a finger is mid-drag, inks nothing.
  mutating func markSettled() {
    guard leafIDs.indices.contains(index), position == Double(index) else { return }
    visited.insert(leafIDs[index])
  }

  private func clamped(_ leaf: Int) -> Int { min(max(leaf, 0), lastIndex) }
}
