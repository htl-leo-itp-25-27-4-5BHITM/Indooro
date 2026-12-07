import XCTest
import IndooroModels
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroNavigation

/// use-aisle-confidence-in-navigation groups 1 and 2: configuration, quality input and the position quality state machine.
final class NavigationQualityTests: XCTestCase {
    private func openGraph() -> IndoorGraph {
        IndoorGraphBuilder.fromLayout(gridWidth: 40, gridHeight: 30, elements: [])
    }

    private func quality(_ id: String = "trilateration", confidence: Float, spread: Float = 2) -> NavigationEstimateQuality {
        NavigationEstimateQuality(strategyID: id, confidence: confidence, spreadRadiusMeters: spread)
    }

    private func feed(
        _ core: inout NavigationSessionCore, _ q: NavigationEstimateQuality, at t: TimeInterval,
        point: SIMD2<Float> = SIMD2(5.5, 5.5)
    ) {
        core.tickUpdated(projected: point, confidence: q.confidence, at: t, trusted: true, quality: q, display: .live(point))
    }

    // MARK: Defaults (scenario "Defaults are testable")

    func testDefaultsAreTheDocumentedValues() {
        let c = NavigationQualityConfig.default
        XCTAssertEqual(c.trilateration, NavigationQualityThresholds(
            confidenceEnterDegraded: 0.35, confidenceExitDegraded: 0.55, spreadEnterDegraded: 5.0, spreadExitDegraded: 4.0))
        XCTAssertEqual(c.gridBayes, NavigationQualityThresholds(
            confidenceEnterDegraded: 0.50, confidenceExitDegraded: 0.70, spreadEnterDegraded: 4.0, spreadExitDegraded: 3.0))
        XCTAssertEqual(c.thresholds(for: "gridBayes"), c.gridBayes)
        XCTAssertEqual(c.thresholds(for: "trilateration"), c.trilateration)
        XCTAssertEqual(c.thresholds(for: "somethingNew"), c.trilateration, "unknown ids use the trilateration row")
        XCTAssertEqual(c.qualityHoldSeconds, 1.0)
        XCTAssertFalse(c.aislePosteriorEnabled)
        XCTAssertEqual(c.aisleSwitchEnterProbability, 0.6)
        XCTAssertEqual(c.aisleSwitchMargin, 0.2)
        XCTAssertEqual(c.aisleSwitchHoldSeconds, 2.0)
        XCTAssertEqual(c.aisleLostProbability, 0.15)
        XCTAssertEqual(c.offRouteAisleProbability, 0.25)
        XCTAssertEqual(c.routeAisleLookaheadMeters, 10.0)
        XCTAssertEqual(c.routeAisleSampleStepMeters, 1.0)
        XCTAssertEqual(c.awayMotionSeconds, 2.5)
        XCTAssertEqual(c.awayMotionMeters, 2.0)
        XCTAssertEqual(c.aisleLockEscapeSeconds, 5.0)
        XCTAssertEqual(c.aisleLockEscapeMeters, 2.0)
        XCTAssertEqual(c.haloMinRadiusMeters, 2.0)
        XCTAssertEqual(c.haloMaxRadiusMeters, 10.0)
        XCTAssertEqual(StabilizedNavigationConfig.default.quality, c)
    }

    // MARK: Quality input (scenarios "Trilateration spread", "Trilateration has no aisle posterior")

    func testTrilaterationSpreadFollowsTheProvisionalMapping() {
        let q = NavigationEstimateQuality.make(
            strategyID: "trilateration", confidence: 0.7, solverResidualMeters: 0.8, geometryScore: 0.5)
        XCTAssertEqual(q?.spreadRadiusMeters ?? 0, 4.6, accuracy: 0.01) // 1.5 + 1.6 + 1.5
        XCTAssertNil(q?.aislePosterior)
    }

    func testTrilaterationEstimateHasNoAislePosteriorEvenInALabelledAisle() {
        var estimate = PositionEstimate(
            t: 1, strategy: .trilateration, point: SIMD2(5, 5), confidence: 0.6,
            aisleID: "3", aisleProbability: 0.9, solverResidualMeters: 0.8, geometryScore: 0.5)
        estimate.aisleID = "3"
        let q = NavigationEstimateQuality.make(from: estimate)
        XCTAssertNotNil(q)
        XCTAssertNil(q?.aislePosterior, "the solver residual supplies spread only")
        XCTAssertEqual(q?.spreadRadiusMeters ?? 0, 4.6, accuracy: 0.01)
    }

    func testEstimateWithoutResidualGivesNoQualityAndGridBayesCopiesValues() {
        let none = PositionEstimate(t: 1, strategy: .trilateration, point: SIMD2(5, 5), confidence: 0.6)
        XCTAssertNil(NavigationEstimateQuality.make(from: none))
        let grid = PositionEstimate(
            t: 1, strategy: PositioningStrategyID(rawValue: "gridBayes"), point: SIMD2(5, 5), confidence: 0.8,
            spreadMeters: 3.7, aisleID: "4", aisleProbability: 0.65)
        let q = NavigationEstimateQuality.make(from: grid)
        XCTAssertEqual(q?.spreadRadiusMeters, 3.7)
        XCTAssertEqual(q?.confidence, 0.8)
        XCTAssertEqual(q?.aislePosterior, [AisleProbability(id: 4, probability: 0.65)])
    }

    // MARK: No quality input (scenario "No quality input")

    func testWithoutQualityInputTheOverloadIsTheExistingCodePath() {
        var old = NavigationSessionCore(graph: openGraph())
        var new = NavigationSessionCore(graph: openGraph())
        let stops = [NavigationStop(id: "A", title: "A", mapPoint: SIMD2(35.5, 5.5))]
        old.seedPosition(SIMD2(5.5, 5.5)); old.startTour(plan: stops)
        new.seedPosition(SIMD2(5.5, 5.5)); new.startTour(plan: stops)
        var rng = SplitMix64(seed: 11)
        var t: TimeInterval = 1000
        for i in 0..<400 {
            t += 0.35
            let drift: Float = i > 150 && i < 260 ? 6 : 0 // a sustained detour triggers one reroute
            let p = SIMD2<Float>(5.5 + Float(i) * 0.07, 5.5 + drift) + SIMD2(Float(rng.nextGaussian(sigma: 0.3)), Float(rng.nextGaussian(sigma: 0.3)))
            let confidence: Float = (i % 97) < 12 ? 0.2 : 0.8
            old.tickUpdated(projected: p, confidence: confidence, at: t)
            new.tickUpdated(projected: p, confidence: confidence, at: t, trusted: true, quality: nil, display: nil)
            XCTAssertEqual(old.isLowConfidence, new.isLowConfidence)
            XCTAssertEqual(old.statusMessage, new.statusMessage)
            XCTAssertEqual(old.rerouteCount, new.rerouteCount)
            XCTAssertEqual(old.routeProgress, new.routeProgress)
            XCTAssertEqual(old.activeStopID, new.activeStopID)
        }
        XCTAssertGreaterThan(old.rerouteCount, 0, "the walk must exercise the off-route rule")
        XCTAssertNil(new.haloRadiusMeters)
        XCTAssertNil(new.currentAisleID)
    }

    // MARK: State machine

    func testTrilaterationKeepsTheExistingThresholds() {
        var core = NavigationSessionCore(graph: openGraph())
        var states: [PositionQualityState] = []
        for (i, confidence) in [Float(0.60), 0.30, 0.45, 0.60, 0.60, 0.60].enumerated() {
            feed(&core, quality(confidence: confidence), at: Double(i) * 0.5)
            states.append(core.positionQuality)
        }
        XCTAssertEqual(states, [
            .tracking, .degraded(.lowConfidence), .degraded(.lowConfidence),
            .degraded(.lowConfidence), .degraded(.lowConfidence), .tracking,
        ])
        XCTAssertFalse(core.isLowConfidence)
        XCTAssertNil(core.statusMessage)
    }

    func testSpreadDegradesGridBayesAndRecoversAfterTheHoldTime() {
        var core = NavigationSessionCore(graph: openGraph())
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 2.5), at: 0)
        XCTAssertEqual(core.positionQuality, .tracking)
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 4.5), at: 0.5)
        XCTAssertEqual(core.positionQuality, .degraded(.wideSpread), "degraded at once")
        XCTAssertEqual(core.haloRadiusMeters ?? 0, 4.5, accuracy: 0.001)
        // Between the thresholds (3.5 m) the state stays degraded however long it lasts.
        for i in 0..<6 { feed(&core, quality("gridBayes", confidence: 0.8, spread: 3.5), at: 1.0 + Double(i) * 0.5) }
        XCTAssertEqual(core.positionQuality, .degraded(.wideSpread))
        // Exit rule held for less than 1.0 s, then interrupted: no recovery.
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 2.5), at: 4.0)
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 3.5), at: 4.5)
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 2.5), at: 5.0)
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 2.5), at: 5.5)
        XCTAssertEqual(core.positionQuality, .degraded(.wideSpread))
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 2.5), at: 6.0)
        XCTAssertEqual(core.positionQuality, .tracking)
        XCTAssertNil(core.haloRadiusMeters)
    }

    func testHaloRadiusIsClamped() {
        var core = NavigationSessionCore(graph: openGraph())
        feed(&core, quality(confidence: 0.2, spread: 0.5), at: 0)
        XCTAssertEqual(core.haloRadiusMeters, 2.0)
        feed(&core, quality(confidence: 0.2, spread: 25), at: 0.5)
        XCTAssertEqual(core.haloRadiusMeters, 10.0)
    }

    func testFirstEstimateAfterUnknownNeedsNoDwell() {
        var core = NavigationSessionCore(graph: openGraph())
        core.tickUpdated(projected: nil, confidence: 0, at: 0, trusted: false, quality: nil, display: .unknown)
        XCTAssertEqual(core.positionQuality, .unknown)
        feed(&core, quality(confidence: 0.9, spread: 1.5), at: 0.35)
        XCTAssertEqual(core.positionQuality, .tracking)
        core.tickUpdated(projected: nil, confidence: 0, at: 1, trusted: false, quality: nil, display: .unknown)
        feed(&core, quality(confidence: 0.45, spread: 1.5), at: 1.35)
        XCTAssertEqual(core.positionQuality, .degraded(.lowConfidence), "below exit on entry")
    }

    func testUnknownPositionClearsEvidenceAndHalo() {
        var core = NavigationSessionCore(graph: openGraph())
        core.seedPosition(SIMD2(5.5, 5.5))
        core.startTour(plan: [NavigationStop(id: "A", title: "A", mapPoint: SIMD2(35.5, 5.5))])
        feed(&core, quality(confidence: 0.9), at: 0, point: SIMD2(10.5, 5.5))
        feed(&core, quality(confidence: 0.9), at: 0.5, point: SIMD2(10.5, 12.5))
        XCTAssertNotNil(core.offRouteSince, "evidence is collected while tracking")
        core.tickUpdated(projected: nil, confidence: 0, at: 1.0, trusted: false, quality: nil, display: .unknown)
        XCTAssertEqual(core.positionQuality, .unknown)
        XCTAssertNil(core.offRouteSince)
        XCTAssertNil(core.haloRadiusMeters)
        XCTAssertTrue(core.isLowConfidence)
        XCTAssertEqual(core.statusMessage, NavigationSessionCore.positionUnknownMessage)
        XCTAssertEqual(core.rerouteCount, 0)
    }

    func testManualPositionGivesTrackingWithoutHaloUntilAConfidentEstimate() {
        var core = NavigationSessionCore(graph: openGraph())
        feed(&core, quality(confidence: 0.2, spread: 6), at: 0)
        XCTAssertEqual(core.positionQuality, .degraded(.lowConfidence))
        core.manualCalibration(at: SIMD2(8.5, 8.5))
        XCTAssertEqual(core.positionQuality, .tracking)
        XCTAssertNil(core.haloRadiusMeters)
        XCTAssertFalse(core.isLowConfidence)
        XCTAssertNil(core.statusMessage)
        // A weak estimate does not take the manual position away ...
        feed(&core, quality(confidence: 0.3, spread: 6), at: 0.5)
        XCTAssertEqual(core.positionQuality, .tracking)
        XCTAssertNil(core.haloRadiusMeters)
        // ... the first estimate that satisfies the exit rule replaces it, and the normal rules apply again.
        feed(&core, quality(confidence: 0.9, spread: 2), at: 1.0)
        feed(&core, quality(confidence: 0.2, spread: 2), at: 1.5)
        XCTAssertEqual(core.positionQuality, .degraded(.lowConfidence))
    }

    func testManualPositionBeatsUnknown() {
        var core = NavigationSessionCore(graph: openGraph())
        core.tickUpdated(projected: nil, confidence: 0, at: 0, trusted: false, quality: nil, display: .unknown)
        core.manualCalibration(at: SIMD2(8.5, 8.5))
        core.tickUpdated(projected: nil, confidence: 0, at: 0.35, trusted: false, quality: nil, display: .unknown)
        XCTAssertEqual(core.positionQuality, .tracking)
        XCTAssertNil(core.statusMessage)
    }

    func testStatusMessagesFollowTheCauseAndClearOnExit() {
        var core = NavigationSessionCore(graph: openGraph())
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 1.5), at: 0)
        XCTAssertNil(core.statusMessage)
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 4.5), at: 0.5)
        XCTAssertEqual(core.statusMessage, "Position ungenau")
        XCTAssertTrue(core.isLowConfidence)
        feed(&core, quality("gridBayes", confidence: 0.3, spread: 4.5), at: 1.0)
        XCTAssertEqual(core.statusMessage, "Signal schwach - Kalibrierung empfohlen")
        core.tickUpdated(projected: nil, confidence: 0, at: 1.5, trusted: false, quality: nil, display: .unknown)
        XCTAssertEqual(core.statusMessage, NavigationSessionCore.positionUnknownMessage)
        feed(&core, quality("gridBayes", confidence: 0.9, spread: 1.5), at: 2.0)
        XCTAssertNil(core.statusMessage, "leaving the degraded state clears the message")
        XCTAssertFalse(core.isLowConfidence)
    }

    func testOffRouteDuringWeakSignalGivesNoRerouteWithQualityInput() {
        var core = NavigationSessionCore(graph: openGraph())
        core.seedPosition(SIMD2(5.5, 5.5))
        core.startTour(plan: [NavigationStop(id: "A", title: "A", mapPoint: SIMD2(35.5, 5.5))])
        for i in 0..<30 {
            feed(&core, quality(confidence: 0.2, spread: 6), at: Double(i) * 0.35, point: SIMD2(12.5, 12.5))
        }
        XCTAssertEqual(core.rerouteCount, 0)
        XCTAssertNotNil(core.activeRoute)
    }

    func testWideSpreadAloneDegradesGridBayes() {
        var core = NavigationSessionCore(graph: openGraph())
        feed(&core, quality("gridBayes", confidence: 0.8, spread: 4.5), at: 0)
        XCTAssertEqual(core.positionQuality, .degraded(.wideSpread))
        XCTAssertEqual(core.statusMessage, "Position ungenau")
    }
}
