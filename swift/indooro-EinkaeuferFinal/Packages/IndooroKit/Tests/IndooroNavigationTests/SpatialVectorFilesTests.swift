import Foundation
import XCTest
@testable import IndooroNavigation

/// Tests of the shared locator and decoder for `spatial/vectors` (`SpatialVectorFiles`). Every test works in its own
/// temporary directory and passes the override as an argument; the process environment is never changed.
final class SpatialVectorFilesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        for url in created { try? FileManager.default.removeItem(at: url) }
        created = []
        super.tearDown()
    }

    private func makeDirectory(files: [String: String]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("indooro-vectors-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        created.append(url)
        for (name, text) in files { try text.write(to: url.appendingPathComponent(name), atomically: true, encoding: .utf8) }
        return url
    }

    private let modelFile = """
    {"schema": "indooro-spatial-vectors/1", "params": {"entranceSnapMaxMeters": 2.0}, "cases": [
      {"id": "a", "layout": {"gridSize": {"width": 3, "height": 2}, "elements": [{"type": "shelf", "x": 1, "y": 0}, {"type": "entrance", "x": 0, "y": 1}]},
       "expected": {"grid": {"cols": 3, "rows": 2}}},
      {"id": "b", "layout": {"gridSize": {"width": 2, "height": 2}, "boundary": [[0, 0], [2, 0], [2, 2]], "elements": []}, "expected": {}},
      {"id": "c", "source": "somewhere.json", "expected": {}}
    ]}
    """

    func testOverrideDirectoryWinsOverFilePath() throws {
        let dir = try makeDirectory(files: ["one.json": modelFile])
        let found = try SpatialVectorFiles.directory(override: dir.path, filePath: #filePath)
        XCTAssertEqual(found.standardizedFileURL.path, dir.standardizedFileURL.path)
    }

    func testEmptyOverrideDirectoryFailsAndNamesThePath() throws {
        let dir = try makeDirectory(files: [:])
        XCTAssertThrowsError(try SpatialVectorFiles.directory(override: dir.path, filePath: #filePath)) { error in
            XCTAssertTrue("\(error)".contains(dir.path), "message must name the directory: \(error)")
            XCTAssertTrue("\(error)".contains(SpatialVectorFiles.environmentKey), "message must name the override: \(error)")
        }
    }

    func testMissingOverrideDirectoryDoesNotFallBackToFilePath() throws {
        let missing = "/nonexistent-indooro-vectors-\(UUID().uuidString)"
        XCTAssertThrowsError(try SpatialVectorFiles.directory(override: missing, filePath: #filePath)) { error in
            XCTAssertTrue("\(error)".contains(missing), "\(error)")
        }
    }

    func testDefaultLocationFindsTheRepositoryVectors() throws {
        let dir = try SpatialVectorFiles.directory(override: nil, filePath: #filePath)
        let (cases, _) = try SpatialVectorFiles.modelCases(in: dir)
        XCTAssertGreaterThanOrEqual(cases.count, SpatialVectorFiles.minimumModelCases)
    }

    func testFilePathWithoutAnyVectorsDirectoryFails() {
        XCTAssertThrowsError(try SpatialVectorFiles.directory(override: nil, filePath: "/nonexistent-root/a/b/Test.swift"))
    }

    func testOnlyModelSchemaFilesAreModelFiles() throws {
        let dir = try makeDirectory(files: [
            "model.json": modelFile,
            "reachability.json": #"{"schema": "indooro-reachability-vectors/1", "cases": [{"id": "r"}]}"#,
            "route-order.json": #"{"schema": "indooro-route-order-vectors/1", "cases": [{"id": "o"}]}"#,
            "vectors.schema.json": #"{"$schema": "https://json-schema.org/draft/2020-12/schema"}"#,
            "README.md": "not json",
        ])
        let (cases, ignored) = try SpatialVectorFiles.modelCases(in: dir)
        XCTAssertEqual(cases.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(ignored.sorted(), ["reachability.json", "route-order.json", "vectors.schema.json"])
        XCTAssertTrue(cases.allSatisfy { $0.file == "model.json" })
    }

    func testBoundaryAndMissingLayoutAreFlagged() throws {
        let dir = try makeDirectory(files: ["model.json": modelFile])
        let (cases, _) = try SpatialVectorFiles.modelCases(in: dir)
        XCTAssertEqual(cases.map(\.hasBoundary), [false, true, false])
        XCTAssertNil(cases[2].layoutJSON)
        XCTAssertEqual(cases[0].params["entranceSnapMaxMeters"] as? Double, 2.0)
    }

    func testUnparseableModelFileFailsWithTheFileName() throws {
        let dir = try makeDirectory(files: ["broken.json": "{ not json"])
        XCTAssertThrowsError(try SpatialVectorFiles.modelCases(in: dir)) { error in
            XCTAssertTrue("\(error)".contains("broken.json"), "\(error)")
        }
    }

    func testElementIDsAreTheArrayIndex() throws {
        let dir = try makeDirectory(files: ["model.json": modelFile])
        let (cases, _) = try SpatialVectorFiles.modelCases(in: dir)
        let layout = try SpatialVectorFiles.layoutData(for: cases[0])
        XCTAssertEqual(layout.elements.map(\.id), [0, 1])
        XCTAssertEqual(layout.elements.map(\.type), ["shelf", "entrance"])
    }

    func testGridSizeComparability() {
        XCTAssertEqual(SpatialVectorFiles.comparableGrid(width: 5.7, height: 4.2), .comparable)
        XCTAssertEqual(SpatialVectorFiles.comparableGrid(width: 0.9, height: 3), .comparable)
        for (w, h) in [(Double.nan, 3.0), (3.0, .infinity), (-1.0, 3.0), (3.0, -0.5)] {
            guard case .notComparable(let reason) = SpatialVectorFiles.comparableGrid(width: w, height: h) else {
                return XCTFail("\(w) x \(h) must not be comparable")
            }
            XCTAssertFalse(reason.isEmpty)
        }
        guard case .notComparable(let reason) = SpatialVectorFiles.comparableGrid(width: 1001, height: 1000) else {
            return XCTFail("a grid of a million cells must not be built in a unit test")
        }
        XCTAssertTrue(reason.contains("EP-104"), reason)
    }
}
