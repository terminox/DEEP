#if EXPERIMENTS
import Foundation
import Testing
@testable import Deep

/// Mindful Flower opens one ring of petals for every minute of the sit, and
/// Watercolor paints that same growth.
@MainActor
struct FlowerGrowthTests {
  /// A sit fed tick by tick, with `step` called every `every` frames.
  private func feed(_ frames: Int, length: Double, every: Int, step: (LiveSit) -> Void) -> LiveSit {
    let recording = EEGSessionRecording.regular
    let sit = LiveSit(length: length)
    for index in 0..<frames {
      let frame = recording.frames[index % recording.frames.count]
      var artifacts: [EEGArtifactKind] = []
      if frame.blink { artifacts.append(.blink) }
      if frame.jawClench { artifacts.append(.jawClench) }
      sit.absorb(HeadbandTick(frame: frame, artifacts: artifacts, fit: SensorFit(channels: frame.fit, headbandOn: true)))
      if index % every == 0 { step(sit) }
    }
    step(sit)
    return sit
  }

  private func signature(_ growth: FlowerGrowth) -> [[Double]] {
    growth.rings.map { ring in ring.petals.flatMap { [$0.angle, $0.tip, $0.ink.hue, $0.appearsAt] } }
  }

  @Test("A 3, 5 or 10-minute sit grows 3, 5 or 10 rings", arguments: [
    (SitLength.three, 3), (.five, 5), (.ten, 10)
  ])
  func ringPerMinute(length: SitLength, rings: Int) {
    let growth = FlowerGrowth(length: length.seconds)
    growth.catchUp(with: .replaying(.regular, length: length.seconds))
    #expect(growth.ringCount == rings)
    #expect(growth.rings.count == rings)
    #expect(growth.rings.allSatisfy { $0.isComplete })
  }

  @Test("A flower grown as the sit goes is the flower grown all at once")
  func incrementalMatchesWhole() {
    let whole = FlowerGrowth(length: 300)
    whole.catchUp(with: .replaying(.regular, length: 300))
    let growing = FlowerGrowth(length: 300)
    _ = feed(3000, length: 300, every: 37) { growing.catchUp(with: $0) }
    #expect(signature(growing) == signature(whole))
    #expect(growing.pollen.map(\.at) == whole.pollen.map(\.at))
  }

  @Test("Every ring opens 5 to 30 petals, wider rings more")
  func petalCounts() {
    let growth = FlowerGrowth(length: 600)
    growth.catchUp(with: .replaying(.regular, length: 600))
    #expect(growth.rings.allSatisfy { (5...30).contains($0.count) })
    #expect(growth.rings.last!.count > growth.rings.first!.count)
    // Rings grow outwards.
    #expect(zip(growth.rings, growth.rings.dropFirst()).allSatisfy { $0.tip < $1.tip })
  }

  @Test("A petal only appears once its slice of the minute is in")
  func onlyThePast() {
    let growth = FlowerGrowth(length: 180)
    growth.catchUp(with: .replaying(.regular, length: 180, upTo: 7.9))
    #expect(growth.rings.isEmpty)
    growth.catchUp(with: .replaying(.regular, length: 180, upTo: 30))
    let petals = growth.rings.flatMap(\.petals)
    #expect(!petals.isEmpty)
    #expect(petals.allSatisfy { $0.appearsAt <= 30 })
  }

  @Test("A sit ended early keeps the petals of the ring it was opening")
  func endedEarly() {
    let sit = LiveSit.replaying(.regular, length: 300, upTo: 95)
    sit.finish()
    let growth = FlowerGrowth(length: 300)
    growth.catchUp(with: sit)
    #expect(growth.rings.count == 2)
    #expect(growth.rings[0].isComplete)
    #expect(!growth.rings[1].isComplete)
    #expect(!growth.rings[1].petals.isEmpty)
  }

  @Test("The painting lays one ring of marks per flower ring, the same in steps as at once")
  func watercolorFollowsFlower() {
    let whole = WatercolorModel(length: 300)
    whole.catchUp(with: .replaying(.regular, length: 300))
    #expect(whole.rings.count == whole.flower.rings.count)
    #expect(whole.rings.allSatisfy { $0.isComplete })
    #expect(whole.rings.allSatisfy { !$0.layers.isEmpty })

    let growing = WatercolorModel(length: 300)
    _ = feed(3000, length: 300, every: 23) { growing.catchUp(with: $0) }
    func marks(_ model: WatercolorModel) -> [[Double]] {
      model.rings.map { ring in ring.layers.flatMap { $0 }.flatMap { [$0.tip.x, $0.tip.y, $0.hue, $0.dilution] } }
    }
    #expect(marks(growing) == marks(whole))
    #expect(growing.splatter.count == whole.splatter.count)
  }
}
#endif
