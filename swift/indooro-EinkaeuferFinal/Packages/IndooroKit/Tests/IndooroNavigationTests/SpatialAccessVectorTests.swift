import Foundation
import IndooroModels
import XCTest
@testable import IndooroNavigation

/// Conformance of `ShelfAccessCells` with the vectors of `define-spatial-store-model` (`spatial/vectors/*.json`,
/// schema `indooro-spatial-vectors/1`): the `targets` of every case without a layout `boundary`, except the cases listed
/// as known divergences of the iOS graph in `spatial/DIVERGENCES.md` (poi does not block in the model, invalid sizes are
/// ignored in the model). Hand-derived and reference-generated vectors, not measurements.
final class SpatialAccessVectorTests: XCTestCase {
    /// Cases that exercise a documented iOS divergence (`spatial/DIVERGENCES.md` sections 1 and 2).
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

    func testAccessCellsMatchTheConformanceVectors() throws {
        let directory = try vectorsDirectory()
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".json") && $0 != "vectors.schema.json" }
            .sorted()
        var compared = 0
        var skipped: [String] = []
        for file in files {
            let data = try Data(contentsOf: directory.appendingPathComponent(file))
            let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let params = root["params"] as? [String: Any]
            let snap = (params?["entranceSnapMaxMeters"] as? Double) ?? 2.0
            for entry in try XCTUnwrap(root["cases"] as? [[String: Any]]) {
                let id = try XCTUnwrap(entry["id"] as? String)
                // Cases of `real-layouts.json` name a `source` file instead of an inline layout: not compared here.
                guard let layout = entry["layout"] as? [String: Any], let expected = entry["expected"] as? [String: Any],
                      let targets = expected["targets"] as? [[String: Any]] else { continue }
                if layout["boundary"] != nil { skipped.append("\(id): layout boundary"); continue }
                if let reason = knownDivergences[id] { skipped.append("\(id): \(reason)"); continue }
                // Vector grids may be fractional (5.7 x 4.2): the model uses floor, like the iOS truncation (DIVERGENCES.md section 4).
                guard let grid = layout["gridSize"] as? [String: Any],
                      let rawWidth = (grid["width"] as? NSNumber)?.doubleValue, let rawHeight = (grid["height"] as? NSNumber)?.doubleValue,
                      rawWidth.isFinite, rawHeight.isFinite else {
                    skipped.append("\(id): grid size missing or not finite"); continue
                }
                let width = max(0, Int(rawWidth.rounded(.down))), height = max(0, Int(rawHeight.rounded(.down)))
                let rawElements = try XCTUnwrap(layout["elements"] as? [Any])
                let elementData = try JSONSerialization.data(withJSONObject: rawElements)
                // Vector elements carry no `id`; assign the array index so that results can be matched.
                var withIDs = try XCTUnwrap(JSONSerialization.jsonObject(with: elementData) as? [[String: Any]])
                for index in withIDs.indices { withIDs[index]["id"] = index }
                let elements = try JSONDecoder().decode([LayoutElement].self, from: JSONSerialization.data(withJSONObject: withIDs))
                let access = ShelfAccessCells(gridWidth: width, gridHeight: height, elements: elements, entranceSnapMaxMeters: snap)
                XCTAssertEqual(access.targets.count, targets.count, "\(file) \(id): number of targets")
                for (actual, want) in zip(access.targets, targets) {
                    XCTAssertEqual(actual.elementIndex, want["index"] as? Int, "\(file) \(id): target index")
                    XCTAssertEqual(actual.reachable, want["reachable"] as? Bool, "\(file) \(id): reachable")
                    XCTAssertEqual(actual.candidateCount, want["candidateCount"] as? Int, "\(file) \(id): candidateCount")
                    if let cell = want["accessCell"] as? [Int] {
                        XCTAssertEqual(actual.cell?.x, cell[0], "\(file) \(id): access cell x")
                        XCTAssertEqual(actual.cell?.y, cell[1], "\(file) \(id): access cell y")
                    } else {
                        XCTAssertNil(actual.cell, "\(file) \(id): access cell must be null")
                    }
                }
                compared += 1
            }
        }
        print("SPATIAL access vectors compared=\(compared) skipped=\(skipped)")
        XCTAssertGreaterThanOrEqual(compared, 25)
    }
}
