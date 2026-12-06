import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif

/// Reference strategy for benchmarks (`weightedCentroid`): the centroid of the up to four beacons with the
/// strongest fresh RSSI, weighted by linear received power (`10^(rssi/10)`), snapped to the nearest walkable point.
/// A candidate strategy that does not beat it has no justification. Never selectable in the app.
public final class WeightedCentroidStrategy: PositionEstimating {
    public let id = PositioningStrategyID.weightedCentroid
    /// Number of strongest beacons that enter the centroid.
    public static let maxBeacons = 4

    private struct Heard {
        var rssi: Int
        var t: TimeInterval
    }

    private var context: PositioningStrategyContext
    private var heard: [String: Heard] = [:]

    public init(context: PositioningStrategyContext) {
        self.context = context
    }

    public func observe(_ observation: BeaconObservation) {
        // Same guard as `trilateration`: 0 and 127 are not RSSI values. Ranging always reports negative values.
        guard observation.rssi != 0, observation.rssi != 127, observation.rssi < 0 else { return }
        heard[observation.beacon] = Heard(rssi: observation.rssi, t: observation.t)
    }

    public func observe(_ motion: MotionObservation) {}

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        let stale = context.config.beacon.staleMeasurementSeconds
        let positions = Dictionary(context.beacons.map { ($0.name, $0.point) }, uniquingKeysWith: { first, _ in first })
        let fresh = heard
            .filter { time - $0.value.t < stale && positions[$0.key] != nil }
            .sorted { $0.value.rssi == $1.value.rssi ? $0.key < $1.key : $0.value.rssi > $1.value.rssi }
            .prefix(Self.maxBeacons)
        guard !fresh.isEmpty else {
            return PositionEstimate(t: time, strategy: id)
        }
        var weightSum: Float = 0
        var sum = SIMD2<Float>(0, 0)
        for (name, value) in fresh {
            guard let point = positions[name] else { continue }
            let weight = Float(pow(10.0, Double(value.rssi) / 10.0))
            weightSum += weight
            sum += point * weight
        }
        guard weightSum > 0, weightSum.isFinite else {
            return PositionEstimate(t: time, strategy: id, beaconsUsed: fresh.count)
        }
        let centroid = sum / weightSum
        let projected = context.graph.nearestProjection(for: centroid)?.projectedPoint
        return PositionEstimate(
            t: time,
            strategy: id,
            point: projected,
            rawPoint: centroid,
            confidence: min(1, Float(fresh.count) / Float(Self.maxBeacons)) * 0.5,
            spreadMeters: nil,
            aisleID: nil,
            aisleProbability: nil,
            beaconsUsed: fresh.count,
            wasHeld: false
        )
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        let effective = context.graph.nearestProjection(for: point)?.projectedPoint ?? point
        return effective
    }

    public func reconfigure(_ context: PositioningStrategyContext) {
        self.context = context
    }

    public func reset() {
        heard.removeAll()
    }
}
