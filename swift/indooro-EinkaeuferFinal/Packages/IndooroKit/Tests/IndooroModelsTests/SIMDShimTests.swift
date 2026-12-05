import XCTest
import IndooroModels
#if canImport(simd)
import simd
#endif

/// The shim maths (`PortableSIMD`) is compiled everywhere. On Apple platforms it is compared with the
/// system `simd` module; on Linux the global `simd_*` functions are the shim itself.
final class SIMDShimTests: XCTestCase {
    func testExactValuesFloat() {
        XCTAssertEqual(PortableSIMD.length(SIMD2<Float>(3, 4)), 5)
        XCTAssertEqual(PortableSIMD.lengthSquared(SIMD2<Float>(3, 4)), 25)
        XCTAssertEqual(PortableSIMD.dot(SIMD2<Float>(1, 2), SIMD2<Float>(3, 4)), 11)
        XCTAssertEqual(PortableSIMD.normalize(SIMD2<Float>(0, 2)), SIMD2<Float>(0, 1))
    }

    func testExactValuesDouble() {
        XCTAssertEqual(PortableSIMD.length(SIMD2<Double>(3, 4)), 5)
        XCTAssertEqual(PortableSIMD.lengthSquared(SIMD2<Double>(3, 4)), 25)
        XCTAssertEqual(PortableSIMD.dot(SIMD2<Double>(1, 2), SIMD2<Double>(3, 4)), 11)
        XCTAssertEqual(PortableSIMD.normalize(SIMD2<Double>(0, 2)), SIMD2<Double>(0, 1))
    }

    func testZeroVector() {
        XCTAssertEqual(PortableSIMD.length(SIMD2<Float>(0, 0)), 0)
        XCTAssertEqual(PortableSIMD.lengthSquared(SIMD2<Float>(0, 0)), 0)
        let normalized = PortableSIMD.normalize(SIMD2<Float>(0, 0))
        XCTAssertTrue(normalized.x.isNaN && normalized.y.isNaN)
        XCTAssertEqual(PortableSIMD.length(SIMD2<Double>(0, 0)), 0)
        let normalizedDouble = PortableSIMD.normalize(SIMD2<Double>(0, 0))
        XCTAssertTrue(normalizedDouble.x.isNaN && normalizedDouble.y.isNaN)
    }

    /// The global functions resolve (system module on Apple, shim on Linux) with the same labels and results.
    func testGlobalFunctionsResolve() {
        XCTAssertEqual(simd_length(SIMD2<Float>(3, 4)), 5, accuracy: 1e-6)
        XCTAssertEqual(simd_length_squared(SIMD2<Float>(3, 4)), 25, accuracy: 1e-6)
        XCTAssertEqual(simd_dot(SIMD2<Float>(1, 2), SIMD2<Float>(3, 4)), 11, accuracy: 1e-6)
        XCTAssertEqual(simd_normalize(SIMD2<Float>(0, 2)), SIMD2<Float>(0, 1))
        XCTAssertEqual(simd_length(SIMD2<Double>(3, 4)), 5, accuracy: 1e-12)
        XCTAssertEqual(simd_dot(SIMD2<Double>(1, 2), SIMD2<Double>(3, 4)), 11, accuracy: 1e-12)
    }

    #if canImport(simd)
    func testEquivalenceWithSystemSIMD() {
        var state: UInt64 = 0x1234_5678_9ABC_DEF0
        func next() -> Float {
            // SplitMix64 mapped to -50...50
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Float(Double(z >> 11) / Double(1 << 53)) * 100 - 50
        }
        for _ in 0..<10_000 {
            let a = SIMD2<Float>(next(), next())
            let b = SIMD2<Float>(next(), next())
            let length = simd_length(a)
            if length > 0 {
                XCTAssertLessThan(abs(PortableSIMD.length(a) - length) / length, 1e-6)
            }
            let dot = simd_dot(a, b)
            // Relative to the magnitude of the terms: a dot product near zero cancels catastrophically.
            let scale = max(abs(a.x * b.x) + abs(a.y * b.y), Float.leastNormalMagnitude)
            XCTAssertLessThan(abs(PortableSIMD.dot(a, b) - dot) / scale, 1e-6)
        }
    }
    #endif
}
