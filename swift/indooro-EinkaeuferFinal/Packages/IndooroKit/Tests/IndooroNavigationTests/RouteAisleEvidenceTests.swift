import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// use-aisle-confidence-in-navigation group 4: aisle evidence for off-route, driven through the session core with a
/// synthetic aisle lookup (the lookup is injected; the real one is `SpatialAisles`, see `SpatialAisleVectorTests`).
final class RouteAisleEvidenceTests: XCTestCase {
    /// Horizontal route along y = 5.5 from x = 5.5 to x = 35.5 on an open 40 x 30 grid.
    /// Aisle bands: y < 11 -> 3 (the route's aisle), 11 <= y < 20 -> 5, y >= 20 -> 0 (open); x in 20..<23 -> 0 (cross-aisle).
    private let lookup: NavigationAisleLookup = { point in
        if point.x >= 20, point.x < 23 { return 0 }
        if point.y < 11 { return 3 }
        if point.y < 20 { return 5 }
        return 0
    }

    private func config(enabled: Bool = true) -> NavigationQualityConfig {
        var c = NavigationQualityConfig.default
        c.aislePosteriorEnabled = enabled
        return c
    }

    private func makeCore(enabled: Bool = true, lookup: NavigationAisleLookup? = nil) -> NavigationSessionCore {
        var core = NavigationSessionCore(
            graph: IndoorGraphBuilder.fromLayout(gridWidth: 40, gridHeight: 30, elements: []),
            qualityConfig: config(enabled: enabled),
            aisleLookup: lookup ?? self.lookup
        )
        core.seedPosition(SIMD2(5.5, 5.5))
        core.startTour(plan: [NavigationStop(id: "A", title: "A", mapPoint: SIMD2(35.5, 5.5))])
        return core
    }

    private func tick(
        _ core: inout NavigationSessionCore, at t: TimeInterval, _ point: SIMD2<Float>,
        posterior: [AisleProbability]?, strategy: String = "gridBayes", confidence: Float = 0.9, spread: Float = 1.5
    ) {
        let q = NavigationEstimateQuality(strategyID: strategy, confidence: confidence, spreadRadiusMeters: spread, aislePosterior: posterior)
        core.tickUpdated(projected: point, confidence: confidence, at: t, trusted: true, quality: q, display: .live(point))
    }

    private func p(_ pairs: (Int, Float)...) -> [AisleProbability] {
        pairs.map { AisleProbability(id: $0.0, probability: $0.1) }
    }

    func testLateralNoiseInsideTheRouteAisleGivesNoRerouteInTenSeconds() {
        var core = makeCore()
        // 4.5 m from the route (y = 10.0, still aisle 3), posterior says aisle 3 at 0.8.
        for i in 0...20 {
            tick(&core, at: Double(i) * 0.5, SIMD2(12.5, 10.0), posterior: p((3, 0.8), (5, 0.1)))
        }
        XCTAssertEqual(core.currentAisleID, 3)
        XCTAssertEqual(core.rerouteCount, 0)
        XCTAssertNil(core.offRouteSince)
    }

    func testWrongAisleWithAPosteriorSwitchesAtTwoSecondsAndReroutesAtFourAndAHalf() {
        var core = makeCore()
        // Establish aisle 3 on the route first, then the customer is in aisle 5, 6 m from the route.
        tick(&core, at: -1, SIMD2(8.5, 5.5), posterior: p((3, 0.9)))
        XCTAssertEqual(core.currentAisleID, 3)
        var rerouteAt: TimeInterval?
        var switchAt: TimeInterval?
        for i in 0...12 {
            let t = Double(i) * 0.5
            tick(&core, at: t, SIMD2(12.5, 11.5), posterior: p((5, 0.9), (3, 0.05)))
            if core.currentAisleID == 5, switchAt == nil { switchAt = t }
            if core.rerouteCount > 0, rerouteAt == nil { rerouteAt = t }
        }
        XCTAssertEqual(switchAt, 2.0)
        XCTAssertEqual(rerouteAt, 4.5)
        XCTAssertEqual(core.rerouteCount, 1)
        XCTAssertEqual(core.activeStopID, "A")
        XCTAssertEqual(core.aisleSwitchCount, 1)
    }

    func testFlagOffAppliesTheDistanceAndHoldRuleOnly() {
        var core = makeCore(enabled: false)
        for i in 0...10 {
            tick(&core, at: Double(i) * 0.5, SIMD2(12.5, 10.0), posterior: p((3, 0.8)))
        }
        XCTAssertNil(core.currentAisleID, "no aisle claim with the flag off")
        XCTAssertEqual(core.rerouteCount, 1, "plain distance and hold rule: 4.5 m for 2.5 s reroutes")
    }

    func testTrilaterationHasNoPosteriorSoAisleBehaviourIsDisabled() {
        var core = makeCore()
        for i in 0...10 {
            tick(&core, at: Double(i) * 0.5, SIMD2(12.5, 11.5), posterior: nil, strategy: "trilateration", spread: 2)
        }
        XCTAssertNil(core.currentAisleID)
        XCTAssertEqual(core.rerouteCount, 1)
    }

    func testRouteThroughOpenAreaAllowsRerouteAfterTheHoldTime() {
        // Everything is open area: the route aisle set is empty, so the aisle condition holds.
        var core = makeCore(lookup: { _ in 0 })
        for i in 0...8 {
            tick(&core, at: Double(i) * 0.5, SIMD2(12.5, 11.0), posterior: p((5, 0.9)))
        }
        XCTAssertEqual(core.rerouteCount, 1)
    }

    func testMassInsideTheRouteAisleVetoesTheReroute() {
        // The route (y = 5.5, x 5.5...15.5 ahead) runs through aisles {3, 4}; the customer is in aisle 5,
        // but aisle 4 keeps 0.3 of the posterior mass (offRouteAisleProbability is 0.25).
        var core = makeCore(lookup: { point in point.y < 11 ? (point.x < 10 ? 3 : 4) : 5 })
        XCTAssertEqual(core.routeAisleSet(), [3, 4])
        tick(&core, at: -1, SIMD2(8.5, 12.0), posterior: p((5, 0.9)))
        for i in 0...10 {
            tick(&core, at: Double(i) * 0.5, SIMD2(8.5, 12.0), posterior: p((5, 0.7), (4, 0.3)))
        }
        XCTAssertEqual(core.currentAisleID, 5)
        XCTAssertEqual(core.rerouteCount, 0)
    }

    func testNoCurrentAisleInALabelledCellVetoes() {
        var core = makeCore()
        // Posterior never reaches the enter probability: no current aisle although the cell is labelled.
        for i in 0...10 {
            tick(&core, at: Double(i) * 0.5, SIMD2(12.5, 11.5), posterior: p((5, 0.4), (3, 0.3)))
        }
        XCTAssertNil(core.currentAisleID)
        XCTAssertEqual(core.rerouteCount, 0)
    }

    func testDegradedStateSuspendsEvidenceAndFreezesTheTracker() {
        var core = makeCore()
        tick(&core, at: -1, SIMD2(8.5, 5.5), posterior: p((3, 0.9)))
        for i in 0...20 {
            tick(&core, at: Double(i) * 0.5, SIMD2(12.5, 11.5), posterior: p((5, 0.9)), confidence: 0.2, spread: 6)
        }
        XCTAssertEqual(core.currentAisleID, 3, "degraded freezes the tracker")
        XCTAssertEqual(core.rerouteCount, 0, "off-route during weak signal gives no reroute")
    }

    func testCrossAisleClearsTheAisleAndTheDistanceRuleApplies() {
        var core = makeCore()
        tick(&core, at: -1, SIMD2(8.5, 5.5), posterior: p((3, 0.9)))
        XCTAssertEqual(core.currentAisleID, 3)
        // Projected point in the unlabelled cross-aisle (x in 20..<23), 6 m from the route.
        var rerouteAt: TimeInterval?
        for i in 0...8 {
            let t = Double(i) * 0.5
            tick(&core, at: t, SIMD2(21.5, 11.5), posterior: p((3, 0.9)))
            if i == 0 { XCTAssertNil(core.currentAisleID) }
            if core.rerouteCount > 0, rerouteAt == nil { rerouteAt = t }
        }
        XCTAssertEqual(rerouteAt, 2.5)
    }

    func testWalkingAwayInTheCorrectAisleDoesNotVetoTheReroute() {
        var core = makeCore()
        // Walk along the route aisle to x = 20 (route progress), then back west while 4.5 m off the route
        // (still aisle 3): the remaining distance grows by more than 2 m over 2.5 s.
        tick(&core, at: -1, SIMD2(8.5, 5.5), posterior: p((3, 0.9)))
        var t: TimeInterval = 0
        for x in stride(from: Float(15.5), through: 19.0, by: 0.5) {
            tick(&core, at: t, SIMD2(x, 5.5), posterior: p((3, 0.9)))
            t += 0.5
        }
        var rerouted = false
        var x: Float = 19.0
        for _ in 0..<16 {
            x -= 0.9
            tick(&core, at: t, SIMD2(x, 10.0), posterior: p((3, 0.9)))
            t += 0.5
            if core.rerouteCount > 0 { rerouted = true; break }
        }
        XCTAssertEqual(core.currentAisleID, 3)
        XCTAssertTrue(rerouted, "walking away from the stop bypasses the aisle condition")
        XCTAssertEqual(core.activeStopID, "A")
    }

    func testConfidentWrongAisleLockIsClearedAfterSustainedMotionInAnotherAisle() {
        var core = makeCore()
        tick(&core, at: -1, SIMD2(8.5, 5.5), posterior: p((3, 0.95)))
        // The posterior insists on aisle 3 (route aisle) but the projection moves through aisle 5, 6 m off the route.
        var rerouteAt: TimeInterval?
        for i in 0...24 {
            let t = Double(i) * 0.5
            tick(&core, at: t, SIMD2(8.5 + Float(i) * 0.3, 11.5), posterior: p((3, 0.95)))
            if core.rerouteCount > 0, rerouteAt == nil { rerouteAt = t }
        }
        let at = try? XCTUnwrap(rerouteAt)
        XCTAssertNotNil(at, "bounded escape: the lock is cleared and the distance and hold rule reroutes")
        XCTAssertGreaterThanOrEqual(at ?? 0, 5.0)
        XCTAssertEqual(core.activeStopID, "A")
    }
}
