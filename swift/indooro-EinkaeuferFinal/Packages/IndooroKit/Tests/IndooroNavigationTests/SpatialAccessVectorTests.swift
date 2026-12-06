import Foundation
import IndooroModels
import XCTest
@testable import IndooroNavigation

/// Conformance of `ShelfAccessCells` with the vectors of `define-spatial-store-model` (`spatial/vectors/*.json`,
/// schema `indooro-spatial-vectors/1`): the `targets` of every case without a layout `boundary`, except the cases listed
/// as known divergences of the iOS graph in `spatial/DIVERGENCES.md` (poi does not block in the model). Hand-derived and reference-generated vectors, not measurements.
final class SpatialAccessVectorTests: XCTestCase {
    /// Cases that exercise a documented iOS divergence (`spatial/DIVERGENCES.md` section 1).
    private let knownDivergences: [String: String] = [
        "blocking-types-6x3": "poi blocks in the iOS graph, not in the model",
    ]

    func testAccessCellsMatchTheConformanceVectors() throws {
        let cases: [SpatialVectorCase]
        do {
            cases = try SpatialVectorFiles.modelCases(in: SpatialVectorFiles.directory()).cases
        } catch {
            return XCTFail("\(error)")
        }
        XCTAssertGreaterThanOrEqual(cases.count, SpatialVectorFiles.minimumModelCases, "model cases found")
        var compared = 0
        var skipped: [String] = []
        do {
            for vector in cases {
                let file = vector.file, id = vector.id
                let snap = (vector.params["entranceSnapMaxMeters"] as? Double) ?? 2.0
                // Cases of `real-layouts.json` may name a `source` file instead of an inline layout: not compared here.
                guard let layout = vector.layoutJSON, let expected = vector.expected,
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
                // Decoded like the app does (ids = array index). Elements without `x`/`y` are dropped (EP-106), so an x-less
                // element before a target would shift the target `index`; no vector has one (the count/index asserts fail loudly).
                let elements = try SpatialVectorFiles.layoutData(for: vector).elements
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
        } catch {
            XCTFail("\(error)")
        }
        print("SPATIAL access vectors compared=\(compared) skipped=\(skipped)")
        XCTAssertGreaterThanOrEqual(compared, 25)
        XCTAssertEqual(skipped.map { $0.prefix { $0 != ":" } }.sorted().map(String.init),
                       ["blocking-types-6x3", "boundary-triangle-edge-inclusive", "outside-store-boundary"],
                       "skipped cases: a new silent skip must be listed here")
    }

    /// Scenario "Access-cell runner uses the same locator": both runners resolve the vectors through
    /// `SpatialVectorFiles.directory()` and turn a lookup error into `XCTFail`, never into a skip; the locator itself fails
    /// for a missing directory (SpatialVectorFilesTests, SpatialGridVectorTests::testMissingVectorsDirectoryFailsThroughTheHelper).
    func testBothRunnersUseTheSharedLocatorAndFailInsteadOfSkipping() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for name in ["SpatialAccessVectorTests.swift", "SpatialGridVectorTests.swift"] {
            let source = try String(contentsOf: tests.appendingPathComponent(name), encoding: .utf8)
            XCTAssertTrue(source.contains("try SpatialVectorFiles.modelCases(in: SpatialVectorFiles.directory())"), "\(name) must use the shared locator")
            XCTAssertTrue(source.contains("XCTFail(\"\\(error)\")"), "\(name) must fail on a locator error")
            XCTAssertFalse(source.contains("XCTSkip" + "("), "\(name) must not skip when vectors are missing")
            XCTAssertFalse(source.contains("throw " + "XCTSkip"), "\(name) must not skip when vectors are missing")
        }
        let missing = "/nonexistent-indooro-vectors-\(UUID().uuidString)"
        XCTAssertThrowsError(try SpatialVectorFiles.directory(override: missing)) { error in
            XCTAssertTrue("\(error)".contains(missing), "\(error)")
        }
    }
}
