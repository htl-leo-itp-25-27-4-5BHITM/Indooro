import XCTest
@testable import IndooroNavigation

/// use-aisle-confidence-in-navigation group 3 (pure tracker).
final class AisleTrackerTests: XCTestCase {
    private func p(_ pairs: (Int, Float)...) -> [AisleProbability] {
        pairs.map { AisleProbability(id: $0.0, probability: $0.1) }
    }

    private func adopted(_ aisle: Int) -> AisleTracker {
        var tracker = AisleTracker()
        tracker.update(posterior: p((aisle, 0.9)), at: 0, frozen: false)
        XCTAssertEqual(tracker.currentAisleID, aisle)
        return tracker
    }

    func testFirstCandidateIsAdoptedWithoutHoldAndNotCountedAsSwitch() {
        var tracker = AisleTracker()
        tracker.update(posterior: p((3, 0.5)), at: 0, frozen: false)
        XCTAssertNil(tracker.currentAisleID, "below the enter probability")
        tracker.update(posterior: p((3, 0.7)), at: 0.5, frozen: false)
        XCTAssertEqual(tracker.currentAisleID, 3)
        XCTAssertEqual(tracker.switchCount, 0)
    }

    func testSustainedSwitchAtTwoSecondsCountsOnce() {
        var tracker = adopted(3)
        var switchedAt: TimeInterval?
        for i in 0...4 {
            let t = Double(i) * 0.5
            tracker.update(posterior: p((5, 0.7), (3, 0.3)), at: t, frozen: false)
            if tracker.currentAisleID == 5, switchedAt == nil { switchedAt = t }
        }
        XCTAssertEqual(switchedAt, 2.0)
        XCTAssertEqual(tracker.currentAisleID, 5)
        XCTAssertEqual(tracker.switchCount, 1)
    }

    func testOscillatingPosteriorNeverSwitches() {
        var tracker = adopted(3)
        for i in 0..<40 {
            let posterior = i % 2 == 0 ? p((5, 0.55), (3, 0.45)) : p((3, 0.55), (5, 0.45))
            tracker.update(posterior: posterior, at: Double(i) * 0.5, frozen: false)
        }
        XCTAssertEqual(tracker.currentAisleID, 3)
        XCTAssertEqual(tracker.switchCount, 0)
    }

    func testStrongButAlternatingCandidateResetsTheTimer() {
        var tracker = adopted(3)
        for i in 0..<20 {
            // 0.7 for aisle 5 for 1.5 s, then one tick back: the hold never completes.
            let strong = i % 4 != 3
            tracker.update(posterior: strong ? p((5, 0.7), (3, 0.3)) : p((3, 0.7), (5, 0.3)), at: Double(i) * 0.5, frozen: false)
        }
        XCTAssertEqual(tracker.currentAisleID, 3)
        XCTAssertEqual(tracker.switchCount, 0)
    }

    func testMarginIsRequired() {
        var tracker = adopted(3)
        for i in 0..<12 {
            tracker.update(posterior: p((5, 0.62), (3, 0.5)), at: Double(i) * 0.5, frozen: false)
        }
        XCTAssertEqual(tracker.currentAisleID, 3, "0.12 above the current aisle is below the margin 0.2")
    }

    func testFrozenTrackerDoesNotSwitchOrLose() {
        var tracker = adopted(3)
        for i in 0..<20 {
            tracker.update(posterior: p((5, 0.9)), at: Double(i) * 0.5, frozen: true)
        }
        XCTAssertEqual(tracker.currentAisleID, 3)
        XCTAssertEqual(tracker.switchCount, 0)
    }

    func testCurrentAisleIsLostAfterTheHoldBelowTheLostProbability() {
        var tracker = adopted(3)
        tracker.update(posterior: p((7, 0.5), (3, 0.05)), at: 1.0, frozen: false)
        tracker.update(posterior: p((7, 0.5), (3, 0.05)), at: 2.0, frozen: false)
        XCTAssertEqual(tracker.currentAisleID, 3, "held for 1.0 s only (and 7 has no margin hold yet)")
        tracker.update(posterior: p((3, 0.1)), at: 3.5, frozen: false)
        XCTAssertNil(tracker.currentAisleID)
    }

    func testTieGoesToTheLowerIdAndZeroIsNeverACandidate() {
        var tracker = AisleTracker()
        tracker.update(posterior: p((0, 0.9), (4, 0.7), (2, 0.7)), at: 0, frozen: false)
        XCTAssertEqual(tracker.currentAisleID, 2)
        var open = AisleTracker()
        open.update(posterior: p((0, 0.95)), at: 0, frozen: false)
        XCTAssertNil(open.currentAisleID)
    }

    func testClearDropsTheAisle() {
        var tracker = adopted(3)
        tracker.clear()
        XCTAssertNil(tracker.currentAisleID)
    }
}
