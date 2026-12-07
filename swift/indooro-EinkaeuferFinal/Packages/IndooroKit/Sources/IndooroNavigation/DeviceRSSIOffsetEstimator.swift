import Foundation

/// One recording for the offset estimator. Receiver and origin are always read from the recording's own session
/// line (`receiver ?? deviceModel`, `RecordingOrigin.resolve`); there is deliberately no way to declare either.
public struct DeviceOffsetInput {
    public let name: String
    public let lines: [NavigationRecordLine]

    public init(name: String, lines: [NavigationRecordLine]) {
        self.name = name
        self.lines = lines
    }

    var session: SessionRecord? {
        for line in lines {
            if case .session(let record) = line { return record }
        }
        return nil
    }

    /// `receiver`, else `deviceModel`; `nil` without a session line or without either field.
    public var receiver: String? {
        guard let session else { return nil }
        return session.receiver ?? session.deviceModel
    }

    public var origin: RecordingOrigin {
        RecordingOrigin.resolve(session: session, fileName: name)
    }
}

/// Reasons a whole fit is refused (nothing is guessed or written).
public enum DeviceRSSIOffsetFitError: Error, Equatable, CustomStringConvertible {
    case mixedOrigins([RecordingOrigin])
    case unknownOrigin(name: String)
    case noSession(name: String)
    case referenceMissing(String)
    case noInput

    public var description: String {
        switch self {
        case .mixedOrigins(let origins):
            return "mixedOrigins: inputs have different origins (\(origins.map(\.rawValue).joined(separator: ", ")))"
        case .unknownOrigin(let name):
            return "unknownOrigin: \(name) has no explicit origin (legacy recording or origin missing)"
        case .noSession(let name):
            return "noSession: \(name) has no session line with a receiver or deviceModel"
        case .referenceMissing(let receiver):
            return "referenceMissing: no input from the reference receiver \(receiver)"
        case .noInput:
            return "noInput: no recording given"
        }
    }
}

/// Result of a fit. `table` always has the origin of the inputs; it holds the reference entries (offset 0, zero
/// counts) and one entry per receiver and source that passed the limits. `producedEntries` counts entries of
/// receivers other than the reference.
public struct DeviceOffsetFit {
    public var table: DeviceRSSIOffsetTable
    public var rejections: [DeviceRSSIOffsetEstimator.Rejection]
    public var skipped: DeviceRSSIOffsetEstimator.SkipCounts
    public var producedEntries: Int
}

/// Truth position of a measurement time for the estimator. Same hold rule as `TruthTrack` of `IndooroReplay`
/// (`IndooroNavigation` must not depend on it), with one stricter rule: interpolation only between two
/// consecutive records at most `maxGapS` apart, so a straight line between far-apart markers is never assumed.
struct DeviceOffsetTruth {
    private struct Point { var t: Double; var x: Double; var y: Double }

    static let holdEpsilon = 1e-6

    private let markers: [Point]
    private let continuous: [Point]
    private let holds: [(start: Double, end: Double, x: Double, y: Double)]
    let maxGapS: Double

    init(records: [TruthRecord], maxGapS: Double = DeviceRSSIOffsetEstimator.Limits().maxTruthGapS) {
        self.maxGapS = maxGapS
        func sorted(_ records: [TruthRecord]) -> [Point] {
            records.enumerated()
                .filter { $0.element.t.isFinite && $0.element.x.isFinite && $0.element.y.isFinite }
                .sorted { $0.element.t == $1.element.t ? $0.offset < $1.offset : $0.element.t < $1.element.t }
                .map { Point(t: $0.element.t, x: Double($0.element.x), y: Double($0.element.y)) }
        }
        markers = sorted(records.filter { $0.kind != .continuous })
        continuous = sorted(records.filter { $0.kind == .continuous })
        var found: [(start: Double, end: Double, x: Double, y: Double)] = []
        var i = 0
        while i < markers.count {
            var j = i
            while j + 1 < markers.count,
                  abs(markers[j + 1].x - markers[i].x) < Self.holdEpsilon,
                  abs(markers[j + 1].y - markers[i].y) < Self.holdEpsilon {
                j += 1
            }
            if j > i { found.append((markers[i].t, markers[j].t, markers[i].x, markers[i].y)) }
            i = j + 1
        }
        holds = found
    }

    func position(at t: Double) -> (x: Double, y: Double)? {
        guard t.isFinite else { return nil }
        if let first = continuous.first, let last = continuous.last, t >= first.t, t <= last.t {
            return interpolate(continuous, at: t)
        }
        for hold in holds where t >= hold.start && t <= hold.end { return (hold.x, hold.y) }
        return interpolate(markers, at: t)
    }

    private func interpolate(_ points: [Point], at t: Double) -> (x: Double, y: Double)? {
        var low = 0
        var high = points.count
        while low < high {
            let mid = (low + high) / 2
            if points[mid].t < t { low = mid + 1 } else { high = mid }
        }
        guard low < points.count else { return nil }
        let next = points[low]
        if next.t == t { return (next.x, next.y) }
        guard low > 0 else { return nil }
        let previous = points[low - 1]
        let span = next.t - previous.t
        guard span > 0, span <= maxGapS else { return nil }
        let fraction = (t - previous.t) / span
        return (previous.x + fraction * (next.x - previous.x), previous.y + fraction * (next.y - previous.y))
    }
}

/// Model-free paired estimate of the RSSI offset between receivers (design D3): measurements are grouped by
/// (source, beacon, 1 m truth cell), the cell medians of two receivers are compared, the offset is the median of
/// the differences. No path loss model, no layout. Deterministic, no random numbers.
public enum DeviceRSSIOffsetEstimator {
    /// The numbers are design guesses (D3), not measured: they are replaced after the first real pairing.
    public struct Limits: Equatable {
        public var maxTruthGapS = 2.0
        public var minSamplesPerCell = 3
        public var minPairs = 30
        public var minBeacons = 3
        public var minCells = 8
        public var validRSSI = -110...(-20)
        public var maxAbsOffsetDb = DeviceRSSIOffsetTable.maxAbsOffsetDb

        public init() {}
    }

    public enum RejectionReason: String, Comparable {
        case tooFewPairs, tooFewBeacons, tooFewCells, implausible

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Rejection: Equatable {
        public var receiver: String
        public var source: MeasurementSourceKind
        public var reason: RejectionReason

        public init(receiver: String, source: MeasurementSourceKind, reason: RejectionReason) {
            self.receiver = receiver
            self.source = source
            self.reason = reason
        }
    }

    public struct SkipCounts: Equatable {
        /// Measurements with an RSSI outside the valid range (including the sentinels 0 and 127).
        public var invalidRSSI = 0
        /// Measurements without a truth position at their time.
        public var noTruth = 0
        /// (receiver, key) cells dropped for having fewer than `minSamplesPerCell` samples.
        public var sparseKeys = 0
    }

    // MARK: Statistics

    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
    }

    /// Median absolute deviation (not scaled).
    static func mad(_ values: [Double]) -> Double {
        let centre = median(values)
        return median(values.map { abs($0 - centre) })
    }

    // MARK: Fit

    private struct Key: Hashable {
        var source: MeasurementSourceKind
        var beacon: String
        var cellX: Int
        var cellY: Int
    }

    /// - Throws: `DeviceRSSIOffsetFitError` for input that cannot give an honest table.
    public static func fit(
        _ inputs: [DeviceOffsetInput], reference: String, limits: Limits = Limits()
    ) throws -> DeviceOffsetFit {
        guard !inputs.isEmpty else { throw DeviceRSSIOffsetFitError.noInput }
        // Provenance first (D4): nothing is computed from input that cannot be labelled.
        for input in inputs where input.receiver == nil { throw DeviceRSSIOffsetFitError.noSession(name: input.name) }
        for input in inputs where input.origin == .unknown { throw DeviceRSSIOffsetFitError.unknownOrigin(name: input.name) }
        let origins = Set(inputs.map(\.origin))
        guard origins.count == 1, let origin = origins.first else {
            throw DeviceRSSIOffsetFitError.mixedOrigins(origins.sorted { $0.rawValue < $1.rawValue })
        }
        guard inputs.contains(where: { $0.receiver == reference }) else {
            throw DeviceRSSIOffsetFitError.referenceMissing(reference)
        }

        var skipped = SkipCounts()
        var samples: [String: [Key: [Double]]] = [:]
        for input in inputs {
            guard let receiver = input.receiver else { continue }
            let truth = DeviceOffsetTruth(
                records: input.lines.compactMap { if case .truth(let record) = $0 { return record } else { return nil } },
                maxGapS: limits.maxTruthGapS
            )
            for line in input.lines {
                guard case .measurement(let record) = line else { continue }
                guard limits.validRSSI.contains(record.rssi) else { skipped.invalidRSSI += 1; continue }
                guard let position = truth.position(at: record.t) else { skipped.noTruth += 1; continue }
                let key = Key(
                    source: record.source, beacon: record.beacon,
                    cellX: Int(position.x.rounded(.down)), cellY: Int(position.y.rounded(.down))
                )
                samples[receiver, default: [:]][key, default: []].append(Double(record.rssi))
            }
        }

        // Cell values: median of the pooled samples, keys with too few samples dropped (counted).
        var cellValues: [String: [Key: Double]] = [:]
        for (receiver, keyed) in samples {
            for (key, values) in keyed {
                if values.count >= limits.minSamplesPerCell {
                    cellValues[receiver, default: [:]][key] = median(values)
                } else {
                    skipped.sparseKeys += 1
                }
            }
        }

        var entries: [DeviceRSSIOffsetEntry] = []
        var rejections: [Rejection] = []
        let referenceCells = cellValues[reference] ?? [:]
        let referenceSources = Set(samples[reference]?.keys.map(\.source) ?? [])
        for source in referenceSources.sorted(by: { $0.rawValue < $1.rawValue }) {
            entries.append(DeviceRSSIOffsetEntry(
                receiver: reference, source: source, offsetDb: 0, sigmaDb: 0, standardErrorDb: 0,
                pairs: 0, beacons: 0, cells: 0
            ))
        }

        var produced = 0
        let others = samples.keys.filter { $0 != reference }.sorted()
        for receiver in others {
            let own = cellValues[receiver] ?? [:]
            let sources = Set(samples[receiver]?.keys.map(\.source) ?? [])
            for source in sources.sorted(by: { $0.rawValue < $1.rawValue }) where referenceSources.contains(source) {
                let shared = own.keys.filter { $0.source == source && referenceCells[$0] != nil }
                    .sorted { ($0.beacon, $0.cellX, $0.cellY) < ($1.beacon, $1.cellX, $1.cellY) }
                let differences = shared.map { own[$0]! - referenceCells[$0]! }
                let beacons = Set(shared.map(\.beacon)).count
                let cells = Set(shared.map { "\($0.cellX),\($0.cellY)" }).count
                var failed: [RejectionReason] = []
                if shared.count < limits.minPairs { failed.append(.tooFewPairs) }
                if beacons < limits.minBeacons { failed.append(.tooFewBeacons) }
                if cells < limits.minCells { failed.append(.tooFewCells) }
                guard failed.isEmpty else {
                    rejections += failed.map { Rejection(receiver: receiver, source: source, reason: $0) }
                    continue
                }
                let offset = median(differences)
                guard abs(offset) <= limits.maxAbsOffsetDb else {
                    rejections.append(Rejection(receiver: receiver, source: source, reason: .implausible))
                    continue
                }
                let sigma = 1.4826 * mad(differences)
                entries.append(DeviceRSSIOffsetEntry(
                    receiver: receiver, source: source, offsetDb: offset, sigmaDb: sigma,
                    standardErrorDb: 1.2533 * sigma / Double(shared.count).squareRoot(),
                    pairs: shared.count, beacons: beacons, cells: cells
                ))
                produced += 1
            }
        }
        rejections.sort { ($0.receiver, $0.source.rawValue, $0.reason) < ($1.receiver, $1.source.rawValue, $1.reason) }
        let table = DeviceRSSIOffsetTable(origin: origin, reference: reference, entries: entries)
        return DeviceOffsetFit(table: table, rejections: rejections, skipped: skipped, producedEntries: produced)
    }
}
