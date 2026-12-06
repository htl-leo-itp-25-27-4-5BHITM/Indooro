import Foundation
import IndooroModels
import IndooroNavigation
#if canImport(simd)
import simd
#endif

/// Test-only strategy: the position of the beacon with the strongest fresh RSSI. Confidence 0.5, no spread.
/// Used by replay-library tests to run a second strategy next to `trilateration`; it is never registered in the
/// production registry (use `NearestBeaconStrategy.registry()` for a test registry).
public final class NearestBeaconStrategy: PositionEstimating {
    public static let strategyID = PositioningStrategyID(rawValue: "nearest-beacon")
    public var id: PositioningStrategyID { Self.strategyID }

    private var anchors: [String: SIMD2<Float>]
    private var heard: [String: (rssi: Int, t: TimeInterval)] = [:]
    private let freshSeconds: TimeInterval = 2

    public init(context: PositioningStrategyContext) {
        anchors = Dictionary(context.beacons.map { ($0.name, $0.point) }, uniquingKeysWith: { _, last in last })
    }

    public func observe(_ observation: BeaconObservation) {
        guard observation.rssi != 0, observation.rssi != 127 else { return }
        heard[observation.beacon] = (observation.rssi, observation.t)
    }

    public func observe(_ motion: MotionObservation) {}

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        let fresh = heard.filter { anchors[$0.key] != nil && time - $0.value.t < freshSeconds }
        guard let best = fresh.max(by: { $0.value.rssi == $1.value.rssi ? $0.key > $1.key : $0.value.rssi < $1.value.rssi }),
              let point = anchors[best.key] else {
            return PositionEstimate(t: time, strategy: id)
        }
        return PositionEstimate(t: time, strategy: id, point: point, rawPoint: point, confidence: 0.5, beaconsUsed: fresh.count)
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> { point }

    public func reconfigure(_ context: PositioningStrategyContext) {
        anchors = Dictionary(context.beacons.map { ($0.name, $0.point) }, uniquingKeysWith: { _, last in last })
    }

    public func reset() { heard.removeAll() }

    /// A registry instance with the production strategies plus `nearest-beacon`.
    public static func registry() -> PositioningStrategyRegistryInstance {
        let registry = PositioningStrategyRegistryInstance()
        registry.register(strategyID, label: "Naechster Beacon (Test)") { NearestBeaconStrategy(context: $0) }
        return registry
    }
}
