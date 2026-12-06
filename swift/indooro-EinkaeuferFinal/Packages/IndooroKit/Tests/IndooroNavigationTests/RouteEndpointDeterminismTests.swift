import Foundation
import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects task 8.3 (D13): the same route request yields the same start and destination node
/// whatever the insertion order of the graph nodes. The `nearestNode` tie-break itself is EP-01
/// (`port-navigation-core-to-linux`, merged); this test pins the end-to-end effect for route endpoints.
final class RouteEndpointDeterminismTests: XCTestCase {
    private func shuffled(_ nodes: [IndoorGraphNode], seed: UInt64) -> [IndoorGraphNode] {
        var state = seed &+ 0x9E3779B97F4A7C15
        func next() -> UInt64 {
            state = state &+ 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
        var result = nodes
        for index in stride(from: result.count - 1, to: 0, by: -1) {
            result.swapAt(index, Int(next() % UInt64(index + 1)))
        }
        return result
    }

    func testRouteEndpointsDoNotDependOnNodeInsertionOrder() throws {
        let base = IndoorGraphBuilder.fromLayout(gridWidth: 8, gridHeight: 6, elements: [])
        let nodes = base.nodes.sorted { $0.id < $1.id }
        let edges = base.edges.sorted { $0.id < $1.id }
        // Both points lie exactly between cell centres (ties) so that the tie-break decides.
        let start = SIMD2<Float>(2.0, 1.5)
        let destination = SIMD2<Float>(6.0, 4.5)

        var pairs = Set<String>()
        var polylines = Set<[SIMD2<Float>]>()
        for run in 0..<20 {
            let graph = IndoorGraph(nodes: shuffled(nodes, seed: UInt64(run)), edges: edges.reversed().enumerated().map { $0.element })
            let startNode = try XCTUnwrap(graph.nearestNode(to: start))
            let endNode = try XCTUnwrap(graph.nearestNode(to: destination))
            pairs.insert("\(startNode.id)-\(endNode.id)")
            let route = try XCTUnwrap(graph.shortestRoute(from: start, to: destination, floor: 0, turnPenalty: 1.5))
            polylines.insert(route.polyline)
        }
        XCTAssertEqual(pairs.count, 1, "start/destination node pair must not depend on insertion order: \(pairs)")
        XCTAssertEqual(polylines.count, 1, "the route must not depend on insertion order")
    }
}
