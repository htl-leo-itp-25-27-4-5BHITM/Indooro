import Foundation
import IndooroNavigation
#if canImport(simd)
import simd
#endif

/// Test-only strategy that records every call it receives and returns fixed answers. Used to check decorators
/// (for example `DeviceCalibratedStrategy`) without any positioning maths. Never registered in a registry.
public final class RecordingProbeStrategy: PositionEstimating {
    public enum Call: Equatable {
        case observation(BeaconObservation)
        case motion(MotionObservation)
        case estimate(TimeInterval)
        case calibrate(x: Float, y: Float, t: TimeInterval)
        case reconfigure
        case reset
        case beaconReadings(TimeInterval)
    }

    public static let strategyID = PositioningStrategyID(rawValue: "probe")
    public var id: PositioningStrategyID { Self.strategyID }

    public private(set) var calls: [Call] = []
    public var estimateResult: PositionEstimate
    public var calibrateResult: SIMD2<Float>
    public var readings: [String: BeaconReading] = [:]

    public init(estimateResult: PositionEstimate? = nil, calibrateResult: SIMD2<Float> = SIMD2(7, 9)) {
        self.estimateResult = estimateResult ?? PositionEstimate(
            t: 0, strategy: Self.strategyID, point: SIMD2(1, 2), rawPoint: SIMD2(1.5, 2.5), confidence: 0.75, beaconsUsed: 3
        )
        self.calibrateResult = calibrateResult
    }

    /// RSSI values of the observations received so far, in order.
    public var observedRSSI: [Int] {
        calls.compactMap { if case .observation(let o) = $0 { return o.rssi } else { return nil } }
    }

    public var observations: [BeaconObservation] {
        calls.compactMap { if case .observation(let o) = $0 { return o } else { return nil } }
    }

    public func observe(_ observation: BeaconObservation) { calls.append(.observation(observation)) }
    public func observe(_ motion: MotionObservation) { calls.append(.motion(motion)) }

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        calls.append(.estimate(time))
        return estimateResult
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        calls.append(.calibrate(x: point.x, y: point.y, t: time))
        return calibrateResult
    }

    public func reconfigure(_ context: PositioningStrategyContext) { calls.append(.reconfigure) }
    public func reset() { calls.append(.reset) }

    public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] {
        calls.append(.beaconReadings(time))
        return readings
    }
}
