import Foundation
#if canImport(simd)
import simd
#endif

/// Simple reference for benchmarks: centroid of the positions of the up to four beacons with the strongest fresh
/// RSSI, weighted by linear received power, snapped to the nearest walkable cell. A candidate strategy that does
/// not beat it has no justification. Reports no spread, aisle or aisle probability. Not selectable in the app.
public final class WeightedCentroidStrategy: PositionEstimating {
    public let id = PositioningStrategyID.weightedCentroid
    public static let maxBeacons = 4

    private struct Heard {
        var rssi: Int
        var t: TimeInterval
    }

    private var context: PositioningStrategyContext
    private var anchors: [String: SIMD2<Float>]
    private var heard: [String: Heard] = [:]
    private var projector: WalkableProjector

    public init(context: PositioningStrategyContext) {
        self.context = context
        anchors = Dictionary(context.beacons.map { ($0.name, $0.point) }, uniquingKeysWith: { _, last in last })
        projector = WalkableProjector(graph: context.graph)
    }

    public func observe(_ observation: BeaconObservation) {
        guard observation.rssi < 0, observation.rssi != 127 else { return }
        heard[observation.beacon] = Heard(rssi: observation.rssi, t: observation.t)
    }

    public func observe(_ motion: MotionObservation) {}

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        let stale = context.config.beacon.staleMeasurementSeconds
        let fresh = heard
            .filter { anchors[$0.key] != nil && time - $0.value.t < stale }
            .sorted { $0.value.rssi == $1.value.rssi ? $0.key < $1.key : $0.value.rssi > $1.value.rssi }
            .prefix(Self.maxBeacons)
        guard !fresh.isEmpty else { return PositionEstimate(t: time, strategy: id) }

        var weightSum = 0.0
        var sum = SIMD2<Double>(0, 0)
        for (name, reading) in fresh {
            let weight = pow(10.0, Double(reading.rssi) / 10.0)
            let anchor = anchors[name] ?? SIMD2<Float>(0, 0)
            sum += SIMD2<Double>(Double(anchor.x), Double(anchor.y)) * weight
            weightSum += weight
        }
        let centroid = SIMD2<Float>(Float(sum.x / weightSum), Float(sum.y / weightSum))
        let snapped = projector.project(centroid)?.projectedPoint
        return PositionEstimate(
            t: time,
            strategy: id,
            point: snapped,
            rawPoint: centroid,
            confidence: min(1, Float(fresh.count) / Float(Self.maxBeacons)) * 0.5,
            beaconsUsed: fresh.count
        )
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        projector.project(point)?.projectedPoint ?? point
    }

    public func reconfigure(_ context: PositioningStrategyContext) {
        self.context = context
        anchors = Dictionary(context.beacons.map { ($0.name, $0.point) }, uniquingKeysWith: { _, last in last })
        projector = WalkableProjector(graph: context.graph)
    }

    public func reset() {
        heard.removeAll()
    }
}
