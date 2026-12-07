import XCTest
@testable import IndooroNavigation

final class GridBayesLikelihoodTests: XCTestCase {
    func testCloserCellWinsWithTheGaussianRatio() throws {
        // beacon at the centre of cell (0, 0); cell (1, 0) is 1 m away (mu = -65), cell (10, 0) is 10 m away (mu = -88)
        var config = GridBayesConfig()
        config.offsetsDB = [0]
        config.floorProbability = 0
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(12, 1), beacons: [("B", 0.5, 0.5)])
        let e = GridBayesEstimator(model: model, config: config)
        e.step(t: 0, observations: ["B": -65])
        let b = e.cellMarginal
        let near = b[GridBayesFixtures.cellIndex(model, x: 1, y: 0)], far = b[GridBayesFixtures.cellIndex(model, x: 10, y: 0)]
        XCTAssertEqual(near / far, 220.96, accuracy: 220.96 * 0.001)
        XCTAssertEqual(near / far, exp(23.0 * 23.0 / (2 * 49)), accuracy: 1e-9)
    }

    func testSilentBeaconFavoursFarCellsByTheCensoredTerm() throws {
        var config = GridBayesConfig()
        config.offsetsDB = [0]
        config.floorProbability = 0
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(12, 1), beacons: [("B", 0.5, 0.5)])
        let e = GridBayesEstimator(model: model, config: config)
        e.step(t: 0, observations: [(beacon: String, rssi: Double)]())
        let b = e.cellMarginal
        let near = GridBayesFixtures.cellIndex(model, x: 2, y: 0), far = GridBayesFixtures.cellIndex(model, x: 11, y: 0)
        let expected = GridBayesMath.logPhi((-95 - model.mu[far]) / 6) - GridBayesMath.logPhi((-95 - model.mu[near]) / 6)
        XCTAssertEqual(log(b[far] / b[near]), expected, accuracy: 1e-9)
        XCTAssertGreaterThan(b[far], b[near])
    }

    func testCommonOffsetIsIdentified() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let cell = GridBayesFixtures.cellIndex(model, x: 2, y: 1)
        let out = e.step(t: 0, observations: GridBayesFixtures.observation(model, cell: cell, offset: 9))
        XCTAssertEqual(out.cellIndex, cell)
        XCTAssertGreaterThan(out.offsetMeanDB, 6)
        XCTAssertLessThan(out.offsetMeanDB, 9)
        XCTAssertEqual(out.offsetMeanDB, 7.38, accuracy: 0.01, "prototype run: 7.38 dB")
    }

    func testInvalidValuesAreDroppedAndCounted() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
        let a = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let b = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        a.step(t: 0, observations: [(beacon: "B1", rssi: 0), (beacon: "B1", rssi: 127), (beacon: "B1", rssi: .nan), (beacon: "B1", rssi: -140)])
        b.step(t: 0, observations: [(beacon: String, rssi: Double)]())
        XCTAssertEqual(a.droppedObservations, 4)
        XCTAssertEqual(a.joint, b.joint, "dropped values must not change the belief")
        XCTAssertEqual(b.droppedObservations, 0)
    }

    func testUnknownBeaconIsIgnored() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
        let a = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let b = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let cell = GridBayesFixtures.cellIndex(model, x: 3, y: 1)
        var observations = GridBayesFixtures.observation(model, cell: cell)
        b.step(t: 0, observations: observations)
        observations["GHOST"] = -50
        a.step(t: 0, observations: observations)
        XCTAssertEqual(a.joint, b.joint)
        XCTAssertEqual(a.droppedObservations, 0)
    }

    func testSeveralValuesOfOneBeaconAreAveragedInDecibels() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
        let a = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let b = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        a.step(t: 0, observations: [(beacon: "B1", rssi: -70), (beacon: "B1", rssi: -80), (beacon: "B2", rssi: -75)])
        b.step(t: 0, observations: [(beacon: "B1", rssi: -75), (beacon: "B2", rssi: -75)])
        for (x, y) in zip(a.joint, b.joint) { XCTAssertEqual(x, y, accuracy: 1e-15) }
    }

    func testFloorKeepsEveryHypothesisAlive() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5)])
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let cell = GridBayesFixtures.cellIndex(model, x: 1, y: 1)
        e.step(t: 0, observations: GridBayesFixtures.observation(model, cell: cell))
        let far = GridBayesFixtures.observation(model, cell: GridBayesFixtures.cellIndex(model, x: 9, y: 1), offset: 0)
        for k in 1...10 { e.step(t: Double(k), observations: far) }
        let lowest = 1e-4 / Double(e.joint.count) * 0.99
        for value in e.joint { XCTAssertGreaterThanOrEqual(value, lowest) }
        XCTAssertEqual(e.joint.reduce(0, +), 1.0, accuracy: 1e-12)
    }

    func testDegenerateEvidenceResetsToUniform() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(6, 2), beacons: [("B1", 0.5, 0.5)])
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        e.setState(joint: [Double](repeating: 0, count: e.joint.count))   // every entry would underflow to zero
        e.step(t: 0, observations: ["B1": -70])
        XCTAssertEqual(e.degenerateResets, 1)
        let uniform = 1.0 / Double(e.joint.count)
        for value in e.joint {
            XCTAssertFalse(value.isNaN)
            XCTAssertEqual(value, uniform, accuracy: 1e-15)
        }
    }

    func testBeliefSumsToOneAfterEveryOperation() throws {
        let model = try GridBayesFixtures.model(
            GridBayesFixtures.grid(["..........", ".CCCC.DDD.", ".........."]),
            beacons: [("B1", 0.5, 0.5), ("B2", 9.5, 2.5), ("B3", 4.5, 1.5)]
        )
        let e = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let cell = GridBayesFixtures.cellIndex(model, x: 3, y: 0)
        for k in 0..<12 {
            e.step(t: Double(k) * 0.6, observations: k % 4 == 3 ? [:] : GridBayesFixtures.observation(model, cell: cell))
            XCTAssertEqual(e.joint.reduce(0, +), 1.0, accuracy: 1e-12)
        }
    }
}
