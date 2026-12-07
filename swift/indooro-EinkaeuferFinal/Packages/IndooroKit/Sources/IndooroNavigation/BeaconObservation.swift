import Foundation
import IndooroModels

/// One radio observation of a layout beacon. Mirrors a `measurement` line of `indooro-recording`, so a recorded
/// line and a live callback are fed to a strategy in the same way.
public struct BeaconObservation: Equatable, Sendable {
    public var t: TimeInterval
    public var beacon: String
    public var source: MeasurementSourceKind
    public var rssi: Int
    public var accuracy: Double?
    public var proximity: BeaconProximityClass?
    public var txPower: Float?
    /// Measured-power byte of an iBeacon frame (dBm at 1 m), live app only. A recording line carries the effective
    /// reference in `txPower` and never sets this, so replays are unaffected.
    public var measuredPower: Int?

    public init(
        t: TimeInterval,
        beacon: String,
        source: MeasurementSourceKind,
        rssi: Int,
        accuracy: Double? = nil,
        proximity: BeaconProximityClass? = nil,
        txPower: Float? = nil,
        measuredPower: Int? = nil
    ) {
        self.t = t
        self.beacon = beacon
        self.source = source
        self.rssi = rssi
        self.accuracy = accuracy
        self.proximity = proximity
        self.txPower = txPower
        self.measuredPower = measuredPower
    }

    public init(_ record: MeasurementRecord) {
        self.init(
            t: record.t,
            beacon: record.beacon,
            source: record.source,
            rssi: record.rssi,
            accuracy: record.accuracy,
            proximity: record.proximity,
            txPower: record.txPower
        )
    }
}

/// Motion input: cumulative step count or compass heading, each with its time.
public enum MotionObservation: Equatable, Sendable {
    case steps(cumulative: Int, t: TimeInterval)
    case heading(degrees: Double, accuracy: Double, t: TimeInterval)
}

/// Per-beacon values of the debug view (diagnostic only; strategies without a per-beacon model return none).
public struct BeaconReading: Equatable, Sendable {
    public var rssi: Int
    public var distanceMeters: Double
    public var lastSeenAt: TimeInterval
    public var quality: Float
    public var txPower: Float?

    public init(rssi: Int, distanceMeters: Double, lastSeenAt: TimeInterval, quality: Float, txPower: Float?) {
        self.rssi = rssi
        self.distanceMeters = distanceMeters
        self.lastSeenAt = lastSeenAt
        self.quality = quality
        self.txPower = txPower
    }
}
