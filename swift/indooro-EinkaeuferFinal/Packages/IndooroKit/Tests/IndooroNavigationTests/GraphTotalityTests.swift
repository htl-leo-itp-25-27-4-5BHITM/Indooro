import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// `bound-code-built-element-geometry-in-ios-graph`: Graphbau und Zugangszellen brechen fuer keine `Double`- oder
/// `Int`-Eingabe den Prozess ab. Ein Absturz reisst den ganzen Testprozess mit; die Absturzfaelle einzeln mit
/// `--filter` ausfuehren.
final class GraphTotalityTests: XCTestCase {
    private func decodeShelf(rotation: String, decoder: JSONDecoder = JSONDecoder()) throws -> LayoutElement {
        let json = #"{"id":1,"type":"shelf","x":5,"y":5,"width":3,"height":2,"rotation":\#(rotation)}"#
        return try decoder.decode(LayoutElement.self, from: Data(json.utf8))
    }

    private var lenientDecoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return decoder
    }

    private func assertBlocksNothing(_ element: LayoutElement, file: StaticString = #filePath, line: UInt = #line) {
        let graph = IndoorGraphBuilder.fromLayout(gridWidth: 20, gridHeight: 20, elements: [element])
        XCTAssertEqual(graph.nodes.count, 400, file: file, line: line)
        XCTAssertTrue(IndoorGraphBuilder.footprintCells(of: element, gridWidth: 20, gridHeight: 20).isEmpty,
                      file: file, line: line)
        _ = ShelfAccessCells(gridWidth: 20, gridHeight: 20, elements: [element])
    }

    func testRotationInfinityDoesNotCrash() throws {
        for text in ["\"inf\"", "\"-inf\"", "\"nan\""] {
            assertBlocksNothing(try decodeShelf(rotation: text, decoder: lenientDecoder))
        }
    }

    func testGridSizeFromCodeDoesNotCrash() {
        XCTAssertEqual(GridSize(width: 1e300, height: .nan).columns, 1000)
        XCTAssertEqual(GridSize(width: 1e300, height: .nan).rows, 0)
        XCTAssertEqual(GridSize(width: -5, height: -5).columns, 0)
        XCTAssertEqual(GridSize(width: .infinity, height: -.infinity).columns, 1000)
        XCTAssertEqual(GridSize(width: .infinity, height: -.infinity).rows, 0)
        let rows: [(Double, Int)] = [(0, 0), (1, 1), (999.9, 999), (1000, 1000), (1001, 1000)]
        for (value, expected) in rows {
            let size = GridSize(width: value, height: value)
            XCTAssertEqual(size.columns, expected, "columns \(value)")
            XCTAssertEqual(size.rows, expected, "rows \(value)")
        }
    }

    func testIntegerGridOutOfRangeDoesNotCrash() {
        XCTAssertEqual(IndoorGraphBuilder.fromLayout(gridWidth: Int.max, gridHeight: 2, elements: []).nodes.count, 2000)
        XCTAssertEqual(IndoorGraphBuilder.fromLayout(gridWidth: -3, gridHeight: 4, elements: []).nodes.count, 0)
        XCTAssertEqual(IndoorGraphBuilder.fromLayout(gridWidth: 4, gridHeight: Int.min, elements: []).nodes.count, 0)
        XCTAssertTrue(ShelfAccessCells(gridWidth: Int.max, gridHeight: -1, elements: []).targets.isEmpty)
    }

    private static let extremes: [Double] = [
        1e300, -1e300, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, .infinity, -.infinity, .nan,
        2000.5, -2000.5, 9.3e18,
    ]

    func testHugeElementNumbersThroughDoubleCore() {
        func check(_ x: Double, _ y: Double, _ w: Double?, _ h: Double?, _ r: Double?, _ label: String) {
            XCTAssertFalse(IndoorGraphBuilder.hasUsableGeometry(x: x, y: y, width: w, height: h, rotation: r), label)
            XCTAssertTrue(IndoorGraphBuilder.axisAlignedCells(
                x: x, y: y, width: w, height: h, gridWidth: 20, gridHeight: 20).isEmpty, label)
            let rotated = RotatedRectGeometry.blockedCells(
                x: x, y: y, width: w, height: h, rotationDegrees: r ?? 45, gridWidth: 20, gridHeight: 20)
            XCTAssertTrue(rotated.allSatisfy { $0.x >= 0 && $0.x < 20 && $0.y >= 0 && $0.y < 20 }, label)
        }
        for value in Self.extremes {
            check(value, 5, 1, 1, nil, "x \(value)")
            check(5, value, 1, 1, nil, "y \(value)")
            check(5, 5, value, 1, nil, "width \(value)")
            check(5, 5, 1, value, nil, "height \(value)")
        }
        for value in [Double.infinity, -.infinity, .nan, .greatestFiniteMagnitude, -.greatestFiniteMagnitude] {
            XCTAssertFalse(IndoorGraphBuilder.hasUsableGeometry(x: 5, y: 5, width: 1, height: 1, rotation: value),
                           "rotation \(value)")
            let cells = RotatedRectGeometry.blockedCells(
                x: 5, y: 5, width: 1, height: 1, rotationDegrees: value, gridWidth: 20, gridHeight: 20)
            XCTAssertTrue(cells.allSatisfy { $0.x >= 0 && $0.x < 20 && $0.y >= 0 && $0.y < 20 }, "rotation \(value)")
        }
    }

    func testBoundaryValuesAreUsable() {
        for value in [2000.0, -2000.0] {
            XCTAssertTrue(IndoorGraphBuilder.hasUsableGeometry(x: value, y: 5, width: 1, height: 1, rotation: nil))
            XCTAssertTrue(IndoorGraphBuilder.hasUsableGeometry(x: 5, y: value, width: 1, height: 1, rotation: nil))
        }
        XCTAssertTrue(IndoorGraphBuilder.hasUsableGeometry(x: 5, y: 5, width: 2000, height: 2000, rotation: nil))
        for rotation in [1e300, -1e300] {
            XCTAssertTrue(IndoorGraphBuilder.hasUsableGeometry(x: 5, y: 5, width: 1, height: 1, rotation: rotation))
        }
    }

    func testHugeFiniteRotationBuildsInsideGrid() throws {
        let element = try decodeShelf(rotation: "1e300")
        let cells = IndoorGraphBuilder.footprintCells(of: element, gridWidth: 20, gridHeight: 20)
        XCTAssertTrue(cells.allSatisfy { $0.x >= 0 && $0.x < 20 && $0.y >= 0 && $0.y < 20 })
        _ = IndoorGraphBuilder.fromLayout(gridWidth: 20, gridHeight: 20, elements: [element])
    }

    func testFiniteRotationOverflowDecodedByDefaultDecoder() throws {
        for text in ["1.7e308", "-1.7e308"] {
            assertBlocksNothing(try decodeShelf(rotation: text))
        }
    }

    func testDecodeStillRejectsHugeX() throws {
        let json = #"{"id":1,"type":"shelf","x":1e300,"y":5,"width":1,"height":1}"#
        XCTAssertThrowsError(try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))) { error in
            XCTAssertTrue(error is DecodingError)
        }
        let angle = #"{"id":1,"type":"shelf","x":5,"y":5,"width":1,"height":1,"accessAngle":1e300}"#
        let element = try JSONDecoder().decode(LayoutElement.self, from: Data(angle.utf8))
        _ = ShelfAccessCells(gridWidth: 20, gridHeight: 20, elements: [element])
    }
}
