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
    /// Status of the optional map matching in this tick (`nil`: stage off or strategy without one).
    public var mapMatch: MapMatchStatus?

    public init(t: TimeInterval, estimate: PositionEstimate, trusted: Bool, mapMatch: MapMatchStatus? = nil) {
        self.t = t
        self.estimate = estimate
        self.trusted = trusted
        self.mapMatch = mapMatch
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

/// Drives one strategy over a plan the way `BeaconManager` drives it: observations in, one `estimate(at:)` per
/// scheduled tick after the warm-up.
public enum StrategyRun {
    public static func run(
        plan: ReplayPlan,
        layout: LayoutData,
        config: StabilizedNavigationConfig,
        strategyID: PositioningStrategyID,
        registry: PositioningStrategyRegistryInstance = PositioningStrategyRegistry.shared
    ) throws -> [StrategyEpoch] {
        let strategy = try registry.make(id: strategyID, context: PositioningStrategyContext(layout: layout, config: config))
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
                trusted: estimate.point != nil && estimate.confidence >= config.confidence.lowThreshold,
                mapMatch: config.mapMatching.enabled ? (strategy as? TrilaterationStrategy)?.lastMapMatchStatus : nil
            ))
        }
        return output
    }
}
