import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// map-matching D6: `IndoorGraph.distances(from:maxCost:)` (bounded multi-source Dijkstra).
final class IndoorGraphBoundedDistanceTests: XCTestCase {
    /// 10 nodes in a row, 1 m edges, node ids 0...9, edge ids 100...108.
    private func corridor() -> IndoorGraph {
        var nodes: [IndoorGraphNode] = []
        var edges: [IndoorGraphEdge] = []
        for index in 0..<10 {
            nodes.append(IndoorGraphNode(id: index, mapPoint: SIMD2<Float>(Float(index), 0), floor: 0))
        }
        for index in 0..<9 {
            let from = SIMD2<Float>(Float(index), 0)
            let to = SIMD2<Float>(Float(index + 1), 0)
            edges.append(IndoorGraphEdge(id: 100 + index, from: index, to: index + 1, polyline: [from, to], type: .corridor, cost: 1))
        }
        return IndoorGraph(nodes: nodes, edges: edges)
    }

    func testCutOffKeepsOnlyNodesWithinMaxCost() {
        let result = corridor().distances(from: [(nodeID: 0, cost: 0.3)], maxCost: 3.0)
        XCTAssertEqual(Set(result.keys), [0, 1, 2])
        XCTAssertEqual(result[0] ?? -1, 0.3, accuracy: 1e-5)
        XCTAssertEqual(result[1] ?? -1, 1.3, accuracy: 1e-5)
        XCTAssertEqual(result[2] ?? -1, 2.3, accuracy: 1e-5)
    }

    func testTwoSourcesGiveTheMinimum() {
        let result = corridor().distances(from: [(nodeID: 0, cost: 0.2), (nodeID: 4, cost: 0.5)], maxCost: 3.0)
        XCTAssertEqual(result[2] ?? -1, 2.2, accuracy: 1e-5)
        XCTAssertEqual(result[3] ?? -1, 1.5, accuracy: 1e-5)
        XCTAssertEqual(result[1] ?? -1, 1.2, accuracy: 1e-5)
        XCTAssertEqual(result[4] ?? -1, 0.5, accuracy: 1e-5)
    }

    func testUnknownSourceIDsAreIgnored() {
        let result = corridor().distances(from: [(nodeID: 99, cost: 0), (nodeID: 9, cost: 0.1)], maxCost: 1.5)
        XCTAssertEqual(Set(result.keys), [9, 8])
        XCTAssertTrue(corridor().distances(from: [(nodeID: 99, cost: 0)], maxCost: 5).isEmpty)
    }

    func testNoNodeAboveMaxCostIsReturned() {
        let result = corridor().distances(from: [(nodeID: 5, cost: 0)], maxCost: 2.5)
        XCTAssertTrue(result.values.allSatisfy { $0 <= 2.5 })
        XCTAssertEqual(Set(result.keys), [3, 4, 5, 6, 7])
    }

    func testEqualCostFromTwoParentsIsDeterministic() {
        // Diamond: 0 -> 1 -> 3 and 0 -> 2 -> 3 with equal costs.
        let nodes = [
            IndoorGraphNode(id: 0, mapPoint: SIMD2<Float>(0, 0), floor: 0),
            IndoorGraphNode(id: 1, mapPoint: SIMD2<Float>(1, 1), floor: 0),
            IndoorGraphNode(id: 2, mapPoint: SIMD2<Float>(1, -1), floor: 0),
            IndoorGraphNode(id: 3, mapPoint: SIMD2<Float>(2, 0), floor: 0)
        ]
        func edge(_ id: Int, _ a: Int, _ b: Int) -> IndoorGraphEdge {
            IndoorGraphEdge(id: id, from: a, to: b, polyline: [nodes[a].mapPoint, nodes[b].mapPoint], type: .corridor, cost: 1.5)
        }
        let graph = IndoorGraph(nodes: nodes, edges: [edge(10, 0, 1), edge(11, 0, 2), edge(12, 1, 3), edge(13, 2, 3)])
        let first = graph.distances(from: [(nodeID: 0, cost: 0)], maxCost: 10)
        for _ in 0..<20 {
            XCTAssertEqual(graph.distances(from: [(nodeID: 0, cost: 0)], maxCost: 10), first)
        }
        XCTAssertEqual(first[3] ?? -1, 3.0, accuracy: 1e-5)
    }

    func testDistancesFromNodeIDIsUnchanged() {
        let result = corridor().distances(fromNodeID: 2)
        let expected: [Int: Float] = [0: 2, 1: 1, 2: 0, 3: 1, 4: 2, 5: 3, 6: 4, 7: 5, 8: 6, 9: 7]
        XCTAssertEqual(result.count, expected.count)
        for (node, cost) in expected {
            XCTAssertEqual(result[node] ?? -1, cost, accuracy: 1e-5)
        }
    }
}
