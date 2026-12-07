import XCTest
import IndooroPropertyKit
@testable import IndooroNavigation

/// Requirement "Spoken announcements are spaced and never collide with another announcement".
final class GuidanceAnnouncementSchedulerTests: XCTestCase {
    private func instruction(step: Int = 0, distance: Float, approximate: Bool = false) -> GuidanceInstruction {
        GuidanceInstruction(
            stepIndex: step, maneuver: .turn(.right, .normal), distanceMeters: distance,
            text: "t\(step)", detailText: nil, accessibilityLabel: "label \(step) at \(distance)", isApproximate: approximate
        )
    }

    func testFirstInstructionIsSpokenAtOnce() {
        var s = GuidanceAnnouncementScheduler()
        let i = instruction(distance: 9)
        XCTAssertEqual(s.submit(i, nowSeconds: 100, isBlocked: false), i.accessibilityLabel)
    }

    func testTooSoonAfterLastAnnouncement() {
        var s = GuidanceAnnouncementScheduler()
        _ = s.submit(instruction(step: 0, distance: 9), nowSeconds: 100, isBlocked: false)
        let next = instruction(step: 1, distance: 9)
        XCTAssertNil(s.submit(next, nowSeconds: 101.5, isBlocked: false))
        XCTAssertEqual(s.nextDueSeconds, 104.0)
        XCTAssertEqual(s.poll(nowSeconds: 104.0, isBlocked: false), next.accessibilityLabel)
        XCTAssertNil(s.nextDueSeconds)
    }

    func testOnlyNewestPendingIsSpoken() {
        var s = GuidanceAnnouncementScheduler()
        _ = s.submit(instruction(step: 0, distance: 9), nowSeconds: 100, isBlocked: false)
        XCTAssertNil(s.submit(instruction(step: 1, distance: 9), nowSeconds: 101, isBlocked: false))
        let step2 = instruction(step: 2, distance: 9)
        XCTAssertNil(s.submit(step2, nowSeconds: 102, isBlocked: false))
        XCTAssertEqual(s.poll(nowSeconds: 104, isBlocked: false), step2.accessibilityLabel)
        // Step 1 never reached the policy; nothing is pending any more.
        XCTAssertNil(s.poll(nowSeconds: 200, isBlocked: false))
    }

    func testBlockedByArrivalSuggestion() {
        var s = GuidanceAnnouncementScheduler()
        let i = instruction(distance: 9)
        XCTAssertNil(s.submit(i, nowSeconds: 100, isBlocked: true))
        XCTAssertNil(s.poll(nowSeconds: 200, isBlocked: true))
        XCTAssertEqual(s.poll(nowSeconds: 200, isBlocked: false), i.accessibilityLabel)
    }

    func testPolicySaysNo() {
        var s = GuidanceAnnouncementScheduler()
        _ = s.submit(instruction(step: 0, distance: 9), nowSeconds: 100, isBlocked: false)
        XCTAssertNil(s.submit(instruction(step: 0, distance: 8), nowSeconds: 110, isBlocked: false))
        XCTAssertNil(s.nextDueSeconds)
    }

    func testApproximateThenTrusted() {
        var s = GuidanceAnnouncementScheduler()
        XCTAssertNil(s.submit(instruction(distance: 12, approximate: true), nowSeconds: 100, isBlocked: false))
        let trusted = instruction(distance: 11)
        XCTAssertEqual(s.submit(trusted, nowSeconds: 105, isBlocked: false), trusted.accessibilityLabel)
    }

    func testResetForgetsEverything() {
        var s = GuidanceAnnouncementScheduler()
        _ = s.submit(instruction(step: 0, distance: 9), nowSeconds: 100, isBlocked: false)
        _ = s.submit(instruction(step: 1, distance: 9), nowSeconds: 101, isBlocked: false)
        s.reset()
        XCTAssertNil(s.nextDueSeconds)
        XCTAssertNil(s.poll(nowSeconds: 102, isBlocked: false))
        let again = instruction(step: 0, distance: 9)
        XCTAssertEqual(s.submit(again, nowSeconds: 101, isBlocked: false), again.accessibilityLabel)
    }

    func testNonFiniteTime() {
        var s = GuidanceAnnouncementScheduler()
        let i = instruction(distance: 9)
        XCTAssertNil(s.submit(i, nowSeconds: 100, isBlocked: true))
        XCTAssertNil(s.poll(nowSeconds: .nan, isBlocked: false))
        XCTAssertNil(s.poll(nowSeconds: .infinity, isBlocked: false))
        XCTAssertEqual(s.poll(nowSeconds: 101, isBlocked: false), i.accessibilityLabel)
        var fresh = GuidanceAnnouncementScheduler()
        XCTAssertNil(fresh.submit(i, nowSeconds: .nan, isBlocked: false))
        XCTAssertNil(fresh.nextDueSeconds)
        XCTAssertEqual(fresh.poll(nowSeconds: 1, isBlocked: false), nil, "NaN submit changed nothing, nothing pending")
    }

    func testRandomSequencesKeepInvariants() {
        var rng = SplitMix64(seed: 78_2026)
        for _ in 0..<200 {
            var s = GuidanceAnnouncementScheduler()
            var now = 1000.0
            var latest: GuidanceInstruction?
            var lastSpoken: Double?
            var step = 0
            for _ in 0..<40 {
                now += Double(rng.next() % 3000) / 1000.0
                let blocked = rng.next() % 4 == 0
                var result: String?
                if rng.next() % 2 == 0 {
                    if rng.next() % 3 == 0 { step += 1 }
                    let d = Float(rng.next() % 300) / 10
                    let i = instruction(step: step, distance: d, approximate: rng.next() % 5 == 0)
                    latest = i
                    result = s.submit(i, nowSeconds: now, isBlocked: blocked)
                } else {
                    result = s.poll(nowSeconds: now, isBlocked: blocked)
                }
                if let text = result {
                    XCTAssertFalse(blocked)
                    XCTAssertEqual(text, latest?.accessibilityLabel)
                    if let last = lastSpoken { XCTAssertGreaterThanOrEqual(now - last, s.minIntervalSeconds) }
                    lastSpoken = now
                }
            }
        }
    }
}
