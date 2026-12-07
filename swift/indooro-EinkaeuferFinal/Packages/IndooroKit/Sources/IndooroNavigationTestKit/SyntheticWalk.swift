import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif
import IndooroNavigation

/// Erzeugt synthetische Laufwege entlang einer Polylinie.
/// Tick 0.35 s wie der Positionierungs-Timer der App.
public struct SyntheticWalk {
    public struct Sample {
        public let time: TimeInterval
        public let truth: SIMD2<Float>
        /// Aus Beacon-Distanzen geloeste Position inkl. Rauschen/Ausreisser.
        public let solved: SIMD2<Float>
    }

    public var polyline: [SIMD2<Float>]
    public var speedMetersPerSecond: Double
    public var tick: TimeInterval = 0.35
    public var noiseSigmaMeters: Double = 0
    public var outlierProbability: Double = 0
    public var outlierMagnitudeMeters: Double = 6
    public var dropoutProbability: Double = 0
    public var seed: UInt64 = 1

    public init(
        polyline: [SIMD2<Float>],
        speedMetersPerSecond: Double,
        tick: TimeInterval = 0.35,
        noiseSigmaMeters: Double = 0,
        outlierProbability: Double = 0,
        outlierMagnitudeMeters: Double = 6,
        dropoutProbability: Double = 0,
        seed: UInt64 = 1
    ) {
        self.polyline = polyline
        self.speedMetersPerSecond = speedMetersPerSecond
        self.tick = tick
        self.noiseSigmaMeters = noiseSigmaMeters
        self.outlierProbability = outlierProbability
        self.outlierMagnitudeMeters = outlierMagnitudeMeters
        self.dropoutProbability = dropoutProbability
        self.seed = seed
    }

    public var totalLength: Float {
        zip(polyline, polyline.dropFirst()).reduce(0) { $0 + simd_length($1.1 - $1.0) }
    }

    public func truth(atDistance distance: Float) -> SIMD2<Float> {
        guard polyline.count > 1 else { return polyline.first ?? .zero }
        var remaining = max(0, distance)
        for (a, b) in zip(polyline, polyline.dropFirst()) {
            let length = simd_length(b - a)
            if remaining <= length, length > 0 {
                return a + (b - a) * (remaining / length)
            }
            remaining -= length
        }
        return polyline.last ?? .zero
    }

    /// Sample-Folge; Ticks ohne Messung (Dropout) fehlen in der Ausgabe.
    public func samples() -> [Sample] {
        var rng = SplitMix64(seed: seed)
        var result: [Sample] = []
        let duration = Double(totalLength) / max(speedMetersPerSecond, 0.001)
        var time = 0.0
        while time <= duration + 1e-9 {
            defer { time += tick }
            if dropoutProbability > 0, rng.nextUnit() < dropoutProbability { continue }

            let truthPoint = truth(atDistance: Float(speedMetersPerSecond * time))
            var noise = SIMD2<Float>(
                Float(rng.nextGaussian(sigma: noiseSigmaMeters)),
                Float(rng.nextGaussian(sigma: noiseSigmaMeters))
            )
            if outlierProbability > 0, rng.nextUnit() < outlierProbability {
                let angle = rng.nextUnit() * 2 * Double.pi
                noise += SIMD2<Float>(
                    Float(cos(angle) * outlierMagnitudeMeters),
                    Float(sin(angle) * outlierMagnitudeMeters)
                )
            }
            result.append(Sample(time: time, truth: truthPoint, solved: truthPoint + noise))
        }
        return result
    }
}
