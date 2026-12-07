import XCTest
@testable import IndooroNavigation

final class GridBayesSchedulerTests: XCTestCase {
    private func estimator() throws -> GridBayesEstimator {
        let layout = try GridBayesFixtures.layout(
            width: 10, height: 3, shelves: [], beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5), ("B3", 5.5, 0.5)]
        )
        return try GridBayesEstimator(context: PositioningStrategyContext(layout: layout), cache: GridBayesModelCache())
    }

    private func feed(_ e: GridBayesEstimator, at t: TimeInterval, cell x: Int = 3) {
        let obs = GridBayesFixtures.observation(e.model, cell: GridBayesFixtures.cellIndex(e.model, x: x, y: 1))
        for (name, rssi) in obs.sorted(by: { $0.key < $1.key }) {
            e.observe(BeaconObservation(t: t, beacon: name, source: .rssi, rssi: Int(rssi.rounded())))
        }
    }

    func testFirstUpdateWaitsForAnEpochWithAValidObservation() throws {
        let e = try estimator()
        XCTAssertNil(e.estimate(at: 0.35).point)
        XCTAssertNil(e.lastUpdateTime)
        e.observe(BeaconObservation(t: 0.5, beacon: "B1", source: .rssi, rssi: 0))      // invalid
        e.observe(BeaconObservation(t: 0.5, beacon: "GHOST", source: .rssi, rssi: -60)) // unknown
        XCTAssertNil(e.estimate(at: 0.7).point)
        XCTAssertNil(e.lastUpdateTime)
        XCTAssertGreaterThanOrEqual(e.droppedObservations, 1)
        feed(e, at: 0.9)
        let first = e.estimate(at: 1.05)
        XCTAssertNotNil(first.point)
        XCTAssertEqual(e.lastUpdateTime, 1.05)
        XCTAssertEqual(first.strategy, .gridBayes)
        XCTAssertEqual(first.beaconsUsed, 3)
        XCTAssertNotNil(first.spreadMeters)
    }

    func testTicksBetweenEpochsReturnThePreviousOutput() throws {
        let e = try estimator()
        feed(e, at: 0)
        let first = e.estimate(at: 0.0)
        XCTAssertNotNil(first.point)
        feed(e, at: 0.3, cell: 7)
        let t1 = e.estimate(at: 0.35), t2 = e.estimate(at: 0.70)
        XCTAssertEqual(e.lastUpdateTime, 0.0, "no Bayes step before one epoch has passed")
        XCTAssertEqual(t1.point, first.point)
        XCTAssertEqual(t2.point, first.point)
        XCTAssertEqual(t2.confidence, first.confidence)
        XCTAssertEqual(t2.t, 0.70)
        let t3 = e.estimate(at: 1.05)
        XCTAssertEqual(e.lastUpdateTime, 1.05, "the third tick runs the step")
        XCTAssertNotEqual(t3.point, nil)
    }

    func testSilentEpochsStillUpdate() throws {
        let e = try estimator()
        feed(e, at: 0)
        let converged = e.estimate(at: 0)
        for k in 1...4 { _ = e.estimate(at: Double(k) * 1.05) }
        XCTAssertEqual(e.lastUpdateTime ?? 0, 4.2, accuracy: 1e-9)
        let silent = e.estimate(at: 4.2)
        XCTAssertNotNil(silent.point)
        XCTAssertGreaterThan(silent.spreadMeters ?? 0, converged.spreadMeters ?? 0)
        XCTAssertEqual(silent.beaconsUsed, 0)
        guard case .lastKnown(_, let age)? = silent.display else { return XCTFail("silent epoch inside the hold time is lastKnown, got \(String(describing: silent.display))") }
        XCTAssertEqual(age, 4.2, accuracy: 1e-9)
        XCTAssertTrue(silent.wasHeld)
        let gone = e.estimate(at: 8.4)
        XCTAssertEqual(gone.display, PositionDisplay.unknown, "after positionHoldSeconds the display state is unknown")
        XCTAssertNotNil(gone.point, "the filter itself continues")
    }

    func testCalibrateReturnsAWalkablePointAndPublishesIt() throws {
        let e = try estimator()
        let effective = e.calibrate(to: SIMD2<Float>(6.2, 1.9), at: 5)
        XCTAssertEqual(effective.x, 6.5, accuracy: 1.0)
        XCTAssertNotNil(e.estimate(at: 5).point)
        e.reset()
        XCTAssertNil(e.estimate(at: 6).point)
    }

    func testReconfigureRestartsOnTheNewModel() throws {
        let e = try estimator()
        feed(e, at: 0)
        XCTAssertNotNil(e.estimate(at: 0).point)
        let other = try GridBayesFixtures.layout(width: 6, height: 3, shelves: [], beacons: [("B1", 0.5, 0.5), ("B2", 5.5, 2.5)])
        e.reconfigure(PositioningStrategyContext(layout: other))
        XCTAssertEqual(e.cellCount, 18)
        XCTAssertNil(e.estimate(at: 1).point)
        let broken = try GridBayesFixtures.layout(width: 6, height: 3, shelves: [], beacons: [])
        e.reconfigure(PositioningStrategyContext(layout: broken))
        XCTAssertEqual(e.cellCount, 18, "an unbuildable context keeps the previous model")
    }

    func testMotionObservationsAreAcceptedAndIgnored() throws {
        let a = try estimator(), b = try estimator()
        feed(a, at: 0); feed(b, at: 0)
        b.observe(.steps(cumulative: 12, t: 0.2))
        b.observe(.heading(degrees: 90, accuracy: 5, t: 0.2))
        XCTAssertEqual(a.estimate(at: 0).point, b.estimate(at: 0).point)
        XCTAssertEqual(a.estimate(at: 1.1).confidence, b.estimate(at: 1.1).confidence)
        XCTAssertTrue(a.beaconReadings(at: 0).isEmpty)
    }
}
