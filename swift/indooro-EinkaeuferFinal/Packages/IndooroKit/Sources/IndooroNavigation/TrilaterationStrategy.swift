import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif

/// The pipeline the app has always used, behind `PositionEstimating`: `BeaconMeasurementStore` ->
/// `PositioningPipeline` (solver, estimator, projection). It feeds the pipeline exactly as `NavigationReplay` did
/// before the seam existed (that code is the single copy now).
public final class TrilaterationStrategy: PositionEstimating {
    public let id = PositioningStrategyID.trilateration

    private var context: PositioningStrategyContext
    private let store: BeaconMeasurementStore
    private var samples = RSSISampleBuffer()
    private var pipeline: PositioningPipeline
    private var beaconNames: [String]

    /// `store`: an existing long-lived store (the app keeps measurements across layout rebuilds); default creates one.
    public init(context: PositioningStrategyContext, store: BeaconMeasurementStore? = nil) {
        self.context = context
        let store = store ?? BeaconMeasurementStore(config: context.config.beacon)
        self.store = store
        store.syncBeacons(context.beacons, referenceRSSI: context.referenceRSSI)
        beaconNames = context.beacons.map(\.name)
        pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
    }

    public func observe(_ observation: BeaconObservation) {
        switch observation.source {
        case .rssi:
            guard observation.rssi != 0, observation.rssi != 127 else { return }
            samples.record(name: observation.beacon, rssi: observation.rssi, timestamp: observation.t, txPower: observation.txPower, measuredPower: observation.measuredPower)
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
        let tick = pipeline.tick(beaconNames: beaconNames, samples: samples, at: time)
        samples.removeSamples()
        // Pure read after the tick: the fresh measurements the solver saw.
        let beaconsUsed = store.activeMeasurements(at: time).count
        return PositionEstimate(
            t: time,
            strategy: id,
            point: tick.projectedPoint,
            rawPoint: tick.solvedPoint,
            confidence: tick.confidence,
            beaconsUsed: beaconsUsed,
            wasHeld: tick.wasHeld,
            display: tick.display,
            solverResidualMeters: tick.solverResidualMeters,
            geometryScore: tick.geometryScore
        )
    }

    public func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float> {
        pipeline.calibrate(to: point, at: time)
    }

    public func reconfigure(_ context: PositioningStrategyContext) {
        self.context = context
        store.syncBeacons(context.beacons, referenceRSSI: context.referenceRSSI)
        beaconNames = context.beacons.map(\.name)
        pipeline = PositioningPipeline(store: store, graph: context.graph, bounds: context.bounds, config: context.config)
    }

    public func reset() {
        samples.removeAll()
        store.clearMeasurements()
        pipeline.clearSolverSeed()
    }

    public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] {
        var readings: [String: BeaconReading] = [:]
        for name in beaconNames {
            guard let selection = store.selection(for: name, at: time) else { continue }
            let measurement = selection.measurement
            readings[name] = BeaconReading(
                rssi: measurement.rssi,
                distanceMeters: measurement.distanceMeters,
                lastSeenAt: measurement.lastSeenAt,
                quality: measurement.quality,
                // As the app's debug view always showed it: only for the RSSI source, never for ranging.
                txPower: selection.source == .rssi ? samples.txPower[name] : nil
            )
        }
        return readings
    }
}
