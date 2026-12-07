import Foundation
import IndooroModels
import IndooroNavigation

public struct ReplayComparisonOptions: Sendable {
    /// Warm-up in seconds; `nil` takes the app default (`StabilizedNavigationConfig.default`, 1.2 s).
    public var warmupSeconds: Double?
    /// Distance filter override for A/B runs (`nil` = package default).
    public var filterKind: BeaconFilterKind?
    /// Time constant override in seconds (`nil` = package default).
    public var distanceFilterTimeConstantSeconds: Double?
    /// Per-receiver RSSI offsets (`indooro-device-rssi-offsets/1`); `nil` = no correction, replay unchanged.
    /// The receiver is the session's `receiver`, else its `deviceModel`.
    public var deviceOffsets: DeviceRSSIOffsetTable?

    public init(
        warmupSeconds: Double? = nil,
        filterKind: BeaconFilterKind? = nil,
        distanceFilterTimeConstantSeconds: Double? = nil,
        deviceOffsets: DeviceRSSIOffsetTable? = nil
    ) {
        self.warmupSeconds = warmupSeconds
        self.filterKind = filterKind
        self.distanceFilterTimeConstantSeconds = distanceFilterTimeConstantSeconds
        self.deviceOffsets = deviceOffsets
    }
}

public enum ReplayComparisonError: Error, CustomStringConvertible {
    case layoutUnreadable(String)
    case recordingUnreadable(String)
    case emptyRecording
    case noStrategy
    case unknownStrategy(PositioningStrategyError)

    public var description: String {
        switch self {
        case .layoutUnreadable(let reason): return "Layout nicht lesbar: \(reason)"
        case .recordingUnreadable(let reason): return "Aufnahme nicht lesbar: \(reason)"
        case .emptyRecording: return "Die Aufnahme enthaelt keine Messung und keine Wahrheitsmarke."
        case .noStrategy: return "Keine Strategie angegeben."
        case .unknownStrategy(let error): return "Unbekannte Strategie: \(error)"
        }
    }
}

/// Entry point: one recording and one layout through any number of strategies.
public enum ReplayComparison {
    /// - Parameters:
    ///   - recordingJSONL: content of an `indooro-recording` file (format 1, 2 or 3).
    ///   - layoutJSON: a `LayoutData` object or the `layout/current` answer (object with a `layout` key).
    ///   - recordingName: file name (reported only; it never decides the origin).
    ///   - strategies: ids to run, in the order of the output; duplicates are ignored.
    public static func run(
        recordingJSONL: String,
        layoutJSON: Data,
        recordingName: String,
        strategies: [PositioningStrategyID] = [.trilateration],
        options: ReplayComparisonOptions = ReplayComparisonOptions(),
        registry: PositioningStrategyRegistryInstance = PositioningStrategyRegistry.shared
    ) throws -> ReplayComparisonResult {
        var unique: [PositioningStrategyID] = []
        for id in strategies where !unique.contains(id) { unique.append(id) }
        guard !unique.isEmpty else { throw ReplayComparisonError.noStrategy }
        let known = registry.availableIDs
        for id in unique where !known.contains(id) {
            throw ReplayComparisonError.unknownStrategy(.unknown(id: id.rawValue, known: known.map(\.rawValue)))
        }

        let layout = try decodeLayout(layoutJSON)
        let lines: [NavigationRecordLine]
        do {
            lines = try NavigationRecordLine.parse(jsonl: recordingJSONL)
        } catch {
            throw ReplayComparisonError.recordingUnreadable("\(error)")
        }
        var config = StabilizedNavigationConfig.default
        if let warmup = options.warmupSeconds { config.beacon.warmupSeconds = warmup }
        if let kind = options.filterKind { config.beacon.filterKind = kind }
        if let tau = options.distanceFilterTimeConstantSeconds { config.beacon.distanceFilterTimeConstantSeconds = tau }
        let plan = ReplayPlan(recording: lines, config: config)
        guard !plan.ticks.isEmpty else { throw ReplayComparisonError.emptyRecording }

        let sessionRecord: SessionRecord? = lines.lazy.compactMap {
            if case .session(let record) = $0 { return record }
            return nil
        }.first
        let calibration = options.deviceOffsets.map {
            DeviceCalibration(table: $0, receiver: sessionRecord?.receiver ?? sessionRecord?.deviceModel)
        }

        var runs: [PositioningStrategyID: [StrategyEpoch]] = [:]
        for id in unique {
            do {
                runs[id] = try StrategyRun.run(
                    plan: plan, layout: layout, config: config, strategyID: id, registry: registry,
                    deviceCalibration: calibration
                )
            } catch let error as PositioningStrategyError {
                throw ReplayComparisonError.unknownStrategy(error)
            }
        }

        let truthRecords: [TruthRecord] = lines.compactMap {
            if case .truth(let record) = $0 { return record }
            return nil
        }
        return ReplayComparisonResult(
            recordingName: recordingName,
            recordingLineCount: lines.count,
            recordingSHA256: sha256Hex(Array(recordingJSONL.utf8)),
            layout: layout,
            session: rawSessionObject(recordingJSONL: recordingJSONL),
            origin: RecordingOrigin.resolve(session: sessionRecord, fileName: recordingName),
            config: config,
            truth: TruthTrack(records: truthRecords),
            strategies: unique.map { ReplayStrategyInfo(id: $0, label: registry.label(for: $0) ?? $0.rawValue) },
            runs: runs,
            deviceOffsets: calibration?.report
        )
    }

    static func decodeLayout(_ data: Data) throws -> LayoutData {
        let decoder = JSONDecoder()
        do {
            return try decoder.decode(LayoutData.self, from: data)
        } catch let direct {
            struct Wrapped: Decodable { let layout: LayoutData }
            if let wrapped = try? decoder.decode(Wrapped.self, from: data) { return wrapped.layout }
            throw ReplayComparisonError.layoutUnreadable("\(direct)")
        }
    }
}
