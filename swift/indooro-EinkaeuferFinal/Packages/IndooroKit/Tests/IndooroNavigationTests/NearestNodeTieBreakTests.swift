import XCTest
import IndooroModels
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// `IndoorGraph.nearestNode` must not depend on dictionary iteration order: among nodes whose squared
/// distance differs from the minimum by at most 1e-6 the smallest node id wins.
final class NearestNodeTieBreakTests: XCTestCase {
    private let width = 6
    private let height = 6

    private func emptyGraph() -> IndoorGraph {
        IndoorGraphBuilder.fromLayout(gridWidth: width, gridHeight: height, elements: [])
    }

    private func nodeID(x: Int, y: Int) -> Int { y * width + x }

    func testPointBetweenTwoFreeCellsReturnsSmallerId() throws {
        let graph = emptyGraph()
        // (3.0, 2.5) is exactly between the centres of cells (2,2) and (3,2).
        let node = try XCTUnwrap(graph.nearestNode(to: SIMD2(3.0, 2.5)))
        XCTAssertEqual(node.id, nodeID(x: 2, y: 2))
    }

    func testCornerSharedByFourCellsReturnsSmallestRowMajorId() throws {
        let graph = emptyGraph()
        let node = try XCTUnwrap(graph.nearestNode(to: SIMD2(3.0, 3.0)))
        XCTAssertEqual(node.id, nodeID(x: 2, y: 2))
    }

    func testOriginReturnsFirstCell() throws {
        let graph = emptyGraph()
        let node = try XCTUnwrap(graph.nearestNode(to: SIMD2(0.0, 0.0)))
        XCTAssertEqual(node.id, 0)
    }

    func testSymmetricAisleBetweenTwoShelves() throws {
        // Shelves block columns 1 and 4; the aisle cells x = 2 and x = 3 are symmetric around x = 3.0.
        let json = """
        [
          {"id": 1, "type": "shelf", "x": 1, "y": 0, "width": 1, "height": 6},
          {"id": 2, "type": "shelf", "x": 4, "y": 0, "width": 1, "height": 6}
        ]
        """
        let elements = try JSONDecoder().decode([LayoutElement].self, from: Data(json.utf8))
        let graph = IndoorGraphBuilder.fromLayout(gridWidth: width, gridHeight: height, elements: elements)
        let node = try XCTUnwrap(graph.nearestNode(to: SIMD2(3.0, 3.5)))
        XCTAssertEqual(node.id, nodeID(x: 2, y: 3))
        // A point inside a shelf resolves to the nearest free aisle cell, ties again by id.
        let fromShelf = try XCTUnwrap(graph.nearestNode(to: SIMD2(1.5, 3.5)))
        XCTAssertEqual(fromShelf.id, nodeID(x: 0, y: 3))
    }

    func testStrictlyNearerNodeWinsRegardlessOfId() throws {
        let graph = emptyGraph()
        // 3.2 is closer to the centre 3.5 (cell x = 3, larger id) than to 2.5.
        let node = try XCTUnwrap(graph.nearestNode(to: SIMD2(3.2, 2.5)))
        XCTAssertEqual(node.id, nodeID(x: 3, y: 2))
    }

    func testNodesInsideToleranceResolveToSmallerIdAndOutsideToNearer() throws {
        // Node 7 is nearer by 1e-7 (squared distance difference below 1e-6): the smaller id 3 still wins.
        let nodes = [
            IndoorGraphNode(id: 7, mapPoint: SIMD2(1.0, 0.0), floor: 0),
            IndoorGraphNode(id: 3, mapPoint: SIMD2(-1.0 + 1e-7, 0.0), floor: 0),
        ]
        let graph = IndoorGraph(nodes: nodes, edges: [])
        XCTAssertEqual(graph.nearestNode(to: .zero)?.id, 3)

        // Node 7 is nearer by far more than 1e-6: it wins although its id is larger.
        let far = [
            IndoorGraphNode(id: 7, mapPoint: SIMD2(1.0, 0.0), floor: 0),
            IndoorGraphNode(id: 3, mapPoint: SIMD2(-1.01, 0.0), floor: 0),
        ]
        XCTAssertEqual(IndoorGraph(nodes: far, edges: []).nearestNode(to: .zero)?.id, 7)
    }

    func testRepeatedQueriesAreStable() throws {
        let graph = emptyGraph()
        let ids = (0..<50).map { _ in graph.nearestNode(to: SIMD2(3.0, 3.0))?.id }
        XCTAssertEqual(Set(ids), [nodeID(x: 2, y: 2)])
    }
}
