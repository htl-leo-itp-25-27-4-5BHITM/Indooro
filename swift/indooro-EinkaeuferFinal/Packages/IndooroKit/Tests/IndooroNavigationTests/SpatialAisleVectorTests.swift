import Foundation
import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Conformance of `SpatialAisles` with the `aisles` and `aisleAt` vectors of `define-spatial-store-model`
/// (`spatial/vectors/*.json`, schema `indooro-spatial-vectors/1`), same selection rules as `SpatialAccessVectorTests`:
/// cases with a layout `boundary` and the known blocking divergences (`spatial/DIVERGENCES.md`) are skipped.
/// Hand-derived and reference-generated vectors, not measurements.
final class SpatialAisleVectorTests: XCTestCase {
    private let knownDivergences: [String: String] = [
        "blocking-types-6x3": "poi blocks in the iOS graph, not in the model",
        "invalid-size-ignored-and-missing-size": "iOS does not ignore non-positive sizes",
    ]

    private func vectorsDirectory() throws -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<12 {
            url.deleteLastPathComponent()
            let candidate = url.appendingPathComponent("spatial/vectors", isDirectory: true)
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        throw XCTSkip("spatial/vectors not found")
    }

    private func aisles(layout: [String: Any], reach: Int) throws -> SpatialAisles? {
        guard let grid = layout["gridSize"] as? [String: Any],
              let rawWidth = (grid["width"] as? NSNumber)?.doubleValue, let rawHeight = (grid["height"] as? NSNumber)?.doubleValue,
              rawWidth.isFinite, rawHeight.isFinite else { return nil }
        let rawElements = try XCTUnwrap(layout["elements"] as? [Any])
        var withIDs = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONSerialization.data(withJSONObject: rawElements)) as? [[String: Any]])
        for index in withIDs.indices { withIDs[index]["id"] = index }
        let elements = try JSONDecoder().decode([LayoutElement].self, from: JSONSerialization.data(withJSONObject: withIDs))
        return SpatialAisles(gridWidth: max(0, Int(rawWidth.rounded(.down))), gridHeight: max(0, Int(rawHeight.rounded(.down))),
                             elements: elements, aisleReach: reach)
    }

    func testAislesMatchTheConformanceVectors() throws {
        let directory = try vectorsDirectory()
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".json") && $0 != "vectors.schema.json" }.sorted()
        var compared = 0
        var pointsCompared = 0
        var skipped: [String] = []
        for file in files {
            let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: directory.appendingPathComponent(file))) as? [String: Any])
            let reach = ((root["params"] as? [String: Any])?["aisleReach"] as? Int) ?? 3
            for entry in try XCTUnwrap(root["cases"] as? [[String: Any]]) {
                let id = try XCTUnwrap(entry["id"] as? String)
                guard let layout = entry["layout"] as? [String: Any], let expected = entry["expected"] as? [String: Any],
                      let wanted = expected["aisles"] as? [[String: Any]] else { continue }
                if layout["boundary"] != nil { skipped.append("\(id): layout boundary"); continue }
                if let reason = knownDivergences[id] { skipped.append("\(id): \(reason)"); continue }
                guard let model = try aisles(layout: layout, reach: reach) else { skipped.append("\(id): grid"); continue }
                XCTAssertEqual(model.segments.count, wanted.count, "\(file) \(id): number of aisles")
                for (actual, want) in zip(model.segments, wanted) {
                    XCTAssertEqual(actual.id, want["id"] as? String, "\(file) \(id): id")
                    XCTAssertEqual(actual.isVertical ? "vertical" : "horizontal", want["orientation"] as? String, "\(file) \(id): orientation")
                    XCTAssertEqual(actual.cellCount, want["cellCount"] as? Int, "\(file) \(id): cellCount")
                    XCTAssertEqual(actual.minWidth, want["minWidth"] as? Int, "\(file) \(id): minWidth")
                    XCTAssertEqual(actual.maxWidth, want["maxWidth"] as? Int, "\(file) \(id): maxWidth")
                    XCTAssertEqual(actual.componentID, want["componentId"] as? String, "\(file) \(id): componentId")
                    XCTAssertEqual(actual.runs.map { [$0.y, $0.x0, $0.x1] }, want["runs"] as? [[Int]], "\(file) \(id): runs")
                }
                for point in expected["aisleAt"] as? [[String: Any]] ?? [] {
                    let xy = try XCTUnwrap(point["point"] as? [Double])
                    let want = point["aisleId"] as? String
                    XCTAssertEqual(model.aisleID(atX: xy[0], y: xy[1]), want, "\(file) \(id): aisleAt \(xy)")
                    pointsCompared += 1
                }
                compared += 1
            }
        }
        print("SPATIAL aisle vectors compared=\(compared) points=\(pointsCompared) skipped=\(skipped)")
        XCTAssertGreaterThanOrEqual(compared, 20)
        XCTAssertGreaterThanOrEqual(pointsCompared, 6)
    }

    func testIntegerLabelsAreOneBasedInListOrderAndZeroOutsideAisles() throws {
        let json = #"[{"id":0,"type":"shelf","x":0,"y":0,"width":2,"height":5},{"id":1,"type":"shelf","x":4,"y":0,"width":2,"height":5}]"#
        let shelves = try JSONDecoder().decode([LayoutElement].self, from: Data(json.utf8))
        let model = SpatialAisles(gridWidth: 6, gridHeight: 5, elements: shelves)
        XCTAssertEqual(model.segments.map(\.id), ["V2_0"])
        XCTAssertEqual(model.label(atX: 2.5, y: 4.5), 1)
        XCTAssertEqual(model.label(atX: 0.5, y: 0.5), 0, "shelf cell")
        XCTAssertEqual(model.label(atX: -1, y: 2), 0, "outside the grid")
        XCTAssertEqual(model.label(atX: .nan, y: 2), 0, "non-finite")
        let lookup = model.lookup
        XCTAssertEqual(lookup(SIMD2<Float>(3.5, 1.5)), 1)
        XCTAssertEqual(lookup(SIMD2<Float>(0.5, 1.5)), 0)
        XCTAssertEqual(SpatialAisles(gridWidth: 6, gridHeight: 5, elements: []).label(atX: 3, y: 2), 0, "open room")
    }

    /// Task 4.1: the session core derives the route aisle set from the spatial model lookup (no synthetic lookup).
    func testSessionCoreRouteAisleSetUsesTheSpatialLookup() throws {
        let json = #"[{"id":0,"type":"shelf","x":0,"y":0,"width":2,"height":12},{"id":1,"type":"shelf","x":4,"y":0,"width":2,"height":12}]"#
        let elements = try JSONDecoder().decode([LayoutElement].self, from: Data(json.utf8))
        let model = SpatialAisles(gridWidth: 6, gridHeight: 12, elements: elements)
        XCTAssertEqual(model.segments.map(\.id), ["V2_0"])
        var core = NavigationSessionCore(
            graph: IndoorGraphBuilder.fromLayout(gridWidth: 6, gridHeight: 12, elements: elements),
            aisleLookup: model.lookup
        )
        core.seedPosition(SIMD2(2.5, 1.5))
        core.startTour(plan: [NavigationStop(id: "A", title: "A", mapPoint: SIMD2(2.5, 10.5))])
        XCTAssertEqual(core.routeAisleSet(), [1])
        XCTAssertEqual(core.aisleLabel(at: SIMD2(3.5, 6.5)), 1)
        XCTAssertEqual(core.aisleLabel(at: SIMD2(0.5, 6.5)), 0)
    }
}
