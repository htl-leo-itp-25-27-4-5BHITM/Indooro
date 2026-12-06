import Foundation
import IndooroModels
import IndooroNavigation
#if canImport(simd)
import simd
#endif

/// Test-only strategy: the position of the beacon with the strongest fresh RSSI (confidence 0.5, no spread).
/// Used to show that the replay library runs several strategies over the same observations. It is not part of the
/// production registry; tests register it in a `PositioningStrategyRegistryInstance`.
public final class NearestBeaconStrategy: PositionEstimating {
    public static let strategyID = PositioningStrategyID(rawValue: "nearest-beacon")
    public static let freshSeconds: TimeInterval = 2.0

    public let id = NearestBeaconStrategy.strategyID
    /// Every observation seen, in order (tests compare what two strategies were fed).
    public private(set) var observations: [BeaconObservation] = []

    private var context: PositioningStrategyContext
    private var latest: [String: (rssi: Int, t: TimeInterval)] = [:]

    public init(context: PositioningStrategyContext) {
        self.context = context
    }

    public static func register(in registry: inout PositioningStrategyRegistryInstance) {
        registry.register(.init(id: strategyID, label: "Nearest beacon (test)", appSelectable: false) {
            NearestBeaconStrategy(context: $0)
        })
    }

    public func observe(_ observation: BeaconObservation) {
        observations.append(observation)
        guard observation.rssi != 0, observation.rssi != 127 else { return }
        latest[observation.beacon] = (observation.rssi, observation.t)
    }

    public func observe(_ motion: MotionObservation) {}

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        let fresh = latest.filter { time - $0.value.t < Self.freshSeconds }
        let best = fresh.sorted { $0.value.rssi == $1.value.rssi ? $0.key < $1.key : $0.value.rssi > $1.value.rssi }.first
        guard let best, let beacon = context.beacons.first(where: { $0.name == best.key }) else {
            return PositionEstimate(t: time, strategy: id, beaconsUsed: fresh.count)
        }
        return PositionEstimate(
            t: time, strategy: id, point: beacon.point, rawPoint: beacon.point,
            confidence: 0.5, spreadMeters: nil, beaconsUsed: fresh.count
        )
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> { point }

    public func reconfigure(_ context: PositioningStrategyContext) { self.context = context }

    public func reset() {
        latest.removeAll()
        observations.removeAll()
    }
}
