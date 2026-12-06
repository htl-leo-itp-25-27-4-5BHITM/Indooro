import Foundation

extension SplitMix64 {
    /// Uniform integer in `range` (bias is irrelevant for tests; deterministic).
    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound) + 1
        return range.lowerBound + Int(next() % span)
    }

    public mutating func nextDouble(in range: ClosedRange<Double>) -> Double {
        range.lowerBound + nextUnit() * (range.upperBound - range.lowerBound)
    }

    public mutating func nextBool() -> Bool { next() & 1 == 1 }

    public mutating func element<T>(of items: [T]) -> T { items[nextInt(in: 0...(items.count - 1))] }

    /// Fisher-Yates with this generator (never `shuffled()`, which uses the system generator).
    public mutating func shuffle<T>(_ items: [T]) -> [T] {
        var result = items
        if result.count < 2 { return result }
        for index in stride(from: result.count - 1, to: 0, by: -1) {
            result.swapAt(index, nextInt(in: 0...index))
        }
        return result
    }
}

/// Scalar ranges for `randomUnicodeString`: ASCII, Latin-1, combining marks, full-width and Arabic-Indic digits,
/// CJK, emoji, line and paragraph separators, controls.
private let unicodeRanges: [ClosedRange<UInt32>] = [
    0x20...0x7E, 0x00...0x1F, 0x7F...0x9F, 0xA0...0xFF, 0x300...0x36F, 0x660...0x669, 0x2028...0x2029,
    0xFF10...0xFF19, 0xFF21...0xFF26, 0x4E00...0x4E40, 0x1F300...0x1F320, 0xFE00...0xFE0F, 0x200B...0x200F,
]

/// Random Unicode text of at most `maxLength` scalars (never lone surrogates).
public func randomUnicodeString(_ rng: inout SplitMix64, maxLength: Int) -> String {
    let length = rng.nextInt(in: 0...max(0, maxLength))
    var scalars = String.UnicodeScalarView()
    for _ in 0..<length {
        let range = rng.element(of: unicodeRanges)
        let value = range.lowerBound + UInt32(rng.next() % UInt64(range.count))
        if let scalar = Unicode.Scalar(value) { scalars.append(scalar) }
    }
    return String(scalars)
}

/// Random string over a given alphabet of characters, `0...maxLength` long.
public func randomString(_ rng: inout SplitMix64, alphabet: [Character], maxLength: Int) -> String {
    let length = rng.nextInt(in: 0...max(0, maxLength))
    return String((0..<length).map { _ in rng.element(of: alphabet) })
}

public func randomUUID(_ rng: inout SplitMix64) -> UUID {
    let high = rng.next()
    let low = rng.next()
    var bytes = [UInt8](repeating: 0, count: 16)
    for index in 0..<8 {
        bytes[index] = UInt8(truncatingIfNeeded: high >> UInt64(8 * index))
        bytes[8 + index] = UInt8(truncatingIfNeeded: low >> UInt64(8 * index))
    }
    return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                       bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
}

/// Spellings of one UUID that `BeaconUUIDNormalizer` is documented to accept: upper, lower and mixed case,
/// dashes removed, braces, surrounding whitespace and newlines.
public func uuidSpellings(of uuid: UUID, _ rng: inout SplitMix64) -> [String] {
    let canonical = uuid.uuidString
    let lower = canonical.lowercased()
    let mixed = String(canonical.map { rng.nextBool() ? Character($0.lowercased()) : $0 })
    let bare = canonical.replacingOccurrences(of: "-", with: "")
    let paddings = ["", " ", "\n", "\t ", " \r\n"]
    return [
        canonical, lower, mixed, bare, bare.lowercased(),
        "{" + canonical + "}", "{" + lower + "}", "{" + bare + "}",
        rng.element(of: paddings) + canonical + rng.element(of: paddings),
        rng.element(of: paddings) + "{" + mixed + "}" + rng.element(of: paddings),
    ]
}

/// Finite double with magnitude up to `10^maxExponent`.
public func randomFiniteDouble(_ rng: inout SplitMix64, maxExponent: Int = 6) -> Double {
    let mantissa = rng.nextDouble(in: -1...1)
    let exponent = rng.nextInt(in: 0...maxExponent)
    return mantissa * pow(10, Double(exponent))
}

/// Polyline with `count` points in `0...extent` whose consecutive points are at least `minimumSegment` apart.
public func randomPolyline(
    _ rng: inout SplitMix64, count: Int, extent: Float = 30, minimumSegment: Float = 0.05
) -> [SIMD2<Float>] {
    var points: [SIMD2<Float>] = []
    while points.count < count {
        let candidate = SIMD2<Float>(Float(rng.nextUnit()) * extent, Float(rng.nextUnit()) * extent)
        if let last = points.last {
            let delta = candidate - last
            if (delta.x * delta.x + delta.y * delta.y).squareRoot() < minimumSegment { continue }
        }
        points.append(candidate)
    }
    return points
}
