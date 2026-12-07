import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Elemente ohne nutzbare Geometrie (`spatial-store-model`, Requirement "Blocking depends on the element type"):
/// fehlende oder nicht endliche `x`/`y` und vorhandene `width`/`height`, die nicht endlich oder nicht > 0 sind,
/// blockieren nichts, sind kein Ziel und kein Eingang. Eine fehlende Groesse zaehlt als 1.
final class ElementGeometryTests: XCTestCase {
    private func element(
        id: Int64 = 1, type: String = "shelf", x: Double = 5, y: Double = 5,
        width: Double? = nil, height: Double? = nil, rotation: Double? = nil
    ) throws -> LayoutElement {
        var json: [String: Any] = ["id": id, "type": type, "x": x, "y": y]
        if let width { json["width"] = width }
        if let height { json["height"] = height }
        if let rotation { json["rotation"] = rotation }
        return try JSONDecoder().decode(LayoutElement.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func cellCount(_ element: LayoutElement) -> Int {
        IndoorGraphBuilder.footprintCells(of: element, gridWidth: 20, gridHeight: 20).count
    }

    // Golden cell counts of the code before this change, key "width,height,rotation" (nil written as "-"). Positive or
    // absent sizes must not change.
    private static let golden: [String: Int] = [
        "-,-,-": 1,
        "-,-,0.0": 1,
        "-,-,360.0": 1,
        "-,-,45.0": 5,
        "-,0.01,-": 1,
        "-,0.01,0.0": 1,
        "-,0.01,360.0": 1,
        "-,0.01,45.0": 2,
        "-,1.0,-": 1,
        "-,1.0,0.0": 1,
        "-,1.0,360.0": 1,
        "-,1.0,45.0": 5,
        "-,2.5,-": 3,
        "-,2.5,0.0": 3,
        "-,2.5,360.0": 3,
        "-,2.5,45.0": 7,
        "0.01,-,-": 1,
        "0.01,-,0.0": 1,
        "0.01,-,360.0": 1,
        "0.01,-,45.0": 2,
        "0.01,0.01,-": 1,
        "0.01,0.01,0.0": 1,
        "0.01,0.01,360.0": 1,
        "0.01,0.01,45.0": 3,
        "0.01,1.0,-": 1,
        "0.01,1.0,0.0": 1,
        "0.01,1.0,360.0": 1,
        "0.01,1.0,45.0": 2,
        "0.01,2.5,-": 3,
        "0.01,2.5,0.0": 3,
        "0.01,2.5,360.0": 3,
        "0.01,2.5,45.0": 4,
        "1.0,-,-": 1,
        "1.0,-,0.0": 1,
        "1.0,-,360.0": 1,
        "1.0,-,45.0": 5,
        "1.0,0.01,-": 1,
        "1.0,0.01,0.0": 1,
        "1.0,0.01,360.0": 1,
        "1.0,0.01,45.0": 2,
        "1.0,1.0,-": 1,
        "1.0,1.0,0.0": 1,
        "1.0,1.0,360.0": 1,
        "1.0,1.0,45.0": 5,
        "1.0,2.5,-": 3,
        "1.0,2.5,0.0": 3,
        "1.0,2.5,360.0": 3,
        "1.0,2.5,45.0": 7,
        "2.5,-,-": 3,
        "2.5,-,0.0": 3,
        "2.5,-,360.0": 3,
        "2.5,-,45.0": 7,
        "2.5,0.01,-": 3,
        "2.5,0.01,0.0": 3,
        "2.5,0.01,360.0": 3,
        "2.5,0.01,45.0": 4,
        "2.5,1.0,-": 3,
        "2.5,1.0,0.0": 3,
        "2.5,1.0,360.0": 3,
        "2.5,1.0,45.0": 7,
        "2.5,2.5,-": 9,
        "2.5,2.5,0.0": 9,
        "2.5,2.5,360.0": 9,
        "2.5,2.5,45.0": 15,
    ]

    private static func key(_ w: Double?, _ h: Double?, _ r: Double?) -> String {
        func s(_ v: Double?) -> String { v.map { "\($0)" } ?? "-" }
        return "\(s(w)),\(s(h)),\(s(r))"
    }

    func testNonPositiveOrAbsentSizeTable() throws {
        let sizes: [Double?] = [nil, 0, -1, -0.5, 0.01, 1, 2.5]
        let rotations: [Double?] = [nil, 0, 360, 45]
        var seen: [String: Int] = [:]
        for w in sizes {
            for h in sizes {
                for r in rotations {
                    let count = cellCount(try element(width: w, height: h, rotation: r))
                    let key = Self.key(w, h, r)
                    let nonPositive = [w, h].contains { ($0 ?? 1) <= 0 }
                    if nonPositive {
                        XCTAssertEqual(count, 0, "\(key): a present size <= 0 blocks nothing")
                    } else {
                        seen[key] = count
                        if let want = Self.golden[key] { XCTAssertEqual(count, want, "\(key): golden count") }
                    }
                }
            }
        }
        XCTAssertEqual(Set(seen.keys), Set(Self.golden.keys), "golden table covers every usable combination")
    }

    func testExemptTypesStayExempt() throws {
        for type in ["beacon", "entrance", "anchor"] {
            XCTAssertTrue(cellCount(try element(type: type, width: 0, height: 1)).isZero, type)
            XCTAssertTrue(cellCount(try element(type: type, width: 2, height: 2)).isZero, type)
        }
    }

    func testNonFiniteGeometryIsIgnored() throws {
        // JSON has no NaN token; the decoder is asked to read the strings (cannot happen with the default decoder).
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
        for field in ["x", "y", "width", "height"] {
            for token in ["NaN", "Infinity", "-Infinity"] {
                var json: [String: String] = ["id": "1", "type": "\"shelf\"", "x": "5", "y": "5", "width": "2", "height": "2"]
                json[field] = "\"\(token)\""
                let text = "{" + json.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",") + "}"
                // With the decode-time bounds of EP-104 (`fix-layout-decoding-number-overflow`) the decoder already rejects a
                // non-finite number; then no such element can reach the graph and there is nothing left to guard. Without
                // them the element decodes and `hasUsableGeometry` must ignore it (no trap in `Int(ceil(.nan))`).
                let decoded: LayoutElement
                do { decoded = try decoder.decode(LayoutElement.self, from: Data(text.utf8)) } catch is DecodingError { continue }
                XCTAssertFalse(IndoorGraphBuilder.hasUsableGeometry(decoded), "\(field)=\(token)")
                XCTAssertTrue(IndoorGraphBuilder.footprintCells(of: decoded, gridWidth: 20, gridHeight: 20).isEmpty, "\(field)=\(token)")
            }
        }
        XCTAssertTrue(IndoorGraphBuilder.hasUsableGeometry(try element(width: nil, height: nil)))
    }

    func testZeroWidthShelfDoesNotCutAnAisle() throws {
        func graph(width: Double) throws -> IndoorGraph {
            IndoorGraphBuilder.fromLayout(gridWidth: 5, gridHeight: 3, elements: [try element(x: 2, y: 1, width: width, height: 1)])
        }
        let open = try graph(width: 0)
        XCTAssertEqual(open.nodes.count, 15)
        let route = try XCTUnwrap(open.shortestRoute(from: SIMD2<Float>(0.5, 1.5), to: SIMD2<Float>(4.5, 1.5), turnPenalty: 0))
        XCTAssertEqual(route.totalCost, 4, accuracy: 1e-4)
        XCTAssertEqual(try graph(width: 1).nodes.count, 14, "control: width 1 blocks the cell")
    }

    func testAccessCellsSkipInvalidShelves() throws {
        let elements = [
            try element(id: 0, x: 1, y: 0, width: 0, height: 1),
            try element(id: 1, x: 3, y: 0),
        ]
        let access = ShelfAccessCells(gridWidth: 6, gridHeight: 1, elements: elements)
        XCTAssertEqual(access.targets.map(\.elementIndex), [1])
        XCTAssertNil(access.access(forElementID: 0))
    }

    func testEntranceWithoutUsableGeometryIsNotSnapped() throws {
        let shelf = try element(id: 0, x: 3, y: 0)
        func reachable(entranceWidth: Double) throws -> Bool {
            let entrance = try element(id: 1, type: "entrance", x: 0, y: 0, width: entranceWidth, height: 1)
            let access = ShelfAccessCells(gridWidth: 6, gridHeight: 1, elements: [shelf, entrance])
            return try XCTUnwrap(access.targets.first).reachable
        }
        XCTAssertTrue(try reachable(entranceWidth: 1))
        XCTAssertFalse(try reachable(entranceWidth: 0))
    }

    func testUnreachableShelvesSkipsInvalidElements() throws {
        // Ring aus 1x1-Regalen um (10...14, 10...14); das Innenregal liegt im geschlossenen Ring.
        func report(innerWidth: Double) throws -> [Int64] {
            let entrance = try element(id: 1, type: "entrance", x: 0, y: 0, width: 1, height: 1)
            var elements = [entrance]
            var nextID: Int64 = 100
            for x in 10...14 {
                for y in 10...14 where x == 10 || x == 14 || y == 10 || y == 14 {
                    elements.append(try element(id: nextID, x: Double(x), y: Double(y), width: 1, height: 1))
                    nextID += 1
                }
            }
            elements.append(try element(id: 50, x: 12, y: 12, width: innerWidth, height: 1))
            let graph = IndoorGraphBuilder.fromLayout(gridWidth: 40, gridHeight: 30, elements: elements)
            let origin = try XCTUnwrap(IndoorGraph.entrancePoint(in: elements))
            return graph.unreachableShelves(in: elements, from: origin).map(\.id)
        }
        // The ring shelves are listed too (their own cells are blocked); only the inner shelf is of interest.
        XCTAssertTrue(try report(innerWidth: 1).contains(50))
        XCTAssertFalse(try report(innerWidth: 0).contains(50))
    }
}

extension ElementGeometryTests {
    /// Breite 2000 bei (0, 0) auf 20 x 20: genau die 400 Gitterzellen, nichts ausserhalb.
    func testWidth2000AtOriginBlocksOnlyGridCells() throws {
        let json = #"{"id":1,"type":"shelf","x":0,"y":0,"width":2000,"height":2000}"#
        let element = try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))
        let cells = IndoorGraphBuilder.footprintCells(of: element, gridWidth: 20, gridHeight: 20)
        XCTAssertEqual(cells.count, 400)
        XCTAssertTrue(cells.allSatisfy { $0.x >= 0 && $0.x < 20 && $0.y >= 0 && $0.y < 20 })
    }
}

private extension Int {
    var isZero: Bool { self == 0 }
}
