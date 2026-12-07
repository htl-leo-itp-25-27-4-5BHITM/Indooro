import XCTest
@testable import IndooroNavigation

/// Cross-check of the Swift estimator against the Python prototype on the committed vectors (SIMULATED, numerical
/// equivalence of two Double implementations, not accuracy). Tolerances of design D10.
final class GridBayesCrossCheckTests: XCTestCase {
    private struct Worst {
        var marginal = 0.0, offsetMarginal = 0.0, aisleMass = 0.0, mean = 0.0, spread = 0.0, confidence = 0.0
    }

    func testEveryVectorIsReproducedWithinTolerance() throws {
        var overall = Worst()
        var compared = 0
        let names = try GridBayesFixtures.vectorNames().filter { $0 != "logphi-table" }
        XCTAssertGreaterThanOrEqual(names.count, 11)
        for name in names {
            let vector = try GridBayesFixtures.loadVector(name)
            let (estimator, _) = try GridBayesFixtures.estimator(vector: vector)
            let parameters = try XCTUnwrap(vector["parameters"] as? [String: Any])
            if let mass = parameters["initialPointMass"] as? [Int] {
                let cell = GridBayesFixtures.cellIndex(estimator.model, x: mass[0], y: mass[1])
                estimator.setState(joint: GridBayesFixtures.pointMass(estimator, cell: cell), lastUpdateTime: parameters["initialTime"] as? Double)
            }
            var worst = Worst()
            for (number, step) in try XCTUnwrap(vector["steps"] as? [[String: Any]]).enumerated() {
                let t = try XCTUnwrap(step["t"] as? Double)
                let observations = (step["observations"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
                let out = estimator.step(t: t, observations: observations)
                let want = try XCTUnwrap(step["expected"] as? [String: Any])
                let label = "\(name) step \(number)"

                let marginal = estimator.cellMarginal, wantMarginal = GridBayesFixtures.doubles(want["marginal"])
                XCTAssertEqual(marginal.count, wantMarginal.count, label)
                let dMarginal = zip(marginal, wantMarginal).map { abs($0 - $1) }.max() ?? 0
                let dOffset = zip(estimator.offsetMarginal, GridBayesFixtures.doubles(want["offsetMarginal"])).map { abs($0 - $1) }.max() ?? 0
                let dAisle = zip(out.aisleMass, GridBayesFixtures.doubles(want["aisleMass"])).map { abs($0 - $1) }.max() ?? 0
                let wantMean = GridBayesFixtures.doubles(want["mean"])
                let dMean = max(abs(out.meanX - wantMean[0]), abs(out.meanY - wantMean[1]))
                let dSpread = abs(out.spreadRadiusMeters - (want["spreadRadius"] as? Double ?? .nan))
                XCTAssertLessThanOrEqual(dMarginal, 1e-9, "\(label): marginal")
                XCTAssertLessThanOrEqual(dOffset, 1e-9, "\(label): offset marginal")
                XCTAssertLessThanOrEqual(dAisle, 1e-9, "\(label): aisle mass")
                XCTAssertLessThanOrEqual(dMean, 1e-6, "\(label): mean")
                XCTAssertLessThanOrEqual(dSpread, 1e-6, "\(label): spread radius")
                worst.marginal = max(worst.marginal, dMarginal)
                worst.offsetMarginal = max(worst.offsetMarginal, dOffset)
                worst.aisleMass = max(worst.aisleMass, dAisle)
                worst.mean = max(worst.mean, dMean)
                worst.spread = max(worst.spread, dSpread)

                // point read-out: equal when the margin is clear, otherwise one of the two best cells
                let wantIndex = try XCTUnwrap(want["estimateIndex"] as? Int)
                let secondIndex = try XCTUnwrap(want["estimateSecondIndex"] as? Int)
                let margin = (want["estimateMargin"] as? Double) ?? .infinity
                if margin > 1e-6 {
                    XCTAssertEqual(out.unrestrictedCellIndex, wantIndex, "\(label): estimate cell")
                } else {
                    XCTAssertTrue([wantIndex, secondIndex].contains(out.unrestrictedCellIndex), "\(label): estimate cell (tie)")
                }
                if out.unrestrictedCellIndex == wantIndex {
                    let dConfidence = abs(out.unrestrictedConfidence - (want["confidence"] as? Double ?? .nan))
                    XCTAssertLessThanOrEqual(dConfidence, 1e-9, "\(label): confidence")
                    worst.confidence = max(worst.confidence, dConfidence)
                }
                XCTAssertEqual(estimator.joint.reduce(0, +), 1.0, accuracy: 1e-12, "\(label): belief sums to 1")
                compared += 1
            }
            print("GRIDBAYES vector \(name): max |marginal| \(worst.marginal), |offset| \(worst.offsetMarginal), |aisle| \(worst.aisleMass), |mean| \(worst.mean), |spread| \(worst.spread), |confidence| \(worst.confidence)")
            overall.marginal = max(overall.marginal, worst.marginal)
            overall.offsetMarginal = max(overall.offsetMarginal, worst.offsetMarginal)
            overall.aisleMass = max(overall.aisleMass, worst.aisleMass)
            overall.mean = max(overall.mean, worst.mean)
            overall.spread = max(overall.spread, worst.spread)
            overall.confidence = max(overall.confidence, worst.confidence)
        }
        print("GRIDBAYES cross-check steps compared \(compared); overall maxima \(overall)")
        XCTAssertGreaterThan(compared, 60)
    }

    func testTeleportEpochCountEqualsThePrototype() throws {
        let vector = try GridBayesFixtures.loadVector("teleport-15m")
        let (estimator, model) = try GridBayesFixtures.estimator(vector: vector)
        let extra = try XCTUnwrap(vector["extra"] as? [String: Any])
        let target = GridBayesFixtures.doubles(extra["target"])
        let radius = try XCTUnwrap(extra["radius"] as? Double)
        let expectedFirst = try XCTUnwrap(extra["firstEpochAbove"] as? Int)
        let prototype = GridBayesFixtures.doubles(extra["massWithinRadius"])
        var first: Int?
        var masses: [Double] = []
        for (number, step) in try XCTUnwrap(vector["steps"] as? [[String: Any]]).enumerated() {
            let observations = (step["observations"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.doubleValue }
            estimator.step(t: try XCTUnwrap(step["t"] as? Double), observations: observations)
            let b = estimator.cellMarginal
            var mass = 0.0
            for i in 0..<model.cellCount where hypot(model.centreX[i] - target[0], model.centreY[i] - target[1]) <= radius + 1e-12 { mass += b[i] }
            masses.append(mass)
            if first == nil, number >= 6, mass > 0.5 { first = number }
        }
        // equal, or off by one only when the prototype's mass at that epoch lies within 1e-6 of 0.5
        let found = try XCTUnwrap(first)
        if found != expectedFirst { XCTAssertLessThanOrEqual(abs(prototype[expectedFirst] - 0.5), 1e-6) }
        XCTAssertEqual(found, expectedFirst)
        XCTAssertEqual(found - 5, try XCTUnwrap(extra["epochsAfterTeleport"] as? Int))
    }

    func testVectorSetCoversTheFailureCases() throws {
        let names = Set(try GridBayesFixtures.vectorNames())
        for required in ["corridor-clean", "corridor-noisy", "silence-5-epochs", "teleport-15m", "single-beacon",
                         "no-beacon-heard", "wall-between", "shelf-mounted-beacon", "prediction-point-mass", "offset-plus-9", "logphi-table"] {
            XCTAssertTrue(names.contains(required), required)
        }
    }
}
