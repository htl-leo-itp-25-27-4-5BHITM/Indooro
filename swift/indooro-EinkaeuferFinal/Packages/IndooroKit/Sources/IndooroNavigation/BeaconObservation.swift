import Foundation
import IndooroModels

/// One raw beacon observation: the fields of a `measurement` line of an `indooro-recording`.
/// A recording line and a live radio callback are fed to a `PositionEstimating` strategy in the same way.
public struct BeaconObservation: Equatable, Sendable {
    public var t: TimeInterval
    /// Layout beacon name (`beaconId`).
    public var beacon: String
    public var source: MeasurementSourceKind
    public var rssi: Int
    /// Ranging only: CoreLocation accuracy in metres.
    public var accuracy: Double?
    /// Ranging only: proximity class.
    public var proximity: BeaconProximityClass?
    /// RSSI advertisements only: calibrated TX power at 1 m, if the advertisement carries it.
    public var txPower: Float?

    public init(
        t: TimeInterval,
        beacon: String,
        source: MeasurementSourceKind,
        rssi: Int,
        accuracy: Double? = nil,
        proximity: BeaconProximityClass? = nil,
        txPower: Float? = nil
    ) {
        self.t = t
        self.beacon = beacon
        self.source = source
        self.rssi = rssi
        self.accuracy = accuracy
        self.proximity = proximity
        self.txPower = txPower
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

/// Motion input: a cumulative step count or a compass heading, each with its time.
public enum MotionObservation: Equatable, Sendable {
    case steps(cumulative: Int, t: TimeInterval)
    case heading(degrees: Double, accuracy: Double, t: TimeInterval)
}

/// The five per-beacon values the debug beacon list shows (`PositionEstimating.beaconReadings(at:)`).
public struct BeaconReading: Equatable, Sendable {
    public var rssi: Int
    public var distanceMeters: Double
    public var lastSeenAt: TimeInterval
    public var quality: Float
    public var txPower: Float?

    public init(rssi: Int, distanceMeters: Double, lastSeenAt: TimeInterval, quality: Float, txPower: Float? = nil) {
        self.rssi = rssi
        self.distanceMeters = distanceMeters
        self.lastSeenAt = lastSeenAt
        self.quality = quality
        self.txPower = txPower
    }
}
