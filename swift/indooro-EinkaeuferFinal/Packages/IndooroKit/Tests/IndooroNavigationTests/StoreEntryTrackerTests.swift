import Foundation
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// Spec `mobile-store-detection`: entry decision rules (EP-73). All thresholds are the provisional
/// defaults of `StoreEntryConfig` (spec/design values, not measured); the observations are synthetic.
final class StoreEntryTrackerTests: XCTestCase {
    private let storeA = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!
    private let storeB = UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002")!
    private let storeC = UUID(uuidString: "CCCCCCCC-0000-0000-0000-000000000003")!

    private func obs(_ store: UUID, _ rssi: Int, at t: TimeInterval, key: String? = nil) -> StoreEntryObservation {
        StoreEntryObservation(storeId: store, beaconKey: key ?? "beacon-\(store.uuidString.prefix(4))", rssi: rssi, timestamp: t)
    }

    private func feed(_ tracker: inout StoreEntryTracker, _ list: [StoreEntryObservation]) -> [StoreEntryDecision] {
        list.map { tracker.observe($0) }
    }

    /// Brings the tracker to "store A current, last heard at `t`".
    private func trackerInA(lastHeard t: TimeInterval = 2) -> StoreEntryTracker {
        var tracker = StoreEntryTracker()
        _ = feed(&tracker, [obs(storeA, -65, at: t - 2), obs(storeA, -65, at: t - 1), obs(storeA, -65, at: t)])
        XCTAssertEqual(tracker.currentStoreId, storeA)
        return tracker
    }

    // MARK: Confirmation

    func testDefaultsAreTheDocumentedPlaceholders() {
        let c = StoreEntryConfig()
        XCTAssertEqual(c.confirmCount, 3)
        XCTAssertEqual(c.confirmWindowSeconds, 10)
        XCTAssertEqual(c.enterRSSI, -85)
        XCTAssertEqual(c.rivalMarginDb, 6)
        XCTAssertEqual(c.leaveAfterSilenceSeconds, 120)
        XCTAssertEqual(c.switchSilenceSeconds, 30)
    }

    func testThreeReadingsConfirmExactlyOnce() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, (0..<6).map { obs(storeB, -70, at: Double($0) * 2) })
        XCTAssertEqual(decisions[0], .none)
        XCTAssertEqual(decisions[1], .none)
        XCTAssertEqual(decisions[2], .entered(storeB))
        XCTAssertEqual(decisions.filter { $0 == .entered(storeB) }.count, 1)
        XCTAssertEqual(decisions[3...], [.none, .none, .none])
        XCTAssertEqual(tracker.currentStoreId, storeB)
    }

    func testReadingsEightSecondsApartDoNotConfirm() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, [obs(storeB, -70, at: 0), obs(storeB, -70, at: 8), obs(storeB, -70, at: 16)])
        XCTAssertEqual(decisions, [.none, .none, .none])
        XCTAssertNil(tracker.currentStoreId)
    }

    func testWeakReadingsDoNotConfirm() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, (0..<5).map { obs(storeB, -92, at: Double($0) * 2) })
        XCTAssertEqual(decisions, Array(repeating: .none, count: 5))
        XCTAssertNil(tracker.currentStoreId)
    }

    func testSingleWeakReadingNeverActivates() {
        var tracker = StoreEntryTracker()
        XCTAssertEqual(tracker.observe(obs(storeB, -95, at: 0)), .none)
        XCTAssertNil(tracker.currentStoreId)
    }

    func testNonNegativeRSSIIsIgnored() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, [
            obs(storeB, 0, at: 0), obs(storeB, 12, at: 1), obs(storeB, -70, at: 2), obs(storeB, -70, at: 3),
        ])
        XCTAssertEqual(decisions, [.none, .none, .none, .none])
        XCTAssertEqual(tracker.observe(obs(storeB, -70, at: 4)), .entered(storeB))
    }

    func testScoreIsMeanOfThreeStrongestReadings() {
        // Two strong readings and one very weak one: mean -70, -70, -100 = -80 >= -85 confirms.
        var tracker = StoreEntryTracker()
        XCTAssertEqual(feed(&tracker, [obs(storeB, -100, at: 0), obs(storeB, -70, at: 1), obs(storeB, -70, at: 2)]).last, .entered(storeB))
        // Same count, mean -88 does not.
        var weak = StoreEntryTracker()
        XCTAssertEqual(feed(&weak, [obs(storeB, -100, at: 0), obs(storeB, -85, at: 1), obs(storeB, -80, at: 2)]).last, StoreEntryDecision.none)
    }

    // MARK: Rival rule

    func testTwoStoresHeardEquallyGiveNone() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, [
            obs(storeB, -70, at: 0), obs(storeC, -72, at: 1), obs(storeB, -70, at: 2),
            obs(storeC, -72, at: 3), obs(storeB, -70, at: 4), obs(storeC, -72, at: 5),
        ])
        XCTAssertEqual(decisions, Array(repeating: .none, count: 6))
        XCTAssertNil(tracker.currentStoreId)
    }

    func testRivalLeadingByMarginEntersTheLeader() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, [
            obs(storeB, -60, at: 0), obs(storeC, -80, at: 1), obs(storeB, -60, at: 2),
            obs(storeC, -80, at: 3), obs(storeB, -60, at: 4),
        ])
        XCTAssertEqual(decisions.last, .entered(storeB))
        XCTAssertEqual(tracker.currentStoreId, storeB)
    }

    func testLeadOfExactlyTheMarginIsEnough() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, [
            obs(storeB, -70, at: 0), obs(storeC, -76, at: 1), obs(storeB, -70, at: 2),
            obs(storeC, -76, at: 3), obs(storeB, -70, at: 4),
        ])
        XCTAssertEqual(decisions.last, .entered(storeB))
    }

    // MARK: Switch

    func testSwitchAfterSilenceOfCurrentStore() {
        var tracker = trackerInA(lastHeard: 2)
        let decisions = feed(&tracker, [obs(storeB, -70, at: 42), obs(storeB, -70, at: 43), obs(storeB, -70, at: 44)])
        XCTAssertEqual(decisions.last, .switched(from: storeA, to: storeB))
        XCTAssertEqual(tracker.currentStoreId, storeB)
    }

    func testNeighbourWhileCurrentIsFreshGivesNone() {
        var tracker = trackerInA(lastHeard: 2)
        _ = tracker.observe(obs(storeA, -65, at: 5))
        let decisions = feed(&tracker, [obs(storeB, -75, at: 6), obs(storeB, -75, at: 7), obs(storeB, -75, at: 8)])
        XCTAssertEqual(decisions, [.none, .none, .none])
        XCTAssertEqual(tracker.currentStoreId, storeA)
    }

    func testSwitchWhenCandidateLeadsByMargin() {
        var tracker = StoreEntryTracker()
        _ = feed(&tracker, [obs(storeA, -80, at: 0), obs(storeA, -80, at: 1), obs(storeA, -80, at: 2)])
        XCTAssertEqual(tracker.currentStoreId, storeA)
        let decisions = feed(&tracker, [obs(storeB, -60, at: 6), obs(storeB, -60, at: 7), obs(storeB, -60, at: 8)])
        XCTAssertEqual(decisions.last, .switched(from: storeA, to: storeB))
    }

    func testCurrentSilentForTenSecondsButNotThirtyDoesNotSwitch() {
        var tracker = trackerInA(lastHeard: 2)
        let decisions = feed(&tracker, [obs(storeB, -70, at: 20), obs(storeB, -70, at: 21), obs(storeB, -70, at: 22)])
        XCTAssertEqual(decisions, [.none, .none, .none])
        XCTAssertEqual(tracker.currentStoreId, storeA)
    }

    // MARK: Leave

    func testLeftAfterSilenceThenNone() {
        var tracker = trackerInA(lastHeard: 2)
        XCTAssertEqual(tracker.tick(now: 100), .none)
        XCTAssertEqual(tracker.tick(now: 132), .left(storeA))
        XCTAssertNil(tracker.currentStoreId)
        XCTAssertEqual(tracker.tick(now: 140), .none)
    }

    func testReadingsOfCurrentStoreDelayLeaving() {
        var tracker = trackerInA(lastHeard: 2)
        _ = tracker.observe(obs(storeA, -70, at: 100))
        XCTAssertEqual(tracker.tick(now: 150), .none)
        XCTAssertEqual(tracker.tick(now: 220), .left(storeA))
    }

    func testReenterAfterLeft() {
        var tracker = trackerInA(lastHeard: 2)
        XCTAssertEqual(tracker.tick(now: 200), .left(storeA))
        let decisions = feed(&tracker, [obs(storeA, -65, at: 300), obs(storeA, -65, at: 301), obs(storeA, -65, at: 302)])
        XCTAssertEqual(decisions.last, .entered(storeA))
    }

    func testJumpForwardGivesOneLeft() {
        var tracker = trackerInA(lastHeard: 2)
        XCTAssertEqual(tracker.tick(now: 10_000), .left(storeA))
        XCTAssertEqual(tracker.tick(now: 20_000), .none)
    }

    func testTimestampGoingBackwardsIsClamped() {
        var tracker = StoreEntryTracker()
        _ = tracker.observe(obs(storeB, -70, at: 100))
        _ = tracker.observe(obs(storeB, -70, at: 101))
        // A reading stamped 50 s earlier counts as if it arrived at 101 and confirms.
        XCTAssertEqual(tracker.observe(obs(storeB, -70, at: 50)), .entered(storeB))
        // A tick in the past does not make the store look recently heard or crash.
        XCTAssertEqual(tracker.tick(now: 0), .none)
        XCTAssertEqual(tracker.tick(now: 101 + 120), .left(storeB))
    }

    // MARK: Pin

    func testPinnedStoreGivesSuggestedOnce() {
        var tracker = StoreEntryTracker()
        tracker.pin(storeA)
        XCTAssertEqual(tracker.currentStoreId, storeA)
        let decisions = feed(&tracker, (0..<6).map { obs(storeB, -70, at: Double($0)) })
        XCTAssertEqual(decisions[2], .suggested(storeB))
        XCTAssertEqual(decisions.filter { $0 == .suggested(storeB) }.count, 1)
        XCTAssertEqual(tracker.currentStoreId, storeA)
    }

    func testPinnedStoreIsNeverLeftOrSwitched() {
        var tracker = StoreEntryTracker()
        tracker.pin(storeA)
        XCTAssertEqual(tracker.tick(now: 5_000), .none)
        XCTAssertEqual(tracker.currentStoreId, storeA)
        let decisions = feed(&tracker, (0..<4).map { obs(storeB, -60, at: 6_000 + Double($0)) })
        XCTAssertFalse(decisions.contains { if case .switched = $0 { return true } else { return false } })
        XCTAssertEqual(tracker.tick(now: 9_000), .none)
        XCTAssertEqual(tracker.currentStoreId, storeA)
    }

    func testPinWhileOtherStoreIsCurrentReplacesIt() {
        var tracker = trackerInA()
        tracker.pin(storeC)
        XCTAssertEqual(tracker.currentStoreId, storeC)
        XCTAssertEqual(tracker.pinnedStoreId, storeC)
    }

    func testUnpinKeepsCurrentStoreAndAllowsLeaving() {
        var tracker = StoreEntryTracker()
        tracker.pin(storeA)
        _ = tracker.tick(now: 10)
        tracker.pin(nil)
        XCTAssertNil(tracker.pinnedStoreId)
        XCTAssertEqual(tracker.currentStoreId, storeA)
        XCTAssertEqual(tracker.tick(now: 10 + 119), .none)
        XCTAssertEqual(tracker.tick(now: 10 + 121), .left(storeA))
    }

    func testChangingPinAllowsSuggestingAgain() {
        var tracker = StoreEntryTracker()
        tracker.pin(storeA)
        XCTAssertEqual(feed(&tracker, (0..<3).map { obs(storeB, -70, at: Double($0)) }).last, .suggested(storeB))
        tracker.pin(storeC)
        XCTAssertEqual(tracker.observe(obs(storeB, -70, at: 3)), .suggested(storeB))
    }

    func testPinnedStoreStillBlocksWeakerSuggestion() {
        var tracker = StoreEntryTracker()
        tracker.pin(storeA)
        _ = tracker.observe(obs(storeA, -60, at: 0))
        let decisions = feed(&tracker, [obs(storeB, -70, at: 1), obs(storeB, -70, at: 2), obs(storeB, -70, at: 3)])
        XCTAssertEqual(decisions, [.none, .none, .none])
    }

    func testPinAfterSwitchStartsFreshSilenceClock() {
        // A was heard at t=2, B replaced it at t=50. Pinning A at t=60 and unpinning at t=61 must not make
        // A look silent since t=2: the silence clock starts at the pin, not at the stale reading.
        var tracker = trackerInA(lastHeard: 2)
        XCTAssertEqual(feed(&tracker, [obs(storeB, -70, at: 50), obs(storeB, -70, at: 51), obs(storeB, -70, at: 52)]).last,
                       .switched(from: storeA, to: storeB))
        _ = tracker.tick(now: 60)
        tracker.pin(storeA)
        _ = tracker.tick(now: 61)
        tracker.pin(nil)
        XCTAssertEqual(tracker.tick(now: 130), .none)
        XCTAssertEqual(tracker.tick(now: 61 + 121), .left(storeA))
    }

    // MARK: Hostile input

    func testNonFiniteTimestampsAreIgnored() {
        var tracker = trackerInA(lastHeard: 2)
        XCTAssertEqual(tracker.observe(obs(storeB, -60, at: .nan)), .none)
        XCTAssertEqual(tracker.observe(obs(storeB, -60, at: .infinity)), .none)
        XCTAssertEqual(tracker.tick(now: .nan), .none)
        XCTAssertEqual(tracker.tick(now: .infinity), .none)
        XCTAssertEqual(tracker.currentStoreId, storeA)
        // The clock was not poisoned: normal time still works.
        XCTAssertEqual(tracker.tick(now: 2 + 121), .left(storeA))
    }

    func testExtremeRSSIDoesNotTrap() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, (0..<3).map { obs(storeB, Int.min, at: Double($0)) })
        XCTAssertEqual(decisions, [.none, .none, .none])
        XCTAssertNil(tracker.currentStoreId)
    }

    func testExactlyEqualScoresNeverPickAStore() {
        var tracker = StoreEntryTracker()
        let decisions = feed(&tracker, (0..<8).map { obs($0 % 2 == 0 ? storeB : storeC, -70, at: Double($0)) })
        XCTAssertEqual(decisions, Array(repeating: .none, count: 8))
        XCTAssertNil(tracker.currentStoreId)
    }

    func testFreshTrackerHasNoMemoryOfEarlierRuns() {
        // Spec "App restart": a new tracker starts empty; one reading never activates.
        var tracker = StoreEntryTracker()
        XCTAssertNil(tracker.currentStoreId)
        XCTAssertNil(tracker.pinnedStoreId)
        XCTAssertEqual(tracker.tick(now: 1_000), .none)
        XCTAssertEqual(tracker.observe(obs(storeB, -60, at: 1_001)), .none)
    }

    // MARK: Reset and determinism

    func testResetClearsEverything() {
        var tracker = StoreEntryTracker()
        tracker.pin(storeA)
        _ = tracker.observe(obs(storeB, -70, at: 0))
        tracker.reset()
        XCTAssertNil(tracker.currentStoreId)
        XCTAssertNil(tracker.pinnedStoreId)
        // Old readings are gone: two more readings do not confirm.
        XCTAssertEqual(feed(&tracker, [obs(storeB, -70, at: 1), obs(storeB, -70, at: 2)]), [.none, .none])
    }

    func testSameObservationsGiveSameDecisions() {
        let list: [StoreEntryObservation] = [
            obs(storeA, -70, at: 0), obs(storeB, -75, at: 1), obs(storeA, -68, at: 2), obs(storeA, -70, at: 3),
            obs(storeB, -60, at: 50), obs(storeB, -60, at: 51), obs(storeB, -60, at: 52),
        ]
        var first = StoreEntryTracker()
        var second = StoreEntryTracker()
        XCTAssertEqual(feed(&first, list), feed(&second, list))
        XCTAssertEqual(first.currentStoreId, second.currentStoreId)
    }

    // MARK: Property test (seeded; synthetic sequences)

    func testRandomSequencesKeepInvariants() {
        let stores = [storeA, storeB, storeC]
        for seed in 0..<200 {
            var rng = SplitMix64(seed: UInt64(seed) &+ 7_000)
            var tracker = StoreEntryTracker()
            var now: TimeInterval = 0
            var expectedCurrent: UUID?
            for step in 0..<120 {
                let pinnedBefore = tracker.pinnedStoreId
                let currentBefore = tracker.currentStoreId
                XCTAssertEqual(currentBefore, expectedCurrent, "seed \(seed) step \(step)")
                let op = Int.random(in: 0..<100, using: &rng)
                var decision = StoreEntryDecision.none
                var isPin = false
                if op < 70 {
                    let jump = Double.random(in: -5...40, using: &rng)
                    now += op < 60 ? Double.random(in: 0...3, using: &rng) : jump
                    let rssi = Int.random(in: -100...5, using: &rng)
                    decision = tracker.observe(obs(stores.randomElement(using: &rng)!, rssi, at: now))
                } else if op < 88 {
                    now += Double.random(in: 0...200, using: &rng)
                    decision = tracker.tick(now: now)
                } else if op < 96 {
                    isPin = true
                    let target = Bool.random(using: &rng) ? stores.randomElement(using: &rng)! : nil
                    tracker.pin(target)
                    if let target { expectedCurrent = target }
                } else {
                    tracker.reset()
                    expectedCurrent = nil
                }
                if !isPin, pinnedBefore != nil {
                    switch decision {
                    case .switched, .left, .entered:
                        XCTFail("seed \(seed) step \(step): \(decision) while pinned")
                    default: break
                    }
                }
                switch decision {
                case .entered(let id):
                    XCTAssertNil(currentBefore, "seed \(seed) step \(step): entered with a current store")
                    expectedCurrent = id
                case .switched(let from, let to):
                    XCTAssertEqual(from, currentBefore)
                    XCTAssertNotEqual(from, to)
                    expectedCurrent = to
                case .left(let id):
                    XCTAssertEqual(id, currentBefore)
                    expectedCurrent = nil
                case .suggested(let id):
                    XCTAssertNotEqual(id, currentBefore)
                    XCTAssertNotNil(pinnedBefore)
                case .none: break
                }
                XCTAssertEqual(tracker.currentStoreId, expectedCurrent, "seed \(seed) step \(step)")
            }
        }
    }
}
