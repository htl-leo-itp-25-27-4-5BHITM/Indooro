import IndooroModels
import IndooroNavigationTestKit
import IndooroPropertyKit
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Spec `map-matching`: unit scenarios on the demo layout. Inputs are synthetic (simulated), not measurements.
/// Shelf "Kaese & Wurst": x 29..38, y 56..59; aisle rows y = 55.5 (above) and y = 59.5 (below).
final class MapMatcherTests: XCTestCase {
    private let tick = 0.35
    private let upper = SIMD2<Float>(33.5, 55.5)

    private func makeGraph() throws -> IndoorGraph {
        TestLayouts.demoGraph(layout: try TestLayouts.demoSupermarket(beaconSpacing: nil))
    }

    private func makeMatcher(_ configure: (inout MapMatchingConfig) -> Void = { _ in }) throws -> (MapMatcher, IndoorGraph) {
        let graph = try makeGraph()
        var config = MapMatchingConfig()
        config.enabled = true
        configure(&config)
        return (MapMatcher(graph: graph, config: config), graph)
    }

    private func distance(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { simd_length(a - b) }

    // MARK: Configuration

    func testDefaultsAreOff() {
        XCTAssertFalse(MapMatchingConfig().enabled)
        XCTAssertFalse(StabilizedNavigationConfig.default.mapMatching.enabled)
    }

    // MARK: First call, errors

    func testFirstCallEqualsNearestProjection() throws {
        let (matcher, graph) = try makeMatcher()
        for point in [SIMD2<Float>(33.5, 57.5), SIMD2<Float>(10.2, 8.7), SIMD2<Float>(3, 3)] {
            matcher.reset(to: nil)
            let result = try XCTUnwrap(matcher.project(point, at: 5, spreadMeters: nil))
            let expected = try XCTUnwrap(graph.nearestProjection(for: point))
            XCTAssertEqual(result.edgeID, expected.edgeID)
            XCTAssertEqual(result.projectedPoint, expected.projectedPoint)
            XCTAssertEqual(matcher.lastStatus, .free)
        }
    }

    func testNonFiniteEstimateReturnsNilAndLeavesStateUnchanged() throws {
        let (reference, _) = try makeMatcher()
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        _ = reference.project(upper, at: 0, spreadMeters: nil)
        XCTAssertNil(matcher.project(SIMD2<Float>(.nan, 5), at: 0.35, spreadMeters: nil))
        XCTAssertNil(matcher.project(SIMD2<Float>(5, .infinity), at: 0.5, spreadMeters: nil))
        let next = SIMD2<Float>(33.5, 58.4)
        XCTAssertEqual(
            matcher.project(next, at: 0.7, spreadMeters: nil)?.projectedPoint,
            reference.project(next, at: 0.7, spreadMeters: nil)?.projectedPoint
        )
        XCTAssertEqual(matcher.voteCount, reference.voteCount)
    }

    func testEstimateInsideShelfLandsOnAnAisleRow() throws {
        let (matcher, graph) = try makeMatcher()
        let result = try XCTUnwrap(matcher.project(SIMD2<Float>(33.5, 57.5), at: 0, spreadMeters: nil))
        XCTAssertTrue(abs(result.projectedPoint.y - 55.5) < 0.01 || abs(result.projectedPoint.y - 59.5) < 0.01)
        let onEdge = try XCTUnwrap(graph.project(point: result.projectedPoint, onto: result.edgeID))
        XCTAssertLessThan(onEdge.distanceToPoint, 1e-4)
    }

    func testGraphWithoutNodesYieldsNil() {
        let matcher = MapMatcher(graph: IndoorGraph(nodes: [], edges: []), config: MapMatchingConfig())
        XCTAssertNil(matcher.project(SIMD2<Float>(1, 1), at: 0, spreadMeters: nil))
    }

    // MARK: Wobble, ties, spread

    func testWobbleOnShelfMidlineStaysInUpperAisleWhileProjectorFlips() throws {
        let (matcher, graph) = try makeMatcher()
        let projector = WalkableProjector(graph: graph)
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        var memorylessRows = Set<Int>()
        for index in 1...20 {
            let y: Float = index % 2 == 0 ? 57.4 : 57.6
            let estimate = SIMD2<Float>(33.5, y)
            let matched = try XCTUnwrap(matcher.project(estimate, at: Double(index) * tick, spreadMeters: nil))
            XCTAssertEqual(matched.projectedPoint.y, 55.5, accuracy: 0.01, "tick \(index)")
            XCTAssertNotEqual(matcher.lastStatus, .relocated)
            memorylessRows.insert(Int(try XCTUnwrap(projector.project(estimate)).projectedPoint.y.rounded()))
        }
        XCTAssertGreaterThanOrEqual(memorylessRows.count, 2, "WalkableProjector changes between the two aisle rows")
    }

    func testEqualDistanceToTwoAislesRecordsNoVote() throws {
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        let result = try XCTUnwrap(matcher.project(SIMD2<Float>(33.5, 57.5), at: tick, spreadMeters: nil))
        XCTAssertEqual(result.projectedPoint.y, 55.5, accuracy: 0.01)
        XCTAssertEqual(matcher.lastStatus, .free)
        XCTAssertEqual(matcher.voteCount, 0)
    }

    func testSpreadWidensTheTolerance() throws {
        // y = 58.34375: d(upper) = 2.84375, d(lower) = 1.15625 -> (8.0869 - 1.3369) / 2.25 = 3.0 with sigma 1.5.
        let estimate = SIMD2<Float>(33.5, 58.34375)
        let (plain, _) = try makeMatcher()
        _ = plain.project(upper, at: 0, spreadMeters: nil)
        _ = plain.project(estimate, at: tick, spreadMeters: nil)
        XCTAssertEqual(plain.voteCount, 1, "advantage 3.0 > switchMargin 2.0 votes")

        let (wide, _) = try makeMatcher()
        _ = wide.project(upper, at: 0, spreadMeters: nil)
        let result = try XCTUnwrap(wide.project(estimate, at: tick, spreadMeters: 2.5))
        XCTAssertEqual(wide.voteCount, 0, "sigma 2.5 -> advantage 1.08 <= 2.0")
        XCTAssertEqual(result.projectedPoint.y, 55.5, accuracy: 0.01)
        XCTAssertEqual(wide.lastStatus, .free)
    }

    // MARK: Votes and relocation

    func testThreeConsecutiveVotesRelocateOnTheThirdTick() throws {
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        var statuses: [MapMatchStatus] = []
        var rows: [Float] = []
        for index in 1...3 {
            let result = try XCTUnwrap(matcher.project(SIMD2<Float>(33.5, 58.4), at: Double(index) * tick, spreadMeters: nil))
            statuses.append(matcher.lastStatus)
            rows.append(result.projectedPoint.y)
        }
        XCTAssertEqual(statuses, [.free, .free, .relocated])
        XCTAssertEqual(rows[0], 55.5, accuracy: 0.01)
        XCTAssertEqual(rows[1], 55.5, accuracy: 0.01)
        XCTAssertEqual(rows[2], 59.5, accuracy: 0.01)
        XCTAssertEqual(matcher.voteCount, 0, "votes are cleared by the relocation")
    }

    func testSingleOutlierDoesNotRelocate() throws {
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        let estimates: [SIMD2<Float>] = [SIMD2(33.5, 58.4), SIMD2(33.5, 55.9), SIMD2(33.5, 55.9), SIMD2(33.5, 55.9)]
        for (index, estimate) in estimates.enumerated() {
            let result = try XCTUnwrap(matcher.project(estimate, at: Double(index + 1) * tick, spreadMeters: nil))
            XCTAssertNotEqual(matcher.lastStatus, .relocated)
            XCTAssertEqual(result.projectedPoint.y, 55.5, accuracy: 0.01)
        }
        XCTAssertEqual(matcher.voteCount, 0)
    }

    func testClusterRadiusBreakRestartsTheCount() throws {
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        _ = matcher.project(SIMD2<Float>(33.5, 58.4), at: 1 * tick, spreadMeters: nil)
        _ = matcher.project(SIMD2<Float>(33.5, 58.4), at: 2 * tick, spreadMeters: nil)
        XCTAssertEqual(matcher.voteCount, 2)
        // Nearest point 3 m away from the vote anchor (> 1.275 m): the count restarts at 1.
        _ = matcher.project(SIMD2<Float>(30.5, 58.4), at: 3 * tick, spreadMeters: nil)
        XCTAssertEqual(matcher.voteCount, 1)
        XCTAssertNotEqual(matcher.lastStatus, .relocated)
    }

    func testNoReachableCandidateHoldsAndAllowanceGrowsWithElapsedTime() throws {
        let (matcher, _) = try makeMatcher()
        let first = try XCTUnwrap(matcher.project(upper, at: 0, spreadMeters: nil))
        // y = 58.8: the upper row is 3.3 m away (outside the 3.0 m radius), only the unreachable lower row is near.
        let held = try XCTUnwrap(matcher.project(SIMD2<Float>(33.5, 58.8), at: tick, spreadMeters: nil))
        XCTAssertEqual(matcher.lastStatus, .held)
        XCTAssertEqual(held.projectedPoint, first.projectedPoint)
        XCTAssertEqual(held.edgeID, first.edgeID)
        _ = matcher.project(SIMD2<Float>(33.5, 58.8), at: 2 * tick, spreadMeters: nil)
        XCTAssertEqual(matcher.lastStatus, .held)
        // 4 s after the last accepted location the allowance is 2.5 * 4 + 1.5 = 11.5 m: five metres west is reachable.
        let later = try XCTUnwrap(matcher.project(SIMD2<Float>(28.5, 55.5), at: 4.0, spreadMeters: nil))
        XCTAssertEqual(matcher.lastStatus, .free)
        XCTAssertEqual(later.projectedPoint.x, 28.5, accuracy: 0.01)
        XCTAssertEqual(later.projectedPoint.y, 55.5, accuracy: 0.01)
    }

    func testFarMoveWithinShortTimeIsNotFollowedWithoutConfirmation() throws {
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        // 5 m west in 0.35 s is above the allowance of 2.375 m: the reachable candidate is returned.
        let result = try XCTUnwrap(matcher.project(SIMD2<Float>(28.5, 55.5), at: tick, spreadMeters: nil))
        XCTAssertGreaterThan(result.projectedPoint.x, 28.5 + 1)
    }

    // MARK: Reset, time, layout

    func testResetToProjectionAndToNil() throws {
        let (matcher, graph) = try makeMatcher()
        _ = matcher.project(upper, at: 0, spreadMeters: nil)
        let lower = try XCTUnwrap(graph.nearestProjection(for: SIMD2<Float>(33.5, 59.5)))
        matcher.reset(to: lower)
        XCTAssertEqual(matcher.location?.edgeID, lower.edgeID)
        let near = try XCTUnwrap(matcher.project(SIMD2<Float>(33.5, 59.2), at: 10, spreadMeters: nil))
        XCTAssertEqual(near.projectedPoint.y, 59.5, accuracy: 0.01)
        XCTAssertEqual(matcher.lastStatus, .free)
        XCTAssertEqual(matcher.voteCount, 0)

        matcher.reset(to: nil)
        XCTAssertNil(matcher.location)
        let estimate = SIMD2<Float>(33.5, 57.6)
        XCTAssertEqual(
            matcher.project(estimate, at: 11, spreadMeters: nil)?.projectedPoint,
            graph.nearestProjection(for: estimate)?.projectedPoint
        )
    }

    func testTimeGoingBackwardsUsesZeroElapsed() throws {
        let (matcher, _) = try makeMatcher()
        _ = matcher.project(upper, at: 10, spreadMeters: nil)
        // Earlier timestamp: allowance is the margin (1.5 m) only; 2 m west is unreachable.
        let result = try XCTUnwrap(matcher.project(SIMD2<Float>(31.5, 55.5), at: 2, spreadMeters: nil))
        XCTAssertGreaterThan(result.projectedPoint.x, 31.9)
        XCTAssertLessThan(result.projectedPoint.x, 33.5)
    }

    func testMissingLayoutEdgeFallsBackToFirstCallBranch() throws {
        let (matcher, graph) = try makeMatcher()
        let bogus = IndoorEdgeProjection(
            edgeID: -42, projectedPoint: SIMD2<Float>(1, 1), distanceToPoint: 0, alongEdgeDistance: 0, edgeLength: 1, headingRadians: 0
        )
        matcher.reset(to: bogus)
        let estimate = SIMD2<Float>(20.2, 8.6)
        let result = try XCTUnwrap(matcher.project(estimate, at: 1, spreadMeters: nil))
        XCTAssertEqual(result.projectedPoint, graph.nearestProjection(for: estimate)?.projectedPoint)
        XCTAssertEqual(matcher.lastStatus, .free)
    }

    func testTieGoesToTheSmallerEdgeID() {
        // Two parallel 4 m edges (ids 7 and 3) 2 m apart, joined at the ends; estimate exactly in the middle.
        let nodes = [
            IndoorGraphNode(id: 0, mapPoint: SIMD2<Float>(0, 0), floor: 0),
            IndoorGraphNode(id: 1, mapPoint: SIMD2<Float>(4, 0), floor: 0),
            IndoorGraphNode(id: 2, mapPoint: SIMD2<Float>(0, 2), floor: 0),
            IndoorGraphNode(id: 3, mapPoint: SIMD2<Float>(4, 2), floor: 0)
        ]
        func edge(_ id: Int, _ a: Int, _ b: Int) -> IndoorGraphEdge {
            IndoorGraphEdge(id: id, from: a, to: b, polyline: [nodes[a].mapPoint, nodes[b].mapPoint], type: .corridor, cost: simd_length(nodes[a].mapPoint - nodes[b].mapPoint))
        }
        let graph = IndoorGraph(nodes: nodes, edges: [edge(7, 0, 1), edge(3, 2, 3), edge(5, 0, 2), edge(6, 1, 3)])
        for _ in 0..<10 {
            let matcher = MapMatcher(graph: graph, config: MapMatchingConfig())
            XCTAssertEqual(matcher.project(SIMD2<Float>(2, 1), at: 0, spreadMeters: nil)?.edgeID, 3)
        }
    }

    func testOrdinaryWalkingEqualsTheMemorylessProjector() throws {
        let (matcher, graph) = try makeMatcher()
        let projector = WalkableProjector(graph: graph)
        var x: Float = 14
        for index in 0..<24 {
            let estimate = SIMD2<Float>(x, 8.5 + (index % 2 == 0 ? 0.3 : -0.3))
            let matched = try XCTUnwrap(matcher.project(estimate, at: Double(index) * tick, spreadMeters: nil))
            let expected = try XCTUnwrap(projector.project(estimate))
            XCTAssertLessThan(distance(matched.projectedPoint, expected.projectedPoint), 1e-4, "tick \(index)")
            XCTAssertEqual(matcher.lastStatus, .free)
            x += 0.4
        }
    }

    func testMatcherIsDeterministic() throws {
        let (a, _) = try makeMatcher()
        let (b, _) = try makeMatcher()
        var rng = SplitMix64(seed: 5)
        for index in 0..<200 {
            let estimate = SIMD2<Float>(Float(28 + rng.nextUnit() * 8), Float(54 + rng.nextUnit() * 7))
            let ra = a.project(estimate, at: Double(index) * tick, spreadMeters: nil)
            let rb = b.project(estimate, at: Double(index) * tick, spreadMeters: nil)
            XCTAssertEqual(ra?.projectedPoint, rb?.projectedPoint)
            XCTAssertEqual(a.lastStatus, b.lastStatus)
        }
    }

    func testWalkableProjectorConformsAndIgnoresTimeAndSpread() throws {
        let graph = try makeGraph()
        let projector = WalkableProjector(graph: graph)
        let seam: any WalkableProjecting = projector
        let estimate = SIMD2<Float>(33.5, 57.6)
        XCTAssertEqual(seam.project(estimate, at: 123, spreadMeters: 9)?.projectedPoint, projector.project(estimate)?.projectedPoint)
        XCTAssertNil(seam.mapMatchStatus)
    }
}
