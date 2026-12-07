import Foundation
import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects D6 (spec "Route destination uses the shelf access cell"): a shelf stop routes to its
/// access cell, the shelf centre stays the map point, and a shelf without access cell is unreachable. Synthetic layouts.
final class AccessCellRouteTests: XCTestCase {
    private func elements(_ json: String) throws -> [LayoutElement] {
        try JSONDecoder().decode([LayoutElement].self, from: Data(json.utf8))
    }

    /// 9 x 7 grid, free cells on both long sides of the shelf (2...6, 3), `accessAngle` 180 = south side.
    private func southAccessLayout(angle: Double?) throws -> [LayoutElement] {
        let angleField = angle.map { ", \"accessAngle\": \($0)" } ?? ""
        return try elements("""
        [
          {"id": 1, "type": "entrance", "x": 0, "y": 0},
          {"id": 7, "type": "shelf", "x": 2, "y": 3, "width": 5, "height": 1\(angleField)}
        ]
        """)
    }

    func testAccessAngleSelectsTheSouthSide() throws {
        let layout = try southAccessLayout(angle: 180)
        let access = ShelfAccessCells(gridWidth: 9, gridHeight: 7, elements: layout)
        let cell = try XCTUnwrap(access.access(forElementID: 7))
        XCTAssertEqual(cell.cell?.y, 4, "south side = row below the shelf")
        XCTAssertTrue(cell.reachable)
        XCTAssertEqual(cell.nodeID, 4 * 9 + (cell.cell?.x ?? -1))

        // A route from a point north of the shelf ends in a cell on the south side.
        let graph = IndoorGraphBuilder.fromLayout(gridWidth: 9, gridHeight: 7, elements: layout)
        let target = try XCTUnwrap(access.accessPoint(forElementID: 7))
        let route = try XCTUnwrap(graph.shortestRoute(from: SIMD2(4.5, 1.5), to: target, floor: 0, turnPenalty: 0))
        XCTAssertEqual(try XCTUnwrap(route.polyline.last).y, 4.5, accuracy: 1e-6)
    }

    func testWithoutAccessAngleTheNorthSideOfALongShelfIsAlsoCandidate() throws {
        let layout = try southAccessLayout(angle: nil)
        let access = ShelfAccessCells(gridWidth: 9, gridHeight: 7, elements: layout)
        let cell = try XCTUnwrap(access.access(forElementID: 7))
        // Long sides (top and bottom) are preferred; both rows 2 and 4 are candidates, ties go to the smaller node id.
        XCTAssertEqual(cell.candidateCount, 10)
        XCTAssertEqual(cell.cell?.y, 2)
    }

    func testStopKeepsTheShelfCentreAsMapPointAndRoutesToTheAccessCell() throws {
        let layout = try southAccessLayout(angle: 180)
        let access = ShelfAccessCells(gridWidth: 9, gridHeight: 7, elements: layout)
        let graph = IndoorGraphBuilder.fromLayout(gridWidth: 9, gridHeight: 7, elements: layout)
        let centre = SIMD2<Float>(4.5, 3.5)
        let target = try XCTUnwrap(access.accessPoint(forElementID: 7))
        let stop = NavigationStop(id: "s", title: "Regal", mapPoint: centre, routeTarget: target)
        XCTAssertEqual(stop.mapPoint, centre)
        XCTAssertEqual(stop.routeEndpoint, target)

        var core = NavigationSessionCore(graph: graph)
        core.seedPosition(SIMD2(4.5, 1.5))
        core.startTour(plan: [stop])
        let end = try XCTUnwrap(core.activeRoute?.points.last)
        XCTAssertEqual(end.y, 4.5, accuracy: 1e-6, "route ends on the south side, not at the blocked shelf centre")
        XCTAssertEqual(core.activeStop?.mapPoint, centre)
    }

    func testShelfWithoutAccessCellIsUnreachable() throws {
        // Shelf fully enclosed by other blocking cells (walls on all eight neighbours).
        let layout = try elements("""
        [
          {"id": 1, "type": "entrance", "x": 8, "y": 6},
          {"id": 20, "type": "wall", "x": 2, "y": 2, "width": 3, "height": 3},
          {"id": 21, "type": "shelf", "x": 3, "y": 3, "width": 1, "height": 1}
        ]
        """)
        let access = ShelfAccessCells(gridWidth: 9, gridHeight: 7, elements: layout)
        let cell = try XCTUnwrap(access.access(forElementID: 21))
        XCTAssertNil(cell.cell)
        XCTAssertNil(access.accessNode(forElementID: 21))
        XCTAssertFalse(cell.reachable)
        XCTAssertEqual(access.unreachableElementIDs, [21])
        XCTAssertNil(access.access(forElementID: 20), "a wall is never a target")
    }

    func testShelfBehindAWallIsReportedUnreachableFromTheEntrance() throws {
        let layout = try elements("""
        [
          {"id": 1, "type": "entrance", "x": 0, "y": 0},
          {"id": 20, "type": "wall", "x": 4, "y": 0, "width": 1, "height": 7},
          {"id": 21, "type": "shelf", "x": 6, "y": 3, "width": 2, "height": 1}
        ]
        """)
        let access = ShelfAccessCells(gridWidth: 9, gridHeight: 7, elements: layout)
        let cell = try XCTUnwrap(access.access(forElementID: 21))
        XCTAssertFalse(cell.reachable)
        XCTAssertNotNil(cell.cell, "an access cell on the far side still exists, reachable is false")
    }
}
