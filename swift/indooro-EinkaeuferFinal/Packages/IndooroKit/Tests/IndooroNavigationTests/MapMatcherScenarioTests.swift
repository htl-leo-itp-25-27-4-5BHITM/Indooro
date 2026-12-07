import IndooroModels
import IndooroNavigationTestKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Spec `map-matching`: scenarios with `SyntheticWalk` on the demo layout. All inputs are synthetic (simulated).
/// Assertions are structural (counts, on-graph, reachable), not coordinates.
final class MapMatcherScenarioTests: XCTestCase {
    private let gridWidth = 40
    private let gridHeight = 60
    private let tick = 0.35

    private struct Step {
        let time: TimeInterval
        let truth: SIMD2<Float>
        let estimate: SIMD2<Float>
        let matched: IndoorEdgeProjection
        let status: MapMatchStatus
    }

    private func makeGraph() throws -> IndoorGraph {
        TestLayouts.demoGraph(layout: try TestLayouts.demoSupermarket(beaconSpacing: nil))
    }

    private func makeMatcher(_ graph: IndoorGraph) -> MapMatcher {
        var config = MapMatchingConfig()
        config.enabled = true
        return MapMatcher(graph: graph, config: config)
    }

    private func run(
        _ matcher: MapMatcher,
        _ inputs: [(time: TimeInterval, truth: SIMD2<Float>, estimate: SIMD2<Float>)]
    ) throws -> [Step] {
        try inputs.map { input in
            let matched = try XCTUnwrap(matcher.project(input.estimate, at: input.time, spreadMeters: nil))
            return Step(time: input.time, truth: input.truth, estimate: input.estimate, matched: matched, status: matcher.lastStatus)
        }
    }

    private func crossings(_ points: [SIMD2<Float>], _ graph: IndoorGraph) -> Int {
        shelfCrossingCount(points: points, graph: graph, gridWidth: gridWidth, gridHeight: gridHeight)
    }

    private func assertOnGraph(_ steps: [Step], _ graph: IndoorGraph, file: StaticString = #filePath, line: UInt = #line) throws {
        for step in steps {
            let onEdge = try XCTUnwrap(graph.project(point: step.matched.projectedPoint, onto: step.matched.edgeID), file: file, line: line)
            XCTAssertLessThan(onEdge.distanceToPoint, 1e-3, file: file, line: line)
        }
    }

    // MARK: (a) walk around the end of the shelf

    func testWalkAroundShelfEndFollowsTheTruth() throws {
        let graph = try makeGraph()
        let walk = SyntheticWalk(
            polyline: [SIMD2(33.5, 59.5), SIMD2(28.5, 59.5), SIMD2(28.5, 55.5), SIMD2(33.5, 55.5)],
            speedMetersPerSecond: 1.2
        )
        let samples = walk.samples()
        XCTAssertGreaterThan(samples.count, 20)
        let steps = try run(makeMatcher(graph), samples.map { ($0.time, $0.truth, $0.solved) })
        XCTAssertTrue(steps.allSatisfy { $0.status == .free }, "no relocated, no held")
        XCTAssertEqual(crossings(steps.map(\.matched.projectedPoint), graph), 0)
        for step in steps {
            XCTAssertLessThan(simd_length(step.matched.projectedPoint - step.truth), 0.5)
        }
        try assertOnGraph(steps, graph)
    }

    // MARK: (b) estimates biased onto the shelf midline

    func testBiasOntoShelfMidlineCrossesNothingWithMatcherButWithProjector() throws {
        let graph = try makeGraph()
        let walk = SyntheticWalk(
            polyline: [SIMD2(29.5, 55.5), SIMD2(34.5, 55.5), SIMD2(29.5, 55.5), SIMD2(34.5, 55.5)],
            speedMetersPerSecond: 1.2
        )
        let samples = walk.samples()
        XCTAssertGreaterThanOrEqual(samples.count, 28, "about 10 s of ticks")
        // The estimate sits on the shelf midline y = 57.5 and wobbles by 0.1 m (starting on the upper side).
        let inputs = samples.enumerated().map { index, sample -> (TimeInterval, SIMD2<Float>, SIMD2<Float>) in
            (sample.time, sample.truth, SIMD2(sample.truth.x, 57.5 + (index % 2 == 0 ? -0.1 : 0.1)))
        }
        let steps = try run(makeMatcher(graph), inputs)
        let projector = WalkableProjector(graph: graph)
        let memoryless = try inputs.map { try XCTUnwrap(projector.project($0.2)).projectedPoint }
        XCTAssertEqual(crossings(steps.map(\.matched.projectedPoint), graph), 0)
        XCTAssertGreaterThanOrEqual(crossings(memoryless, graph), 1)
        XCTAssertFalse(steps.contains { $0.status == .relocated })
        try assertOnGraph(steps, graph)
    }

    // MARK: (c), (d) outlier bursts

    private func walkAlongUpperRow(burst: Range<Int>, offset: SIMD2<Float>) -> [(time: TimeInterval, truth: SIMD2<Float>, estimate: SIMD2<Float>)] {
        let walk = SyntheticWalk(
            polyline: [SIMD2(29.5, 55.5), SIMD2(34.5, 55.5), SIMD2(29.5, 55.5)],
            speedMetersPerSecond: 0.8
        )
        return walk.samples().enumerated().map { index, sample in
            (sample.time, sample.truth, burst.contains(index) ? sample.truth + offset : sample.truth)
        }
    }

    func testTwoTickOutlierBurstDoesNotRelocate() throws {
        let graph = try makeGraph()
        let steps = try run(makeMatcher(graph), walkAlongUpperRow(burst: 8..<10, offset: SIMD2(0, 6)))
        XCTAssertFalse(steps.contains { $0.status == .relocated })
        XCTAssertTrue(steps.allSatisfy { abs($0.matched.projectedPoint.y - 55.5) < 0.01 })
        XCTAssertEqual(crossings(steps.map(\.matched.projectedPoint), graph), 0)
    }

    func testFiveTickOutlierBurstRelocatesAtMostOnceAndEveryOtherStepIsReachable() throws {
        let graph = try makeGraph()
        let config = MapMatchingConfig()
        let steps = try run(makeMatcher(graph), walkAlongUpperRow(burst: 8..<13, offset: SIMD2(0, 6)))
        XCTAssertLessThanOrEqual(steps.filter { $0.status == .relocated }.count, 1)
        try assertOnGraph(steps, graph)

        var previous = steps[0]
        var lastAccepted = steps[0].time
        for step in steps.dropFirst() {
            if step.status == .held {
                XCTAssertEqual(step.matched.projectedPoint, previous.matched.projectedPoint)
                continue
            }
            if step.status != .relocated {
                let allowance = config.maxSpeedMetersPerSecond * Float(max(0, step.time - lastAccepted)) + config.transitionMarginMeters
                let graphDistance = self.graphDistance(graph, previous.matched, step.matched)
                XCTAssertLessThanOrEqual(graphDistance, allowance + 1.0, "reachable within the allowance (1 m node snapping slack)")
            }
            previous = step
            lastAccepted = step.time
        }
    }

    /// Graph distance between the nearest nodes of two matched points (upper bound within 1 m of the exact value).
    private func graphDistance(_ graph: IndoorGraph, _ a: IndoorEdgeProjection, _ b: IndoorEdgeProjection) -> Float {
        guard let nodeA = graph.nearestNode(to: a.projectedPoint), let nodeB = graph.nearestNode(to: b.projectedPoint) else {
            return .greatestFiniteMagnitude
        }
        return graph.distances(fromNodeID: nodeA.id)[nodeB.id] ?? .greatestFiniteMagnitude
    }

    // MARK: (e) dropout, then another aisle

    func testDropoutThenEstimatesInAnotherAisleStaysOnTheGraph() throws {
        let graph = try makeGraph()
        let matcher = makeMatcher(graph)
        var inputs: [(time: TimeInterval, truth: SIMD2<Float>, estimate: SIMD2<Float>)] = []
        for index in 0..<10 {
            let point = SIMD2<Float>(30.5 + 0.3 * Float(index), 55.5)
            inputs.append((Double(index) * tick, point, point))
        }
        let resume = 9 * tick + 8.0
        for index in 0..<6 {
            let point = SIMD2<Float>(33.5, 59.5)
            inputs.append((resume + Double(index) * tick, point, point))
        }
        let steps = try run(matcher, inputs)
        let after = Array(steps.suffix(6))
        XCTAssertTrue(after.allSatisfy { $0.status == .free || $0.status == .relocated })
        try assertOnGraph(steps, graph)
        let first = try XCTUnwrap(after.first)
        // Allowance after 8 s: 2.5 * 8 + 1.5 = 21.5 m, the way around the shelf (about 16 m) is reachable.
        XCTAssertEqual(first.matched.projectedPoint.y, 59.5, accuracy: 0.01)
    }

    // MARK: (f) determinism

    func testTwoInstancesGiveIdenticalOutputs() throws {
        let graph = try makeGraph()
        let walk = SyntheticWalk(
            polyline: [SIMD2(33.5, 59.5), SIMD2(28.5, 59.5), SIMD2(28.5, 55.5), SIMD2(34.5, 55.5)],
            speedMetersPerSecond: 1.2, noiseSigmaMeters: 0.8, outlierProbability: 0.15, dropoutProbability: 0.1, seed: 99
        )
        let inputs = walk.samples().map { ($0.time, $0.truth, $0.solved) }
        let a = try run(makeMatcher(graph), inputs)
        let b = try run(makeMatcher(graph), inputs)
        XCTAssertEqual(a.map(\.matched.projectedPoint), b.map(\.matched.projectedPoint))
        XCTAssertEqual(a.map(\.matched.edgeID), b.map(\.matched.edgeID))
        XCTAssertEqual(a.map(\.status), b.map(\.status))
    }
}
