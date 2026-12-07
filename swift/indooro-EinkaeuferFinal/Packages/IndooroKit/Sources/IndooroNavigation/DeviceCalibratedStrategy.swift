import Foundation
#if canImport(simd)
import simd
#endif

/// Decorator over any `PositionEstimating`: subtracts the receiver's offset (design D1) from
/// `BeaconObservation.rssi` before the wrapped strategy sees it. Everything else is forwarded unchanged. Without a
/// table, without an entry for the receiver and source, or with offset 0, the observation is forwarded as it came,
/// so replays and golden traces without a table do not change.
///
/// The correction is rounded to whole dB (at most 0.5 dB, far below the estimator sigma); readings outside the
/// valid range `[-110, -20]` (including the sentinels 0 and 127) are not touched; corrected values are clamped.
public final class DeviceCalibratedStrategy: PositionEstimating {
    public static let validRSSI = -110...(-20)

    public let wrapped: any PositionEstimating
    public let offsets: DeviceRSSIOffsetTable?
    public let receiver: String

    public init(wrapping strategy: any PositionEstimating, offsets: DeviceRSSIOffsetTable?, receiver: String) {
        wrapped = strategy
        self.offsets = offsets
        self.receiver = receiver
    }

    public var id: PositioningStrategyID { wrapped.id }

    /// The offset in dB that applies to `source`, `nil` without an entry.
    public func appliedOffset(source: MeasurementSourceKind) -> Double? {
        offsets?.offset(receiver: receiver, source: source)
    }

    func corrected(_ rssi: Int, offset: Double) -> Int {
        let value = Int((Double(rssi) - offset).rounded(.toNearestOrAwayFromZero))
        return min(max(value, Self.validRSSI.lowerBound), Self.validRSSI.upperBound)
    }

    public func observe(_ observation: BeaconObservation) {
        guard let offset = appliedOffset(source: observation.source), offset != 0,
              Self.validRSSI.contains(observation.rssi) else {
            wrapped.observe(observation)
            return
        }
        var shifted = observation
        shifted.rssi = corrected(observation.rssi, offset: offset)
        wrapped.observe(shifted)
    }

    public func observe(_ motion: MotionObservation) { wrapped.observe(motion) }
    public func estimate(at time: TimeInterval) -> PositionEstimate { wrapped.estimate(at: time) }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        wrapped.calibrate(to: point, at: time)
    }

    public func reconfigure(_ context: PositioningStrategyContext) { wrapped.reconfigure(context) }
    public func reset() { wrapped.reset() }

    public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] {
        wrapped.beaconReadings(at: time)
    }
}
