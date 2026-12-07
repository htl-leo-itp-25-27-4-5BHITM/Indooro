import Foundation
import IndooroModels
import IndooroNavigation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif

/// One tick of one strategy.
public struct StrategyEpoch: Equatable, Sendable {
    public var t: TimeInterval
    public var estimate: PositionEstimate
    /// The position counts as trusted: a point exists and confidence reaches `config.confidence.lowThreshold`.
    /// (The predicate of the former comparison path; `wasHeld` is not part of it.)
    public var trusted: Bool

    public init(t: TimeInterval, estimate: PositionEstimate, trusted: Bool) {
        self.t = t
        self.estimate = estimate
        self.trusted = trusted
    }
}

/// The recording in replay order and the tick schedule that ALL strategies use.
///
/// Rules (the same as `NavigationReplay` and `BeaconManager`):
/// - The virtual clock starts at the first line and ticks every `updateIntervalSeconds` (accumulated, like the replay).
/// - All lines up to the tick time are applied before the tick (callbacks come before the timer).
/// - Ticks inside the warm-up (`tick - start < warmupSeconds`) do nothing: no estimate, no removal of RSSI samples.
/// - `scan`, `session` and `sync` lines carry no measurement. `step` and `heading` lines take part only with
///   `motionAided` (off by default), exactly as in `NavigationReplay`.
public struct ReplayPlan {
    public struct Tick: Equatable {
        public var time: TimeInterval
        /// Lines `[consumed, lineEnd)` are applied before this tick.
        public var lineEnd: Int
        public var isWarmup: Bool
    }

    public let lines: [NavigationRecordLine]
    public let start: TimeInterval
    public let end: TimeInterval
    public let ticks: [Tick]
    public let warmupSeconds: TimeInterval
    public let intervalSeconds: TimeInterval

    public init(recording: [NavigationRecordLine], config: StabilizedNavigationConfig) {
        let motionAided = config.motionAided
        let timeline = recording.filter { line in
            switch line {
            case .measurement, .layout, .event, .truth: return true
            case .step, .heading: return motionAided
            case .scan, .session, .sync: return false
            }
        }
        lines = timeline.enumerated().sorted {
            $0.element.timestamp == $1.element.timestamp ? $0.offset < $1.offset : $0.element.timestamp < $1.element.timestamp
        }.map(\.element)
        warmupSeconds = config.beacon.warmupSeconds
        intervalSeconds = config.beacon.updateIntervalSeconds
        guard let first = lines.first, let last = lines.last else {
            start = 0
            end = 0
            ticks = []
            return
        }
        start = first.timestamp
        end = last.timestamp
        var schedule: [Tick] = []
        var nextTick = start + intervalSeconds
        var index = 0
        while index < lines.count {
            while index < lines.count, lines[index].timestamp <= nextTick { index += 1 }
            schedule.append(Tick(time: nextTick, lineEnd: index, isWarmup: nextTick - start < warmupSeconds))
            nextTick += intervalSeconds
        }
        ticks = schedule
    }
}

/// A table and the receiver of the replayed recording. `receiver` is `nil` when the session names none; then no
/// offset applies.
public struct DeviceCalibration {
    public var table: DeviceRSSIOffsetTable
    public var receiver: String?

    public init(table: DeviceRSSIOffsetTable, receiver: String?) {
        self.table = table
        self.receiver = receiver
    }

    /// Offsets that apply to this receiver, per measurement source (offset 0 counts as not applied).
    var appliedOffsetDb: [MeasurementSourceKind: Double] {
        guard let receiver else { return [:] }
        var result: [MeasurementSourceKind: Double] = [:]
        for source in [MeasurementSourceKind.rssi, .ranging] {
            if let offset = table.offset(receiver: receiver, source: source), offset != 0 { result[source] = offset }
        }
        return result
    }

    var report: ReplayDeviceOffsets {
        ReplayDeviceOffsets(
            reference: table.reference, tableOrigin: table.origin, receiver: receiver, offsetDb: appliedOffsetDb
        )
    }
}

/// What a replay states about the device offsets (`deviceOffsets` in the JSON, one line in the text summary).
public struct ReplayDeviceOffsets: Equatable {
    public var reference: String
    public var tableOrigin: RecordingOrigin
    public var receiver: String?
    /// Non-zero offsets that were applied, per source; empty = nothing was applied.
    public var offsetDb: [MeasurementSourceKind: Double]

    public var applied: Bool { !offsetDb.isEmpty }
}

/// Drives one strategy over a plan the way `BeaconManager` drives it: observations in, one `estimate(at:)` per
/// scheduled tick after the warm-up.
public enum StrategyRun {
    public static func run(
        plan: ReplayPlan,
        layout: LayoutData,
        config: StabilizedNavigationConfig,
        strategyID: PositioningStrategyID,
        registry: PositioningStrategyRegistryInstance = PositioningStrategyRegistry.shared,
        deviceCalibration: DeviceCalibration? = nil
    ) throws -> [StrategyEpoch] {
        var strategy = try registry.make(id: strategyID, context: PositioningStrategyContext(layout: layout, config: config))
        if let deviceCalibration, let receiver = deviceCalibration.receiver, !deviceCalibration.appliedOffsetDb.isEmpty {
            strategy = DeviceCalibratedStrategy(wrapping: strategy, offsets: deviceCalibration.table, receiver: receiver)
        }
        var output: [StrategyEpoch] = []
        var consumed = 0

        for tick in plan.ticks {
            while consumed < tick.lineEnd {
                switch plan.lines[consumed] {
                case .measurement(let record):
                    strategy.observe(BeaconObservation(record))
                case .step(let record):
                    strategy.observe(.steps(cumulative: record.steps, t: record.t))
                case .heading(let record):
                    strategy.observe(.heading(degrees: record.degrees, accuracy: record.accuracy, t: record.t))
                case .event(let event) where event.kind == .calibrate:
                    if let x = event.x, let y = event.y {
                        _ = strategy.calibrate(to: SIMD2(x, y), at: event.t)
                    }
                case .event, .layout, .truth, .scan, .session, .sync:
                    break
                }
                consumed += 1
            }
            guard !tick.isWarmup else { continue }
            let estimate = strategy.estimate(at: tick.time)
            output.append(StrategyEpoch(
                t: tick.time,
                estimate: estimate,
                trusted: estimate.point != nil && estimate.confidence >= config.confidence.lowThreshold
            ))
        }
        return output
    }
}
