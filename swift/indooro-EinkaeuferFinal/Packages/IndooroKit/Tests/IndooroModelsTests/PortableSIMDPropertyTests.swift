import IndooroModels
import IndooroPropertyKit
import XCTest

/// G1: algebra of `PortableSIMD` for Float and Double.
///
/// Tolerances are relative and local to this file because the Models tests do not depend on `IndooroNavigationTestKit`
/// (`AssertClose.swift`): Float 1e-5 (same order as the probability class of `TESTING.md`, tighter than the position
/// class), Double 1e-12.
enum PortableSIMDProperties {
    struct Operations<Scalar: SIMDScalar & BinaryFloatingPoint> where Scalar.SIMDMaskScalar: SIMDScalar {
        let length: (SIMD2<Scalar>) -> Scalar
        let lengthSquared: (SIMD2<Scalar>) -> Scalar
        let dot: (SIMD2<Scalar>, SIMD2<Scalar>) -> Scalar
        let normalize: (SIMD2<Scalar>) -> SIMD2<Scalar>
        let tolerance: Scalar
        let draw: (inout SplitMix64) -> Scalar
    }

    static var float: Operations<Float> { Operations<Float>(
        length: { PortableSIMD.length($0) }, lengthSquared: { PortableSIMD.lengthSquared($0) },
        dot: { PortableSIMD.dot($0, $1) }, normalize: { PortableSIMD.normalize($0) },
        tolerance: 1e-5, draw: { Float($0.nextDouble(in: -200...200)) }
    ) }
    static var double: Operations<Double> { Operations<Double>(
        length: { PortableSIMD.length($0) }, lengthSquared: { PortableSIMD.lengthSquared($0) },
        dot: { PortableSIMD.dot($0, $1) }, normalize: { PortableSIMD.normalize($0) },
        tolerance: 1e-12, draw: { $0.nextDouble(in: -200...200) }
    ) }

    static func check<Scalar>(_ ops: Operations<Scalar>, _ rng: inout SplitMix64) -> String? {
        let eps = ops.tolerance
        let a = SIMD2<Scalar>(ops.draw(&rng), ops.draw(&rng))
        let b = SIMD2<Scalar>(ops.draw(&rng), ops.draw(&rng))
        let k = ops.draw(&rng) / 20
        let lengthA = ops.length(a), lengthB = ops.length(b)
        if !(lengthA >= 0) { return "length(\(a)) = \(lengthA)" }
        let squared = ops.lengthSquared(a)
        if abs(lengthA * lengthA - squared) > eps * max(squared, 1) { return "length^2 \(lengthA * lengthA) vs lengthSquared \(squared) for \(a)" }
        if ops.dot(a, b) != ops.dot(b, a) { return "dot not symmetric for \(a), \(b)" }
        if abs(ops.dot(a, b)) > lengthA * lengthB * (1 + eps) + eps { return "Cauchy-Schwarz violated for \(a), \(b)" }
        let scaled = ops.length(k * a)
        if abs(scaled - abs(k) * lengthA) > eps * max(scaled, 1) { return "length(k*v) = \(scaled), |k|*length = \(abs(k) * lengthA) for k \(k), v \(a)" }
        if ops.length(a + b) > (lengthA + lengthB) * (1 + eps) + eps { return "triangle inequality violated for \(a), \(b)" }
        if lengthA > 1e-3 {
            let unit = ops.length(ops.normalize(a))
            if abs(unit - 1) > eps { return "length(normalize(\(a))) = \(unit)" }
        }
        return nil
    }

    static func g1(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("G1", iterations: 200, environment: environment) { rng, _ in
            if let failure = check(float, &rng) { return "Float: " + failure }
            if let failure = check(double, &rng) { return "Double: " + failure }
            return nil
        }
    }
}

final class PortableSIMDPropertyTests: XCTestCase {
    func testG1AlgebraForFloatAndDouble() {
        assertProperty(PortableSIMDProperties.g1())
    }

    func testZeroVectorAndNormalizeOfZero() {
        XCTAssertEqual(PortableSIMD.length(SIMD2<Float>.zero), 0)
        XCTAssertEqual(PortableSIMD.lengthSquared(SIMD2<Double>.zero), 0)
        let floatNaN = PortableSIMD.normalize(SIMD2<Float>.zero)
        XCTAssertTrue(floatNaN.x.isNaN && floatNaN.y.isNaN, "documented in SIMDShim.swift")
        let doubleNaN = PortableSIMD.normalize(SIMD2<Double>.zero)
        XCTAssertTrue(doubleNaN.x.isNaN && doubleNaN.y.isNaN)
    }
}
