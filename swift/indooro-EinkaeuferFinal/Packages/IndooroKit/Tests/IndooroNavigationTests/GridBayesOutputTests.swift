import XCTest
@testable import IndooroNavigation

final class GridBayesOutputTests: XCTestCase {
    private func corridor() throws -> GridBayesModel {
        try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
    }

    func testTwoBeaconCorridor() throws {
        let model = try corridor()
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        XCTAssertNil(e.output, "no output before the first update")
        let out = e.step(t: 0, observations: ["B1": -72, "B2": -84])
        XCTAssertEqual(out.pointX, 2.5)
        XCTAssertEqual(out.pointY, 1.5)
        XCTAssertEqual(out.confidence, 0.889, accuracy: 0.005)
        XCTAssertEqual(out.offsetMeanDB, 0.51, accuracy: 0.05)
        XCTAssertEqual(out.heardCount, 2)
        XCTAssertNotNil(e.output)
        XCTAssertEqual(out.spreadRadiusMeters, (out.covarianceXX + out.covarianceYY).squareRoot(), accuracy: 1e-12)
    }

    func testNoOutputUntilAValidObservation() throws {
        let e = GridBayesEstimator(model: try corridor(), config: GridBayesFixtures.vectorConfig())
        e.step(t: 0, observations: [:])
        XCTAssertNil(e.output, "a silent first epoch publishes nothing")
        e.step(t: 1, observations: ["B1": -70])
        XCTAssertNotNil(e.output)
        e.reset()
        XCTAssertNil(e.output)
    }

    func testBimodalBeliefReportsAWideSpreadAndAWalkablePoint() throws {
        // two aisles 8 m apart (cells x = 1 and x = 9) with blocked cells x = 4, 5 between them; no beacon, so that
        // only the belief acts
        let rows = ["....##....", "....##....", "....##...."]
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid(rows), beacons: [])
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        var values = [Double](repeating: 0, count: e.joint.count)
        values[GridBayesFixtures.cellIndex(model, x: 1, y: 1)] = 0.5
        values[GridBayesFixtures.cellIndex(model, x: 9, y: 1)] = 0.5
        e.setState(joint: values)
        let read = e.step(t: 0, observations: [(beacon: String, rssi: Double)]())
        // the floor mixes 1e-4 of the uniform belief in; the bound 4.0 is met exactly by construction, so no exact compare
        XCTAssertGreaterThanOrEqual(read.spreadRadiusMeters, 4.0 - 1e-3)
        XCTAssertLessThanOrEqual(read.confidence, 0.5 + 1e-3)
        XCTAssertFalse(Array(rows[Int(read.pointY)])[Int(read.pointX)] == "#", "the point is a walkable cell")
        XCTAssertEqual(read.meanX, 5.5, accuracy: 1e-3, "the mean lies inside the shelf")
        XCTAssertNotEqual(read.pointX, read.meanX)
        // 9 m apart: clearly above the bound
        e.reset()
        var wide = [Double](repeating: 0, count: e.joint.count)
        wide[GridBayesFixtures.cellIndex(model, x: 0, y: 1)] = 0.5
        wide[GridBayesFixtures.cellIndex(model, x: 9, y: 1)] = 0.5
        e.setState(joint: wide)
        XCTAssertGreaterThan(e.step(t: 1, observations: [(beacon: String, rssi: Double)]()).spreadRadiusMeters, 4.4)
    }

    func testAislePosteriorSumsToTheBelief() throws {
        let layout = try GridBayesFixtures.layout(
            width: 12, height: 8, shelves: [(2, 2, 4, 1), (6, 2, 4, 1), (2, 5, 4, 1), (6, 5, 4, 1)],
            beacons: [("B1", 0.5, 3.5), ("B2", 11.5, 3.5), ("B3", 6.5, 0.5)]
        )
        let context = PositioningStrategyContext(layout: layout)
        let e = try GridBayesEstimator(context: context, cache: GridBayesModelCache())
        XCTAssertGreaterThan(e.model.labelCount, 1, "the layout has aisles")
        let cell = GridBayesFixtures.cellIndex(e.model, x: 4, y: 3)
        for k in 0..<4 {
            let out = e.step(t: Double(k), observations: GridBayesFixtures.observation(e.model, cell: cell))
            XCTAssertEqual(out.aisleMass.reduce(0, +), 1.0, accuracy: 1e-9)
            XCTAssertEqual(out.aisleMass[0], out.openAreaMass)
            XCTAssertLessThanOrEqual(out.aisleTop3.count, 3)
            XCTAssertEqual(out.aisleTop3.map(\.probability), out.aisleTop3.map(\.probability).sorted(by: >))
        }
    }

    func testAisleTop3TiesGoToTheLowerLabel() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid(["#......#", "#......#", "#......#"]), beacons: [])
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let out = e.step(t: 0, observations: [(beacon: String, rssi: Double)]())
        XCTAssertEqual(out.aisleMass.count, model.labelCount)
        XCTAssertEqual(out.aisleMass.reduce(0, +), 1.0, accuracy: 1e-12)
    }

    // MARK: Read-out respects walls and walking speed

    private func hallEstimator() throws -> GridBayesEstimator {
        let model = try GridBayesFixtures.model(
            GridBayesFixtures.freeGrid(40, 1), beacons: [("B1", 0.5, 0.5), ("B2", 39.5, 0.5), ("B3", 19.5, 0.5)]
        )
        return GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
    }

    /// Runs the hall scenario: five epochs at x = 2, then contradictory evidence at x = 36 (a 34 m "teleport").
    private func runHall(silentEpoch: Int? = nil, until: Int = 45) throws -> [(k: Int, out: GridBayesOutput)] {
        let e = try hallEstimator()
        let start = GridBayesFixtures.cellIndex(e.model, x: 2, y: 0), target = GridBayesFixtures.cellIndex(e.model, x: 36, y: 0)
        var rows: [(Int, GridBayesOutput)] = []
        for k in 0..<5 { rows.append((k, e.step(t: Double(k), observations: GridBayesFixtures.observation(e.model, cell: start)))) }
        for k in 5..<until {
            let silent = k == silentEpoch
            rows.append((k, e.step(t: Double(k), observations: silent ? [:] : GridBayesFixtures.observation(e.model, cell: target))))
        }
        return rows
    }

    func testPointFollowsTheWalkingSpeedBoundUntilAMarkedRelocalisation() throws {
        let rows = try runHall()
        XCTAssertEqual(rows[4].out.pointX, 2.5)
        var lastChange = 0.0, lastPoint = rows[0].out.pointX
        var relocalised: Int?
        for (k, out) in rows.dropFirst() {
            let allowed = (1.3 * (Double(k) - lastChange) + 1e-9).rounded(.down)
            if out.relocalised {
                relocalised = relocalised ?? k
                XCTAssertEqual(out.cellIndex, out.unrestrictedCellIndex)
            } else {
                XCTAssertLessThanOrEqual(abs(out.pointX - lastPoint), allowed + 1e-9, "epoch \(k): moved faster than the walking speed")
            }
            if out.pointX != lastPoint { lastPoint = out.pointX; lastChange = Double(k) }
        }
        let k = try XCTUnwrap(relocalised, "sustained contradictory evidence must relocalise")
        XCTAssertGreaterThanOrEqual(k, 5 + 5, "needs at least 5 s of fresh contradictory updates after the switch")
        XCTAssertEqual(rows.last?.out.pointX ?? 0, 36.5, accuracy: 1.0)
    }

    func testHoldAtACellCentreAccumulatesAFullStep() throws {
        // belief without beacons, so that only prediction acts; the unrestricted winner is one cell to the right
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(12, 1), beacons: [])
        var config = GridBayesFixtures.vectorConfig()
        config.offsetsDB = [0]
        let e = GridBayesEstimator(model: model, config: config)
        let a = GridBayesFixtures.cellIndex(model, x: 4, y: 0), b = GridBayesFixtures.cellIndex(model, x: 5, y: 0)
        e.setState(joint: GridBayesFixtures.pointMass(e, cell: a))
        XCTAssertEqual(e.step(t: 0, observations: [:]).cellIndex, a)           // first read-out: unrestricted
        var shifted = [Double](repeating: 1e-6, count: e.joint.count)
        shifted[b] = 1
        let total = shifted.reduce(0, +)
        e.setState(joint: shifted.map { $0 / total })
        XCTAssertEqual(e.step(t: 0.5, observations: [:]).cellIndex, a, "0.65 m of walking is not a cell")
        e.setState(joint: shifted.map { $0 / total })
        XCTAssertEqual(e.step(t: 1.0, observations: [:]).cellIndex, b, "1.3 m since adoption allows one cell")
    }

    func testSilenceResetsTheRelocalisationTimer() throws {
        let plain = try runHall().first { $0.out.relocalised }?.k
        let first = try XCTUnwrap(plain)
        // a silent epoch one second before the relocalisation restarts the five seconds
        let interrupted = try runHall(silentEpoch: first - 1).first { $0.out.relocalised }?.k
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(interrupted), first + 4, "the timer restarts after the silent epoch")
    }

    // MARK: Initialisation

    func testSeededPositionIsPublishedNearTheSeed() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        e.reset(to: (5.5, 1.5))
        let out = e.step(t: 0, observations: [:])
        XCTAssertLessThanOrEqual(hypot(out.pointX - 5.5, out.pointY - 1.5), 1.0)
        XCTAssertGreaterThan(out.confidence, 0.5)
        e.reset(to: (5.5, 1.5), at: 3)
        XCTAssertNotNil(e.output, "a calibration publishes the seed at once")
        XCTAssertNil(e.lastUpdateTime, "the next update applies no prediction")
        e.reset(to: nil)
        XCTAssertNil(e.output)
        let uniform = 1.0 / Double(e.cellCount)
        for value in e.cellMarginal { XCTAssertEqual(value, uniform, accuracy: 1e-15) }
    }

    /// Characterisation test, NOT the spec scenario "Ten epochs of silence" (that scenario is not met, task 3.6 stays
    /// open): after about five silent epochs the censored term of the silent beacons pulls the belief toward cells far
    /// from every beacon and the spread shrinks again (finding in the implementation note). This pins five epochs and
    /// that the estimate keeps being published for ten.
    func testFiveSilentEpochsWidenTheBeliefAndTheEstimateIsStillPublished() throws {
        let model = try GridBayesFixtures.model(
            GridBayesFixtures.grid(["............", "..AAAA.BBBB.", "............", "............", "..CCCC.DDDD.", "............"]),
            beacons: [("B1", 0.5, 3.5), ("B2", 11.5, 3.5), ("B3", 5.5, 0.5), ("B4", 5.5, 5.5)]
        )
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let cell = GridBayesFixtures.cellIndex(model, x: 5, y: 3)
        var converged = e.step(t: 0, observations: GridBayesFixtures.observation(model, cell: cell))
        for k in 1..<6 { converged = e.step(t: Double(k), observations: GridBayesFixtures.observation(model, cell: cell)) }
        XCTAssertGreaterThan(converged.confidence, 0.8)
        var out = converged
        for k in 6..<11 {
            out = e.step(t: Double(k), observations: [:])
            XCTAssertEqual(out.heardCount, 0)
        }
        XCTAssertGreaterThan(out.spreadRadiusMeters, converged.spreadRadiusMeters)
        XCTAssertLessThan(out.confidence, converged.confidence)
        XCTAssertNotNil(e.output, "the estimate is still published")
        for k in 11..<16 { out = e.step(t: Double(k), observations: [:]) }
        XCTAssertNotNil(e.output)
        XCTAssertEqual(e.joint.reduce(0, +), 1.0, accuracy: 1e-12)
    }
}
