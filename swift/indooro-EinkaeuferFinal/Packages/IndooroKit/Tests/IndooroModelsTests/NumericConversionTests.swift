import XCTest
@testable import IndooroModels

/// fix-layout-decoding-number-overflow D1: total Double-to-integer conversions.
final class NumericConversionTests: XCTestCase {
    private let int64MaxAsDouble = Double(Int.max) // 2^63, itself out of range

    func testIntTruncating() {
        let rows: [(Double, Int?)] = [
            (.nan, nil), (.infinity, nil), (-.infinity, nil),
            (0, 0), (-0.0, 0), (1.5, 1), (-1.5, -1),
            (int64MaxAsDouble, nil), (9.3e18, nil), (-9.3e18, nil),
            (Double(Int.min), Int.min), (1e30, nil), (-1e30, nil),
        ]
        for (value, expected) in rows {
            XCTAssertEqual(NumericConversion.int(truncating: value), expected, "int(truncating: \(value))")
        }
    }

    func testIntRounding() {
        let rows: [(Double, Int?)] = [
            (.nan, nil), (.infinity, nil), (-.infinity, nil),
            (0, 0), (-0.0, 0), (1.5, 2), (-1.5, -2), (1.4, 1),
            (int64MaxAsDouble, nil), (9.3e18, nil), (-9.3e18, nil),
            (Double(Int.min), Int.min), (1e30, nil),
        ]
        for (value, expected) in rows {
            XCTAssertEqual(NumericConversion.int(rounding: value), expected, "int(rounding: \(value))")
        }
    }

    func testInt64Truncating() {
        let rows: [(Double, Int64?)] = [
            (.nan, nil), (.infinity, nil), (-.infinity, nil),
            (0, 0), (-0.0, 0), (1.5, 1), (-1.5, -1),
            (int64MaxAsDouble, nil), (9.3e18, nil), (-9.3e18, nil),
            (Double(Int64.min), Int64.min), (1e30, nil),
        ]
        for (value, expected) in rows {
            XCTAssertEqual(NumericConversion.int64(truncating: value), expected, "int64(truncating: \(value))")
        }
    }

    func testClampedInt() {
        let rows: [(Double, Int)] = [
            (.nan, 0), (.infinity, Int.max), (-.infinity, Int.min),
            (0, 0), (-0.0, 0), (1.5, 1), (-1.5, -1),
            (int64MaxAsDouble, Int.max), (9.3e18, Int.max), (-9.3e18, Int.min),
            (Double(Int.min), Int.min), (1e30, Int.max), (-1e30, Int.min),
        ]
        for (value, expected) in rows {
            XCTAssertEqual(NumericConversion.clampedInt(value), expected, "clampedInt(\(value))")
        }
    }

    func testGridDimension() {
        let rows: [(Double, Int)] = [
            (.nan, 0), (-1, 0), (0, 0), (0.9, 0), (1000, 1000), (1000.5, 1000), (1e300, 1000),
            (.infinity, 1000), (-.infinity, 0),
        ]
        for (value, expected) in rows {
            XCTAssertEqual(NumericConversion.gridDimension(value), expected, "gridDimension(\(value))")
        }
    }
}
