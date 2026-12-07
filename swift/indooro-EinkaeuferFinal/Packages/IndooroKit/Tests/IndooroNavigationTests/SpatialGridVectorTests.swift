import Foundation
import IndooroModels
import XCTest
@testable import IndooroNavigation

/// A known difference between the iOS graph and a vector (`spatial/DIVERGENCES.md`).
struct SpatialDivergence {
    let field: String
    let reason: String
    /// Section of `spatial/DIVERGENCES.md`, or the pull request that records an undocumented mismatch.
    let reference: String
    /// True only for a case the app cannot decode at all (so no cell comparison is possible). Any other listed case that
    /// stops decoding is a failure, and a flagged case that starts decoding is a stale entry.
    var layoutDoesNotDecode = false
}

/// What `IndoorGraphBuilder.fromLayout` yields for a vector layout, in the vocabulary of the vectors.
struct SpatialDerivedGrid {
    let cols: Int
    let rows: Int
    let blockedRows: [String]
    let components: [(id: String, size: Int, firstCell: [Int])]
}

enum SpatialGridComparison {
    /// Builds the graph through the path of the app (`LayoutGraphSnapshot(revision:layout:)`, design D3) and derives
    /// grid, blocked rows (a cell is `.` exactly when the graph has a node `y * cols + x`) and 4-connected components
    /// over the graph edges (design D4). A side of 0 reports the grid as 0 x 0: the model has no cells below 1.
    static func derive(_ layout: LayoutData) -> SpatialDerivedGrid {
        let snapshot = LayoutGraphSnapshot(revision: 0, layout: layout)
        let empty = snapshot.gridWidth == 0 || snapshot.gridHeight == 0
        let cols = empty ? 0 : snapshot.gridWidth, rows = empty ? 0 : snapshot.gridHeight
        let nodeIDs = Set(snapshot.graph.nodes.map(\.id))
        var blockedRows: [String] = []
        for y in 0..<rows {
            blockedRows.append(String((0..<cols).map { nodeIDs.contains(y * cols + $0) ? "." : "#" }))
        }
        var parent: [Int: Int] = Dictionary(uniqueKeysWithValues: nodeIDs.map { ($0, $0) })
        func find(_ node: Int) -> Int {
            var root = node
            while let next = parent[root], next != root { root = next }
            var current = node
            while let next = parent[current], next != root { parent[current] = root; current = next }
            return root
        }
        for edge in snapshot.graph.edges where parent[edge.from] != nil && parent[edge.to] != nil {
            let a = find(edge.from), b = find(edge.to)
            if a != b { parent[max(a, b)] = min(a, b) }
        }
        var sizes: [Int: Int] = [:]
        for node in nodeIDs { sizes[find(node), default: 0] += 1 }
        // The root of a component is its smallest node id, which is the first cell in row-major order.
        let components = sizes.keys.sorted().enumerated().map { index, root in
            (id: "k\(index)", size: sizes[root] ?? 0, firstCell: [root % max(cols, 1), root / max(cols, 1)])
        }
        return SpatialDerivedGrid(cols: cols, rows: rows, blockedRows: blockedRows, components: components)
    }

    /// Differences of one case as `"<file> <id>: <field>: expected X, got Y"`; empty means the case matches.
    static func differences(_ vector: SpatialVectorCase, expected: [String: Any], derived: SpatialDerivedGrid) -> [String] {
        var result: [String] = []
        let prefix = "\(vector.file) \(vector.id)"
        if let grid = expected["grid"] as? [String: Any] {
            let want = "\(grid["cols"] ?? "?") x \(grid["rows"] ?? "?")"
            let got = "\(derived.cols) x \(derived.rows)"
            if want != got { result.append("\(prefix): grid: expected \(want), got \(got)") }
        }
        if let want = expected["blockedRows"] as? [String], want != derived.blockedRows {
            result.append("\(prefix): blockedRows: expected \(want), got \(derived.blockedRows)")
        }
        if let want = expected["components"] as? [[String: Any]] {
            let wantText = want.map { "\($0["id"] ?? "?"):\($0["size"] ?? "?"):\(($0["firstCell"] as? [Int]) ?? [])" }
            let gotText = derived.components.map { "\($0.id):\($0.size):\($0.firstCell)" }
            if wantText != gotText { result.append("\(prefix): components: expected \(wantText), got \(gotText)") }
        }
        return result
    }

    struct Outcome {
        var compared = 0
        var skipped: [String] = []
        var failures: [String] = []
    }

    /// Design D5/D6: boundary and listed cases are skipped or required to differ; every unlisted difference is a failure.
    static func run(_ cases: [SpatialVectorCase], divergences: [String: SpatialDivergence]) -> Outcome {
        var outcome = Outcome()
        for vector in cases {
            guard let layout = vector.layoutJSON, let expected = vector.expected else {
                outcome.skipped.append("\(vector.id): no inline layout"); continue
            }
            if vector.hasBoundary { outcome.skipped.append("\(vector.id): no outline rule in the iOS graph"); continue }
            let size = layout["gridSize"] as? [String: Any]
            let width = (size?["width"] as? NSNumber)?.doubleValue ?? .nan
            let height = (size?["height"] as? NSNumber)?.doubleValue ?? .nan
            if case .notComparable(let reason) = SpatialVectorFiles.comparableGrid(width: width, height: height) {
                outcome.skipped.append("\(vector.id): \(reason)"); continue
            }
            let derived: SpatialDerivedGrid
            do {
                derived = derive(try SpatialVectorFiles.layoutData(for: vector))
            } catch {
                // A layout the app cannot decode differs from the vector by definition; only a listed case flagged
                // `layoutDoesNotDecode` may be in that state, so a new decode failure of any other case fails.
                if let divergence = divergences[vector.id], divergence.layoutDoesNotDecode {
                    outcome.skipped.append("\(vector.id): \(divergence.field) differs as listed, layout does not decode in the app (\(divergence.reason); \(divergence.reference))")
                } else {
                    outcome.failures.append("\(error)")
                }
                continue
            }
            let differences = Self.differences(vector, expected: expected, derived: derived)
            if let divergence = divergences[vector.id], divergence.layoutDoesNotDecode {
                outcome.failures.append("\(vector.file) \(vector.id): stale divergence entry (layoutDoesNotDecode, \(divergence.reference)): the layout now decodes, remove the flag")
                continue
            }
            if let divergence = divergences[vector.id] {
                if differences.isEmpty {
                    outcome.failures.append("\(vector.file) \(vector.id): stale divergence entry (\(divergence.field), \(divergence.reference)): the case now matches, remove the entry")
                } else {
                    outcome.skipped.append("\(vector.id): \(divergence.field) differs as listed (\(divergence.reason); \(divergence.reference))")
                }
                continue
            }
            outcome.failures.append(contentsOf: differences)
            outcome.compared += 1
        }
        return outcome
    }
}

/// Conformance of the Swift graph build (`IndoorGraphBuilder.fromLayout` through `LayoutGraphSnapshot`) with the vectors of
/// `define-spatial-store-model`: `grid`, `blockedRows`, `components`. `entrances`, `aisles` and `aisleAt` cannot be derived in
/// Swift (no entrance-cell or aisle code); passing this test says nothing about them. Vectors are hand-derived or
/// reference-generated, not measurements. Vector files are never edited from the Swift side.
final class SpatialGridVectorTests: XCTestCase {
    /// Cases whose difference is documented in `spatial/DIVERGENCES.md`; a listed case must still differ.
    static let knownDivergences: [String: SpatialDivergence] = [
        "blocking-types-6x3": SpatialDivergence(field: "blockedRows", reason: "poi blocks in the iOS graph, not in the model", reference: "DIVERGENCES.md section 1"),
    ]

    func testGridBlockedCellsAndComponentsMatchTheConformanceVectors() {
        let cases: [SpatialVectorCase], ignored: [String]
        do {
            (cases, ignored) = try SpatialVectorFiles.modelCases(in: SpatialVectorFiles.directory())
        } catch {
            return XCTFail("\(error)")
        }
        XCTAssertGreaterThanOrEqual(cases.count, SpatialVectorFiles.minimumModelCases, "model cases found")
        let outcome = SpatialGridComparison.run(cases, divergences: Self.knownDivergences)
        for failure in outcome.failures { XCTFail(failure) }
        print(Self.coverageLine(compared: outcome.compared, skipped: outcome.skipped, notModelFiles: ignored))
        XCTAssertGreaterThanOrEqual(outcome.compared, Self.minimumCompared)
        // Exact skip set: a new silent skip (unlisted boundary case, grid cap, non-finite size) or a vanished one fails.
        XCTAssertEqual(Set(outcome.skipped.map { $0.prefix { $0 != ":" } }.map(String.init)), Self.expectedSkippedIDs, "skipped cases")
        XCTAssertEqual(outcome.skipped.count, Self.expectedSkippedIDs.count, "skipped count")
        XCTAssertEqual(outcome.compared + outcome.skipped.count, cases.count, "every model case is compared or skipped")
    }

    /// The one-line coverage report of the run: compared count, skipped cases with reasons, and the vector fields Swift does not derive.
    static func coverageLine(compared: Int, skipped: [String], notModelFiles: [String]) -> String {
        "SPATIAL grid vectors compared=\(compared) skipped=\(skipped) notModelFiles=\(notModelFiles) notDerivableInSwift=[entrances, aisles, aisleAt]"
    }

    /// Scenario "Coverage line": count, skipped list and the not-derivable fields are in the printed text.
    func testCoverageLineStatesCountSkipsAndFieldsSwiftDoesNotDerive() {
        let line = Self.coverageLine(compared: 43, skipped: ["x: no outline rule in the iOS graph"], notModelFiles: ["reachability.json"])
        XCTAssertTrue(line.hasPrefix("SPATIAL grid vectors compared=43 "), line)
        XCTAssertTrue(line.contains("skipped=[\"x: no outline rule in the iOS graph\"]"), line)
        XCTAssertTrue(line.hasSuffix("notDerivableInSwift=[entrances, aisles, aisleAt]"), line)
    }

    /// Measured 2026-12-06: 2 layout `boundary` cases (footprints.json) and the listed divergence `blocking-types-6x3`. Adding a vector with a
    /// `boundary` needs an entry here on purpose.
    static let expectedSkippedIDs: Set<String> = [
        "outside-store-boundary", "boundary-triangle-edge-inclusive", "blocking-types-6x3",
    ]

    func testUndecodableLayoutOfAnUnflaggedListedCaseFails() {
        // A missing coordinate no longer makes a layout undecodable (EP-106); a string coordinate still does.
        let broken: [String: Any] = ["gridSize": ["width": 3, "height": 2], "elements": [["type": "shelf", "x": "a", "y": 0]]]
        let vector = case_("broken", rows: ["...", "..."], layout: broken)
        let unflagged = ["broken": SpatialDivergence(field: "blockedRows", reason: "test", reference: "synthetic")]
        XCTAssertEqual(SpatialGridComparison.run([vector], divergences: unflagged).failures.count, 1)
        XCTAssertEqual(SpatialGridComparison.run([vector], divergences: [:]).failures.count, 1)
        let flagged = ["broken": SpatialDivergence(field: "blockedRows", reason: "test", reference: "synthetic", layoutDoesNotDecode: true)]
        XCTAssertTrue(SpatialGridComparison.run([vector], divergences: flagged).failures.isEmpty)
        let decodes = case_("fine", rows: ["...", "..."], layout: emptyLayout)
        let stale = ["fine": SpatialDivergence(field: "blockedRows", reason: "test", reference: "synthetic", layoutDoesNotDecode: true)]
        XCTAssertTrue(SpatialGridComparison.run([decodes], divergences: stale).failures.first?.contains("stale") == true)
    }

    func testLayoutWithElementWithoutCoordinatesBuildsAGraphWithoutIt() throws {
        let json = #"{"shopName":"T","gridSize":{"width":4,"height":1},"elements":[{"id":1,"type":"shelf","x":1,"y":0,"width":1,"height":1},{"id":2,"type":"shelf","y":0,"width":1,"height":1}]}"#
        let layout = try JSONDecoder().decode(LayoutData.self, from: Data(json.utf8))
        XCTAssertEqual(layout.elements.count, 1)
        XCTAssertEqual(SpatialGridComparison.derive(layout).blockedRows, [".#.."])
    }

    /// Floor for the compared count. Measured 2026-12-06 on Linux (swift:6.2-noble): 46 model cases, 43 compared, 3 skipped
    /// (2 layout `boundary`, 1 listed divergence). Floor = 43 minus an allowance of 2; never below the spec minimum of 25.
    static let minimumCompared = 40

    private func case_(_ id: String, rows: [String], layout: [String: Any]) -> SpatialVectorCase {
        SpatialVectorCase(file: "synthetic.json", id: id, layoutJSON: layout,
                          expected: ["grid": ["cols": 3, "rows": 2], "blockedRows": rows, "components": [["id": "k0", "size": 6, "firstCell": [0, 0]]]],
                          params: [:])
    }

    private let emptyLayout: [String: Any] = ["gridSize": ["width": 3, "height": 2], "elements": []]

    func testStaleDivergenceEntryFails() {
        let matching = case_("matches", rows: ["...", "..."], layout: emptyLayout)
        let listed = ["matches": SpatialDivergence(field: "blockedRows", reason: "test", reference: "synthetic")]
        let outcome = SpatialGridComparison.run([matching], divergences: listed)
        XCTAssertEqual(outcome.failures.count, 1)
        XCTAssertTrue(outcome.failures.first?.contains("stale divergence entry") == true, "\(outcome.failures)")
        XCTAssertTrue(outcome.failures.first?.contains("remove the entry") == true)
    }

    func testListedDivergenceThatStillDiffersPasses() {
        let differing = case_("differs", rows: ["..#", "..."], layout: emptyLayout)
        let listed = ["differs": SpatialDivergence(field: "blockedRows", reason: "test", reference: "synthetic")]
        let outcome = SpatialGridComparison.run([differing], divergences: listed)
        XCTAssertTrue(outcome.failures.isEmpty, "\(outcome.failures)")
        XCTAssertEqual(outcome.compared, 0)
        XCTAssertEqual(outcome.skipped.count, 1)
    }

    func testOneRunReportsAllDifferingCases() {
        let one = case_("first", rows: ["#..", "..."], layout: emptyLayout)
        let two = case_("second", rows: ["...", ".#."], layout: emptyLayout)
        let outcome = SpatialGridComparison.run([one, two], divergences: [:])
        XCTAssertTrue(outcome.failures.contains { $0.contains("synthetic.json first: blockedRows") }, "\(outcome.failures)")
        XCTAssertTrue(outcome.failures.contains { $0.contains("synthetic.json second: blockedRows") }, "\(outcome.failures)")
    }

    func testBoundaryAndUnsafeGridAreSkippedWithAReason() {
        var withBoundary = emptyLayout
        withBoundary["boundary"] = [[0, 0], [3, 0], [3, 2]]
        let huge: [String: Any] = ["gridSize": ["width": 1001, "height": 1000], "elements": []]
        let outcome = SpatialGridComparison.run(
            [case_("b", rows: [], layout: withBoundary), case_("h", rows: [], layout: huge)], divergences: [:])
        XCTAssertTrue(outcome.failures.isEmpty, "\(outcome.failures)")
        XCTAssertEqual(outcome.compared, 0)
        XCTAssertTrue(outcome.skipped.contains("b: no outline rule in the iOS graph"), "\(outcome.skipped)")
        XCTAssertTrue(outcome.skipped.contains { $0.hasPrefix("h:") && $0.contains("EP-104") }, "\(outcome.skipped)")
    }

    func testMissingVectorsDirectoryFailsThroughTheHelper() throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent("indooro-empty-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: empty) }
        XCTAssertThrowsError(try SpatialVectorFiles.directory(override: empty.path)) { error in
            XCTAssertTrue("\(error)".contains(empty.path), "\(error)")
        }
    }
}
