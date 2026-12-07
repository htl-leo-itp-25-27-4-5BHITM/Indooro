import Foundation
import IndooroModels
import IndooroNavigation
#if canImport(simd)
import simd
#endif

/// One strategy of a replay run: id and label.
public struct ReplayStrategyInfo: Equatable, Sendable {
    public let id: PositioningStrategyID
    public let label: String
}

/// One epoch (tick after the warm-up): the truth and one estimate per strategy.
struct ReplayEpoch {
    var t: TimeInterval
    var truth: SIMD2<Double>?
    var estimates: [PositioningStrategyID: StrategyEpoch]
}

/// Result of a replay: per-epoch rows, figures per strategy, and the writers (CSV, JSON, text).
public struct ReplayComparisonResult {
    public let recordingName: String
    let recordingLineCount: Int
    let recordingSHA256: String
    let layout: LayoutData
    /// Raw JSON object of the session line (all fields as available), `nil` without one.
    let session: [String: Any]?
    public let origin: RecordingOrigin
    let config: StabilizedNavigationConfig
    let truth: TruthTrack
    public let strategies: [ReplayStrategyInfo]
    let epochs: [ReplayEpoch]
    let metricsByStrategy: [PositioningStrategyID: PathMetrics]
    /// `nil` when the replay ran without a device offset table.
    public let deviceOffsets: ReplayDeviceOffsets?

    init(
        recordingName: String,
        recordingLineCount: Int,
        recordingSHA256: String,
        layout: LayoutData,
        session: [String: Any]?,
        origin: RecordingOrigin,
        config: StabilizedNavigationConfig,
        truth: TruthTrack,
        strategies: [ReplayStrategyInfo],
        runs: [PositioningStrategyID: [StrategyEpoch]],
        deviceOffsets: ReplayDeviceOffsets? = nil
    ) {
        self.deviceOffsets = deviceOffsets
        self.recordingName = recordingName
        self.recordingLineCount = recordingLineCount
        self.recordingSHA256 = recordingSHA256
        self.layout = layout
        self.session = session
        self.origin = origin
        self.config = config
        self.truth = truth
        self.strategies = strategies

        // All strategies run on the same schedule, so the lists have the same length.
        let count = strategies.map { runs[$0.id]?.count ?? 0 }.min() ?? 0
        var rows: [ReplayEpoch] = []
        rows.reserveCapacity(count)
        for index in 0..<count {
            var estimates: [PositioningStrategyID: StrategyEpoch] = [:]
            for info in strategies { estimates[info.id] = runs[info.id]?[index] }
            let t = strategies.first.flatMap { runs[$0.id]?[index].t } ?? 0
            rows.append(ReplayEpoch(t: t, truth: truth.position(at: t), estimates: estimates))
        }
        epochs = rows

        var metrics: [PositioningStrategyID: PathMetrics] = [:]
        for info in strategies {
            metrics[info.id] = PathMetrics.compute(rows.map { row in
                MetricEpoch(
                    t: row.t,
                    truth: row.truth,
                    position: row.estimates[info.id]?.estimate.point.map { SIMD2(Double($0.x), Double($0.y)) }
                )
            })
        }
        metricsByStrategy = metrics
    }

    /// Generated or public data (`simulated`, `external`): labelled SYNTHETIC, not a measurement.
    public var isSynthetic: Bool { origin.isSynthetic }

    func metrics(_ id: PositioningStrategyID) -> PathMetrics {
        metricsByStrategy[id] ?? PathMetrics.compute([])
    }

    /// `false` without truth markers or when no epoch lies inside the marker range: no figure can be computed.
    public var hasEvaluableEpochs: Bool {
        metricsByStrategy.values.contains { $0.epochsWithTruth > 0 }
    }

    public var epochCount: Int { epochs.count }

    /// Session field as text (`role`, `scenario`, ...), `nil` when absent.
    func sessionField(_ key: String) -> String? { session?[key] as? String }

    // MARK: - Per-epoch CSV

    public var csvHeader: String {
        var columns = ["t", "truth_x", "truth_y"]
        for info in strategies {
            let id = info.id.rawValue
            columns += ["x", "y", "raw_x", "raw_y", "confidence", "beacons", "trusted"].map { "\(id)_\($0)" }
        }
        return columns.joined(separator: ",")
    }

    /// One row per epoch (tick after the warm-up). Decimal point, 3 decimals, empty field for "none", `\n` line ends.
    public func csv() -> String {
        var out = [csvHeader]
        out.reserveCapacity(epochs.count + 1)
        for row in epochs {
            var fields = [Self.f(row.t), Self.f(row.truth?.x), Self.f(row.truth?.y)]
            for info in strategies {
                guard let epoch = row.estimates[info.id] else {
                    fields += Array(repeating: "", count: 7)
                    continue
                }
                let estimate = epoch.estimate
                fields += [
                    Self.f(estimate.point.map { Double($0.x) }), Self.f(estimate.point.map { Double($0.y) }),
                    Self.f(estimate.rawPoint.map { Double($0.x) }), Self.f(estimate.rawPoint.map { Double($0.y) }),
                    Self.f(Double(estimate.confidence)), String(estimate.beaconsUsed), epoch.trusted ? "1" : "0",
                ]
            }
            out.append(fields.joined(separator: ","))
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// Tick CSV of one strategy in the format of `NavigationReplay.csv` (header `NavigationReplay.csvHeader`), so that
    /// `scripts/field/field_stats.py` can read it. `truth_*` is the latest marker like in the replay export.
    public func tickCSV(_ id: PositioningStrategyID) -> String {
        let window = 2 * config.beacon.updateIntervalSeconds + 1e-6
        let replayTicks = epochs.compactMap { row -> ReplayTick? in
            guard let epoch = row.estimates[id] else { return nil }
            var latest: TruthTrack.Marker?
            for marker in truth.markers where marker.t <= epoch.t { latest = marker }
            let point: SIMD2<Float>? = latest.flatMap { epoch.t - $0.t <= window ? SIMD2(Float($0.x), Float($0.y)) : nil }
            return ReplayTick(
                t: epoch.t,
                truth: point,
                solved: epoch.estimate.rawPoint,
                projected: epoch.estimate.point,
                confidence: epoch.estimate.confidence,
                beaconsUsed: epoch.estimate.beaconsUsed,
                routeRebuild: false,
                stopChange: false
            )
        }
        return NavigationReplay.csv(ticks: replayTicks)
    }

    static func f(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "" }
        return String(format: "%.3f", value)
    }
}
