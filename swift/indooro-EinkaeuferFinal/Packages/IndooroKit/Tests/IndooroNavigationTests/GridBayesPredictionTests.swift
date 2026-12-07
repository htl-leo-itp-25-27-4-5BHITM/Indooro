import XCTest
@testable import IndooroNavigation

final class GridBayesPredictionTests: XCTestCase {
    private func estimator(_ rows: [String], offsets: [Double] = [0]) throws -> GridBayesEstimator {
        var config = GridBayesConfig()
        config.offsetsDB = offsets
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid(rows), beacons: [("B", 0.5, 0.5)])
        return GridBayesEstimator(model: model, config: config)
    }

    func testPointMassExampleOfTheSpec() throws {
        // 10 x 3 free grid, all mass in (5, 1), v = 1.3, dt = 1.0: steps = 2, a = 0.2
        let e = try estimator(Array(repeating: "..........", count: 3))
        e.setState(joint: GridBayesFixtures.pointMass(e, cell: GridBayesFixtures.cellIndex(e.model, x: 5, y: 1)))
        e.predict(dt: 1.0)
        let b = e.cellMarginal
        func mass(_ x: Int, _ y: Int) -> Double { b[GridBayesFixtures.cellIndex(e.model, x: x, y: y)] }
        let expected: [((Int, Int), Double)] = [
            ((5, 1), 0.20), ((4, 1), 0.08), ((6, 1), 0.08), ((3, 1), 0.04), ((7, 1), 0.04),
            ((5, 0), 0.12), ((5, 2), 0.12), ((4, 0), 0.08), ((6, 0), 0.08), ((4, 2), 0.08), ((6, 2), 0.08),
        ]
        for (cell, value) in expected { XCTAssertEqual(mass(cell.0, cell.1), value, accuracy: 1e-12, "cell \(cell)") }
        let listed = expected.reduce(0) { $0 + $1.1 }
        XCTAssertEqual(listed, 1.0, accuracy: 1e-12)
        XCTAssertEqual(b.reduce(0, +), 1.0, accuracy: 1e-12)
    }

    func testStepsAndStepSizeForTypicalIntervals() {
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 0.35, speed: 1.3).steps, 1)
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 0.35, speed: 1.3).a, 0.455 * 0.455 / 2, accuracy: 1e-12)
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 0.35, speed: 1.3).a, 0.1035, accuracy: 1e-4)
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 1.0, speed: 1.3).steps, 2)
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 1.0, speed: 1.3).a, 0.2, accuracy: 1e-12)
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 2.5, speed: 1.3).steps, 5)
        XCTAssertEqual(GridBayesEstimator.predictionParameters(dt: 2.5, speed: 1.3).a, 0.2, accuracy: 1e-12)
    }

    func testNoTimeNoMovement() throws {
        let e = try estimator(Array(repeating: "........", count: 3), offsets: [-3, 0, 3])
        e.setState(joint: (0..<e.joint.count).map { Double($0 + 1) / 300.0 })
        let before = e.joint
        e.predict(dt: 0)
        XCTAssertEqual(e.joint, before)
        e.predict(dt: -1)
        XCTAssertEqual(e.joint, before)
    }

    func testMassIsConservedAndShelvesBlockMovement() throws {
        // a wall (column 2) between A (x < 2) and B (x > 2)
        let e = try estimator(["..#..", "..#..", "..#.."], offsets: [-3, 0, 3])
        e.setState(joint: GridBayesFixtures.pointMass(e, cell: GridBayesFixtures.cellIndex(e.model, x: 0, y: 1)))
        for _ in 0..<3 { e.predict(dt: 1.0) }
        XCTAssertEqual(e.joint.reduce(0, +), 1.0, accuracy: 1e-12)
        let b = e.cellMarginal
        for (i, x) in e.model.cellX.enumerated() where x > 2 { XCTAssertEqual(b[i], 0, "mass crossed the wall at \(x)") }
        XCTAssertGreaterThan(b[GridBayesFixtures.cellIndex(e.model, x: 1, y: 1)], 0.05)
    }

    func testMotionHintHasNoEffect() throws {
        let rows = Array(repeating: "..........", count: 3)
        let a = try estimator(rows), b = try estimator(rows)
        let start = GridBayesFixtures.pointMass(a, cell: 12)
        a.setState(joint: start)
        b.setState(joint: start)
        a.predict(dt: 1.0)
        b.predict(dt: 1.0, motion: GridBayesMotionHint(steps: 3, headingDegrees: 90, standing: false))
        XCTAssertEqual(a.joint, b.joint)
    }

    func testOffsetDiffusionReflectsAtTheEdges() throws {
        let e = try estimator(["...", "..."], offsets: [-3, 0, 3])
        var start = [Double](repeating: 0, count: 3 * e.cellCount)
        start[0] = 1   // offset -3, cell 0
        e.setState(joint: start)
        e.diffuseOffsets()
        let delta = 0.002
        XCTAssertEqual(e.joint[0], (1 - 2 * delta) + delta, accuracy: 1e-15)          // reflecting lower edge
        XCTAssertEqual(e.joint[e.cellCount], delta, accuracy: 1e-15)                    // neighbour slice
        XCTAssertEqual(e.joint[2 * e.cellCount], 0, accuracy: 1e-15)
        XCTAssertEqual(e.joint.reduce(0, +), 1.0, accuracy: 1e-15)
        var top = [Double](repeating: 0, count: 3 * e.cellCount)
        top[2 * e.cellCount + 1] = 1
        e.setState(joint: top)
        e.diffuseOffsets()
        XCTAssertEqual(e.joint[2 * e.cellCount + 1], (1 - 2 * delta) + delta, accuracy: 1e-15)
        XCTAssertEqual(e.joint[e.cellCount + 1], delta, accuracy: 1e-15)
    }

    func testSingleOffsetDiffusionKeepsTheBelief() throws {
        let e = try estimator(["....", "...."])
        let start = (0..<e.cellCount).map { Double($0 + 1) / 36.0 }
        e.setState(joint: start)
        e.diffuseOffsets()
        for (a, b) in zip(e.joint, start) { XCTAssertEqual(a, b, accuracy: 1e-15) }
    }
}
