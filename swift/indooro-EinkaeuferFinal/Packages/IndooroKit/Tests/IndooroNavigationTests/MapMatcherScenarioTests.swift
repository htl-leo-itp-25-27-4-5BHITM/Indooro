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
        NavigationReplay.shelfCrossingCount(points: points, graph: graph, gridWidth: gridWidth, gridHeight: gridHeight)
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

    private func biasedMidlineRun(fromX: Float, toX: Float) throws -> (steps: [Step], memoryless: [SIMD2<Float>], graph: IndoorGraph) {
        let graph = try makeGraph()
        let walk = SyntheticWalk(polyline: [SIMD2(fromX, 55.5), SIMD2(toX, 55.5)], speedMetersPerSecond: Double(toX - fromX) / 10)
        let samples = walk.samples()
        XCTAssertGreaterThanOrEqual(samples.count, 28, "10 s of ticks")
        // Three exact ticks put the matcher in the upper aisle (the first fix has no history). Then the estimate sits on
        // the shelf midline y = 57.5 and wobbles by 0.1 m (starting on the upper side).
        let inputs = samples.enumerated().map { index, sample -> (TimeInterval, SIMD2<Float>, SIMD2<Float>) in
            let biased = SIMD2<Float>(sample.truth.x, 57.5 + (index % 2 == 0 ? -0.1 : 0.1))
            return (sample.time, sample.truth, index < 3 ? sample.truth : biased)
        }
        let steps = try run(makeMatcher(graph), inputs)
        let projector = WalkableProjector(graph: graph)
        return (steps, try inputs.map { try XCTUnwrap(projector.project($0.2)).projectedPoint }, graph)
    }

    /// tasks.md 1.3 (b) as written: x 29.5 to 34.5. Measured (simulated, default configuration): 2 matcher crossings.
    /// West of about x = 31 the free column x = 28.5 is nearer to the biased estimate than the aisle row, so the matcher
    /// follows the column (a reachable, nearer candidate), is then held while the estimate moves east, and relocates to
    /// the lower row; the straight step of that move counts as a crossing. The memoryless projector also leaves the row.
    func testBiasOntoShelfMidlineFullShelfWidthHasNoMatcherCrossings() throws {
        let run = try biasedMidlineRun(fromX: 29.5, toX: 34.5)
        XCTAssertEqual(crossings(run.steps.map(\.matched.projectedPoint), run.graph), 0)
        XCTAssertGreaterThanOrEqual(crossings(run.memoryless, run.graph), 1)
        try assertOnGraph(run.steps, run.graph)
    }

    /// Same scenario on the part of the shelf where the aisle rows are the nearest walkable lines (x 31.5 to 34.5).
    func testBiasOntoShelfMidlineOverTheRowsCrossesNothingWithMatcherButWithProjector() throws {
        let run = try biasedMidlineRun(fromX: 31.5, toX: 34.5)
        XCTAssertEqual(crossings(run.steps.map(\.matched.projectedPoint), run.graph), 0)
        XCTAssertGreaterThanOrEqual(crossings(run.memoryless, run.graph), 1)
        XCTAssertFalse(run.steps.contains { $0.status == .relocated || $0.status == .held })
        try assertOnGraph(run.steps, run.graph)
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

    func testFiveTickOutlierBurstKeepsEveryNonRelocatedStepReachable() throws {
        let graph = try makeGraph()
        let config = MapMatchingConfig()
        let steps = try run(makeMatcher(graph), walkAlongUpperRow(burst: 8..<13, offset: SIMD2(0, 6)))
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

    /// tasks.md 1.3 (d): "outlier burst of 5 ticks: one relocation at most". Kept as written. Measured (simulated,
    /// default configuration): 2 relocations, out to the burst after 3 votes and back after 3 more votes, because the
    /// way back from the burst is as unreachable as the way out (design D3 steps 7 and 8).
    func testFiveTickOutlierBurstRelocatesAtMostOnce() throws {
        let graph = try makeGraph()
        let steps = try run(makeMatcher(graph), walkAlongUpperRow(burst: 8..<13, offset: SIMD2(0, 6)))
        XCTAssertLessThanOrEqual(steps.filter { $0.status == .relocated }.count, 1)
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
