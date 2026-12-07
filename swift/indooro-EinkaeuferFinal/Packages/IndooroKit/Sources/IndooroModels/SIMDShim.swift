import Foundation

/// Platform independent 2D vector arithmetic with the semantics of the Apple `simd` functions
/// `simd_length`, `simd_length_squared`, `simd_dot` and `simd_normalize`.
///
/// The enum is compiled on every platform so the maths can be tested on macOS against the system
/// module. The global `simd_*` functions below exist only where the `simd` module does not
/// (Linux); Apple builds keep using the system module.
public enum PortableSIMD {
    public static func lengthSquared(_ v: SIMD2<Float>) -> Float { v.x * v.x + v.y * v.y }
    public static func length(_ v: SIMD2<Float>) -> Float { lengthSquared(v).squareRoot() }
    public static func dot(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { a.x * b.x + a.y * b.y }
    /// A zero vector yields NaN components (0 / 0), like `simd_normalize`.
    public static func normalize(_ v: SIMD2<Float>) -> SIMD2<Float> { v / length(v) }

    public static func lengthSquared(_ v: SIMD2<Double>) -> Double { v.x * v.x + v.y * v.y }
    public static func length(_ v: SIMD2<Double>) -> Double { lengthSquared(v).squareRoot() }
    public static func dot(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { a.x * b.x + a.y * b.y }
    public static func normalize(_ v: SIMD2<Double>) -> SIMD2<Double> { v / length(v) }
}

#if !canImport(simd)
public func simd_length(_ v: SIMD2<Float>) -> Float { PortableSIMD.length(v) }
public func simd_length_squared(_ v: SIMD2<Float>) -> Float { PortableSIMD.lengthSquared(v) }
public func simd_dot(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float { PortableSIMD.dot(a, b) }
public func simd_normalize(_ v: SIMD2<Float>) -> SIMD2<Float> { PortableSIMD.normalize(v) }

public func simd_length(_ v: SIMD2<Double>) -> Double { PortableSIMD.length(v) }
public func simd_length_squared(_ v: SIMD2<Double>) -> Double { PortableSIMD.lengthSquared(v) }
public func simd_dot(_ a: SIMD2<Double>, _ b: SIMD2<Double>) -> Double { PortableSIMD.dot(a, b) }
public func simd_normalize(_ v: SIMD2<Double>) -> SIMD2<Double> { PortableSIMD.normalize(v) }
#endif
