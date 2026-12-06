import Foundation

/// Failure of one generated case. `seed` replays exactly this case (`INDOORO_PROPERTY_SEED=<seed>`).
public struct PropertyFailure: Error, CustomStringConvertible {
    public let property: String
    public let caseIndex: Int
    public let seed: UInt64
    public let detail: String

    public init(property: String, caseIndex: Int, seed: UInt64, detail: String) {
        self.property = property
        self.caseIndex = caseIndex
        self.seed = seed
        self.detail = detail
    }

    public var description: String {
        "\(property) case \(caseIndex) seed \(seed): \(detail)"
    }
}

/// Knobs of the runner. Injectable so tests of the runner do not mutate the process environment.
public struct PropertyEnvironment {
    public static let seedKey = "INDOORO_PROPERTY_SEED"
    public static let iterationsKey = "INDOORO_PROPERTY_ITERATIONS"
    public static let defaultIterations = 200

    /// Run exactly this seed (one case).
    public var seed: UInt64?
    /// Override of the iteration count; `nil` keeps the per-property count.
    public var iterations: Int?
    /// Lines the runner printed for invalid values (one per invalid value).
    public private(set) var warnings: [String] = []

    public init(seed: UInt64? = nil, iterations: Int? = nil) {
        self.seed = seed
        self.iterations = iterations
    }

    /// Parses raw text values. Invalid or non-positive values are ignored (fall back to the default) with a warning.
    public init(rawSeed: String?, rawIterations: String?) {
        if let rawSeed {
            if let parsed = Self.parseSeed(rawSeed) {
                seed = parsed
            } else {
                warnings.append("\(Self.seedKey)='\(rawSeed)' is not an unsigned integer; ignored")
            }
        }
        if let rawIterations {
            if let parsed = Int(rawIterations.trimmingCharacters(in: .whitespaces)), parsed > 0 {
                iterations = parsed
            } else {
                warnings.append("\(Self.iterationsKey)='\(rawIterations)' is not a positive integer; default kept")
            }
        }
    }

    /// Reads the process environment once per call; prints each warning to stderr.
    public static var current: PropertyEnvironment {
        let env = ProcessInfo.processInfo.environment
        let result = PropertyEnvironment(rawSeed: env[seedKey], rawIterations: env[iterationsKey])
        for line in result.warnings {
            FileHandle.standardError.write(Data(("property runner: " + line + "\n").utf8))
        }
        return result
    }

    static func parseSeed(_ text: String) -> UInt64? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.lowercased().hasPrefix("0x") {
            return UInt64(trimmed.dropFirst(2), radix: 16)
        }
        return UInt64(trimmed)
    }
}

/// One SplitMix64 step on a value (used to derive per-case seeds, never `hashValue`).
@inline(__always)
func splitMixStep(_ value: UInt64) -> UInt64 {
    var z = value &+ 0x9E37_79B9_7F4A_7C15
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
}

/// FNV-1a over the UTF-8 bytes of `text` (stable across processes and platforms).
public func fnv1a(_ text: String) -> UInt64 {
    var hash: UInt64 = 0xCBF2_9CE4_8422_2325
    for byte in text.utf8 {
        hash ^= UInt64(byte)
        hash = hash &* 0x0000_0100_0000_01B3
    }
    return hash
}

/// Seed of case `caseIndex` of property `name`.
public func caseSeed(baseSeed: UInt64, name: String, caseIndex: Int) -> UInt64 {
    splitMixStep(splitMixStep(baseSeed ^ fnv1a(name)) &+ UInt64(truncatingIfNeeded: caseIndex))
}

/// Upper size limit for case `caseIndex`: grows linearly from `minimum` (case 0) to `maximum` (case 199 and later),
/// so the smallest inputs come first and an early failure is small (the only "shrinking" of this runner).
public func growingSize(caseIndex: Int, minimum: Int, maximum: Int) -> Int {
    guard maximum > minimum else { return minimum }
    let step = min(max(caseIndex, 0), 199)
    return minimum + (maximum - minimum) * step / 199
}

/// Runs `body` for `iterations` cases (default 200, `INDOORO_PROPERTY_ITERATIONS` overrides) and returns the first
/// failure. `body` returns `nil` on success or a failure description. With `INDOORO_PROPERTY_SEED` set, exactly that
/// seed runs as case 0.
public func forAll(
    _ name: String,
    iterations: Int? = nil,
    baseSeed: UInt64 = 0x1D00_0001,
    environment: PropertyEnvironment = .current,
    _ body: (inout SplitMix64, _ caseIndex: Int) throws -> String?
) rethrows -> PropertyFailure? {
    if let seed = environment.seed {
        var rng = SplitMix64(seed: seed)
        if let detail = try body(&rng, 0) {
            return PropertyFailure(property: name, caseIndex: 0, seed: seed, detail: detail)
        }
        return nil
    }
    let count = environment.iterations ?? iterations ?? PropertyEnvironment.defaultIterations
    for index in 0..<max(1, count) {
        let seed = caseSeed(baseSeed: baseSeed, name: name, caseIndex: index)
        var rng = SplitMix64(seed: seed)
        if let detail = try body(&rng, index) {
            return PropertyFailure(property: name, caseIndex: index, seed: seed, detail: detail)
        }
    }
    return nil
}
