import XCTest
@testable import IndooroNavigation

final class GridBayesDeterminismTests: XCTestCase {
    private func runTrace() throws -> [GridBayesOutput] {
        let vector = try GridBayesFixtures.loadVector("corridor-noisy")
        let (estimator, _) = try GridBayesFixtures.estimator(vector: vector)
        var outputs: [GridBayesOutput] = []
        for step in try XCTUnwrap(vector["steps"] as? [[String: Any]]) {
            let observations = (step["observations"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
            outputs.append(estimator.step(t: try XCTUnwrap(step["t"] as? Double), observations: observations))
        }
        outputs.append(contentsOf: [estimator.step(t: 20, observations: [:])])
        return outputs
    }

    func testSameTraceTwiceIsBitIdentical() throws {
        let first = try runTrace(), second = try runTrace()
        XCTAssertEqual(first, second)
        for (a, b) in zip(first, second) {
            XCTAssertEqual(a.confidence.bitPattern, b.confidence.bitPattern)
            XCTAssertEqual(a.spreadRadiusMeters.bitPattern, b.spreadRadiusMeters.bitPattern)
            XCTAssertEqual(a.meanX.bitPattern, b.meanX.bitPattern)
        }
    }

    func testObservationOrderDoesNotChangeTheResult() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(10, 3), beacons: [("B1", 0.5, 1.5), ("B2", 9.5, 1.5), ("B3", 5.5, 0.5)])
        let a = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        let b = GridBayesEstimator(model: model, config: GridBayesFixtures.vectorConfig())
        a.step(t: 0, observations: [(beacon: "B1", rssi: -70), (beacon: "B2", rssi: -80), (beacon: "B3", rssi: -75)])
        b.step(t: 0, observations: [(beacon: "B3", rssi: -75), (beacon: "B1", rssi: -70), (beacon: "B2", rssi: -80)])
        XCTAssertEqual(a.joint, b.joint)
    }

    func testCellAndNeighbourOrderAreStable() throws {
        let grid = GridBayesFixtures.grid(["..#.", ".#..", "...."])
        let a = try GridBayesFixtures.model(grid, beacons: [("B", 0.5, 0.5)]), b = try GridBayesFixtures.model(grid, beacons: [("B", 0.5, 0.5)])
        XCTAssertEqual(a.cellX, b.cellX)
        XCTAssertEqual(a.cellY, b.cellY)
        XCTAssertEqual(a.neighbours, b.neighbours)
        XCTAssertEqual(a.mu, b.mu)
        XCTAssertEqual(zip(a.cellX, a.cellY).map { $0.1 * 4 + $0.0 }, [0, 1, 3, 4, 6, 7, 8, 9, 10, 11])
    }
}
