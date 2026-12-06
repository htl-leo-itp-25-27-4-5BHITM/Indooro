import XCTest
@testable import IndooroNavigation

/// Requirement "Announcements are limited by a pure policy".
final class GuidanceAnnouncementTests: XCTestCase {
    private func make(step: Int = 0, distance: Float, approximate: Bool = false) -> GuidanceInstruction {
        GuidanceInstruction(
            stepIndex: step, maneuver: .turn(.right, .normal), distanceMeters: distance,
            text: "t", detailText: nil, accessibilityLabel: "t.", isApproximate: approximate
        )
    }

    func testWalkTowardsATurn() {
        var policy = GuidanceAnnouncementPolicy()
        let results = [25, 9, 8, 2.9, 1].map { policy.shouldAnnounce(make(distance: Float($0))) }
        XCTAssertEqual(results, [true, true, false, true, false])
    }

    func testFirstInstructionAlreadyInsideABand() {
        var policy = GuidanceAnnouncementPolicy()
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 2.5)))
        XCTAssertFalse(policy.shouldAnnounce(make(distance: 2.0)))
    }

    func testNextStepIsAnnounced() {
        var policy = GuidanceAnnouncementPolicy()
        _ = policy.shouldAnnounce(make(step: 0, distance: 25))
        _ = policy.shouldAnnounce(make(step: 0, distance: 9))
        _ = policy.shouldAnnounce(make(step: 0, distance: 1))
        XCTAssertTrue(policy.shouldAnnounce(make(step: 1, distance: 12)))
        XCTAssertFalse(policy.shouldAnnounce(make(step: 1, distance: 11)))
    }

    func testNotTrustedIsNeverAnnouncedAndKeepsMemory() {
        var policy = GuidanceAnnouncementPolicy()
        XCTAssertFalse(policy.shouldAnnounce(make(distance: 25, approximate: true)))
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 25)))
        XCTAssertFalse(policy.shouldAnnounce(make(distance: 9, approximate: true)))
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 9)))
    }

    func testResetAfterNewRoute() {
        var policy = GuidanceAnnouncementPolicy()
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 25)))
        XCTAssertFalse(policy.shouldAnnounce(make(distance: 24)))
        policy.reset()
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 24)))
    }

    func testDistanceExactlyOnBandCountsAsFallen() {
        var policy = GuidanceAnnouncementPolicy()
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 25)))
        XCTAssertTrue(policy.shouldAnnounce(make(distance: 10)))
    }

    func testWithRealRouteAndNoJitterFlooding() {
        let route = GuidanceRoute.make(
            polyline: [SIMD2(0, 0), SIMD2(30, 0), SIMD2(30, 5)], stopTitle: nil, landmarks: [], config: .default
        )
        var policy = GuidanceAnnouncementPolicy()
        var announced = 0
        // Progress jitters back and forth around 21 m: only the first call and the 10 m band fire.
        for p in stride(from: Float(0), through: 30, by: 0.5) {
            let jitter: Float = Int(p * 2) % 2 == 0 ? 0 : -0.3
            if policy.shouldAnnounce(route.instruction(atProgress: max(0, p + jitter), positionTrusted: true, config: .default)) {
                announced += 1
            }
        }
        // turn step: first, 10 m band, 3 m band; arrival step: first call on step change plus its bands.
        XCTAssertLessThanOrEqual(announced, 6)
        XCTAssertGreaterThanOrEqual(announced, 3)
    }
}
