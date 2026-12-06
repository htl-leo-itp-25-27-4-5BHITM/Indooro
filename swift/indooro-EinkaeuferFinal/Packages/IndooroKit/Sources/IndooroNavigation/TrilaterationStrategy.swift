import Foundation
import IndooroModels
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif

/// The current app pipeline as a strategy: `RSSISampleBuffer` and `BeaconMeasurementStore` feed
/// `PositioningPipeline` (solver, pose estimator, projection). The feeding code is the former
/// `NavigationReplay.Replay.applyMeasurement`; there is no second copy. No behaviour change.
public final class TrilaterationStrategy: PositionEstimating {
    public let id = PositioningStrategyID.trilateration

    private let store: BeaconMeasurementStore
    private var samples = RSSISampleBuffer()
    private var pipeline: PositioningPipeline
    private var context: PositioningStrategyContext

    public convenience init(context: PositioningStrategyContext) {
        self.init(context: context, store: BeaconMeasurementStore(config: context.config.beacon))
    }

    /// Uses an existing store so that the app can keep the identity of its long-lived store.
    public init(context: PositioningStrategyContext, store: BeaconMeasurementStore) {
        self.context = context
        self.store = store
        store.syncBeacons(context.beacons)
        pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
    }

    public func observe(_ observation: BeaconObservation) {
        switch observation.source {
        case .rssi:
            guard observation.rssi != 0, observation.rssi != 127 else { return }
            samples.record(name: observation.beacon, rssi: observation.rssi, timestamp: observation.t, txPower: observation.txPower)
        case .ranging:
            let quality = PositioningPipeline.rangingQuality(
                rssi: observation.rssi,
                accuracy: observation.accuracy ?? 0,
                proximity: observation.proximity ?? .unknown,
                config: context.config.beacon
            )
            store.recordRanging(
                beaconName: observation.beacon,
                accuracy: observation.accuracy ?? 0,
                rssi: observation.rssi,
                quality: quality,
                timestamp: observation.t
            )
        }
    }

    public func observe(_ motion: MotionObservation) {
        switch motion {
        case .steps(let cumulative, let t):
            pipeline.recordStep(cumulativeSteps: cumulative, at: t)
        case .heading(let degrees, let accuracy, let t):
            pipeline.recordHeading(bearingDegrees: degrees, accuracy: accuracy, at: t)
        }
    }

    public func estimate(at time: TimeInterval) -> PositionEstimate {
        let tick = pipeline.tick(beaconNames: context.beacons.map(\.name), samples: samples, at: time)
        samples.removeSamples()
        // Pure read after the tick: the same fresh measurements the solver saw.
        let beaconsUsed = store.activeMeasurements(at: time).count
        return PositionEstimate(
            t: time,
            strategy: id,
            point: tick.projectedPoint,
            rawPoint: tick.solvedPoint,
            confidence: tick.confidence,
            beaconsUsed: beaconsUsed,
            wasHeld: tick.wasHeld
        )
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        pipeline.calibrate(to: point, at: time)
    }

    /// Layout rebuild: stored measurements and samples stay, the filter state starts from scratch.
    public func reconfigure(_ context: PositioningStrategyContext) {
        self.context = context
        store.syncBeacons(context.beacons)
        pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
    }

    public func reset() {
        samples.removeAll()
        store.clearMeasurements()
        pipeline.clearSolverSeed()
    }

    public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] {
        var readings: [String: BeaconReading] = [:]
        for beacon in context.beacons {
            guard let selection = store.selection(for: beacon.name, at: time) else { continue }
            let measurement = selection.measurement
            readings[beacon.name] = BeaconReading(
                rssi: measurement.rssi,
                distanceMeters: measurement.distanceMeters,
                lastSeenAt: measurement.lastSeenAt,
                quality: measurement.quality,
                txPower: samples.txPower[beacon.name]
            )
        }
        return readings
    }
}
