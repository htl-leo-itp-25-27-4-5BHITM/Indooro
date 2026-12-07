import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif

public enum BeaconMeasurementSource: String, Hashable, CaseIterable {
    case ranging
    case rssi
}

/// Schluessel fuer Kalman-Filter: Die beiden Distanzmodelle (CoreLocation-Ranging und
/// RSSI-Pfadverlust) werden nie im selben Filter gemischt.
struct BeaconSourceKey: Hashable {
    let beaconName: String
    let source: BeaconMeasurementSource
}

public struct BeaconSourceMeasurement {
    public var distanceMeters: Double
    public var quality: Float
    public var rssi: Int
    public var lastSeenAt: TimeInterval
}

public struct BeaconMeasurementSelection {
    let beaconName: String
    public let source: BeaconMeasurementSource
    public let measurement: BeaconSourceMeasurement
}

/// Haelt pro (Beacon, Quelle) Kalman-Filter und letzte Messung und entscheidet je Tick,
/// welche Quelle ein Beacon liefert: Ranging solange es juenger als das Stale-Alter ist,
/// sonst RSSI. Callbacks speichern nur; geloest wird ausschliesslich ueber `solveTick`.
public final class BeaconMeasurementStore {
    private let config: BeaconPositioningConfig

    private var anchors: [String: SIMD2<Float>] = [:]
    private var filters: [BeaconSourceKey: KalmanFilter] = [:]
    private var timeFilters: [BeaconSourceKey: TimeConstantFilter] = [:]
    /// Referenz-RSSI je Beacon aus Layout/Registry (`measuredPowerDbm`), Vorrang 1 in `ReferenceRSSI.select`.
    private var referenceRSSI: [String: Double] = [:]
    private var measurements: [BeaconSourceKey: BeaconSourceMeasurement] = [:]
    /// Spike gate: consistent spikes of one (beacon, source) that wait for confirmation (`outlierRejection`).
    private var pending: [BeaconSourceKey: PendingSpike] = [:]
    /// Last reading that passed the gate (unfiltered). The gate compares with it, not with the filtered value, so
    /// the lag of the per-beacon filter cannot make a walker's own movement look like a spike.
    private var lastAccepted: [BeaconSourceKey: Double] = [:]
    /// Gated readings (`<beacon>/<source>`) and beacons expired by a clock step since the last `takeDiagnostics`.
    private var gatedSinceTake: Set<String> = []
    private var clockExpiredSinceTake: Set<String> = []

    private struct PendingSpike {
        var value: Double
        var lastAt: TimeInterval
        var count: Int
    }

    /// Ranging-Callbacks seit dem letzten Tick (nur Diagnose / Test des Vertrags).
    private(set) var callbacksSinceLastTick = 0
    /// Anzahl der Loesungen; wird nur von `solveTick` erhoeht.
    private(set) var solveCount = 0

    public init(config: BeaconPositioningConfig) {
        self.config = config
    }

    // MARK: - Layout

    /// Legt fuer jeden Beacon beide Filter lazy an und verwirft Filter/Messungen entfernter Beacons.
    /// `referenceRSSI`: optionale Referenz-RSSI (dBm bei 1 m) je Beacon-Name aus Layout oder Registry.
    public func syncBeacons(
        _ beacons: [(name: String, point: SIMD2<Float>)],
        referenceRSSI references: [String: Double] = [:]
    ) {
        var updatedAnchors: [String: SIMD2<Float>] = [:]
        var updatedTimeFilters: [BeaconSourceKey: TimeConstantFilter] = [:]
        var updatedFilters: [BeaconSourceKey: KalmanFilter] = [:]
        var updatedMeasurements: [BeaconSourceKey: BeaconSourceMeasurement] = [:]

        for beacon in beacons {
            updatedAnchors[beacon.name] = beacon.point
            for source in BeaconMeasurementSource.allCases {
                let key = BeaconSourceKey(beaconName: beacon.name, source: source)
                updatedFilters[key] = filters[key] ?? KalmanFilter(processNoise: 0.02, measurementNoise: 4.0)
                updatedTimeFilters[key] = timeFilters[key] ?? TimeConstantFilter(
                    tau: config.distanceFilterTimeConstantSeconds,
                    maxDt: config.staleMeasurementSeconds
                )
                updatedMeasurements[key] = measurements[key]
            }
        }

        anchors = updatedAnchors
        filters = updatedFilters
        timeFilters = updatedTimeFilters
        measurements = updatedMeasurements
        pending = pending.filter { anchors[$0.key.beaconName] != nil }
        lastAccepted = lastAccepted.filter { anchors[$0.key.beaconName] != nil }
        referenceRSSI = references.filter { anchors[$0.key] != nil }
    }

    /// Referenz-RSSI des Layouts/der Registry fuer einen Beacon (`nil` = keine hinterlegt).
    func layoutReferenceRSSI(for beaconName: String) -> Double? {
        referenceRSSI[beaconName]
    }

    public func clearMeasurements() {
        measurements.removeAll()
        pending.removeAll()
        lastAccepted.removeAll()
        for filter in filters.values {
            filter.reset()
        }
        for key in Array(timeFilters.keys) {
            timeFilters[key]?.reset()
        }
        callbacksSinceLastTick = 0
    }

    // MARK: - Recording (kein Loesen)

    /// Speichert eine Ranging-Messung. Gueltig nur mit negativem RSSI und endlicher,
    /// positiver Accuracy; ungueltige Callbacks gelten nicht als frisch.
    /// Liefert die gefilterte Distanz oder `nil` bei ungueltigem Callback.
    @discardableResult
    public func recordRanging(
        beaconName: String,
        accuracy: Double,
        rssi: Int,
        quality: Float,
        timestamp: TimeInterval
    ) -> Double? {
        callbacksSinceLastTick += 1
        let key = BeaconSourceKey(beaconName: beaconName, source: .ranging)
        guard filters[key] != nil, accuracy.isFinite, accuracy > 0, rssi < 0 else {
            return nil
        }

        let bounded = min(
            Double(config.maxDistanceMeters),
            max(Double(config.minDistanceMeters), accuracy)
        )
        guard admit(bounded, key: key, at: timestamp) else {
            return nil
        }
        let filtered: Double
        switch config.filterKind {
        case .kalman:
            filtered = filters[key]?.filter(bounded) ?? bounded
        case .timeConstant:
            // Im logarithmischen Gebiet filtern: relativer Distanzfehler = konstanter dB-Fehler.
            let smoothed = timeFilters[key]?.update(10 * log10(bounded), at: timestamp) ?? 10 * log10(bounded)
            filtered = pow(10, smoothed / 10)
        }
        let clamped = boundedDistance(filtered)
        measurements[key] = BeaconSourceMeasurement(
            distanceMeters: clamped,
            quality: quality,
            rssi: rssi,
            lastSeenAt: timestamp
        )
        return clamped
    }

    /// Klemmt eine Distanz auf `minDistanceMeters ... maxDistanceMeters`. Werte innerhalb von
    /// `distanceBoundEpsilonMeters` einer Grenze rasten exakt auf der Grenze ein: der dB-Hin-und-Rueck-Weg
    /// (`pow(10, 10 * log10(d) / 10)`) liefert fuer d = 11 auf Glibc 10.999999999999996, auf Darwin 11.0 oder mehr.
    /// Ohne das Einrasten entschiede der Grenzvergleich in `activeMeasurements` je nach libm anders (macOS-CI: ein Beacon
    /// weniger an genau einem Tick). Eine gesaettigte Messung (== max) bleibt in der Loesung, wie im Solver (`<=`).
    func boundedDistance(_ distance: Double) -> Double {
        let lower = Double(config.minDistanceMeters)
        let upper = Double(config.maxDistanceMeters)
        let epsilon = Double(config.distanceBoundEpsilonMeters)
        if distance >= upper - epsilon { return upper }
        if distance <= lower + epsilon { return lower }
        return distance
    }

    /// RSSI-Samples eines Beacons werden nur verarbeitet, solange kein frisches Ranging vorliegt.
    func shouldUseRSSI(for beaconName: String, at timestamp: TimeInterval) -> Bool {
        !hasFreshMeasurement(beaconName: beaconName, source: .ranging, at: timestamp)
    }

    /// Speichert eine RSSI-basierte Messung; `rawDistance` wird durch den RSSI-Filter
    /// dieses Beacons geglaettet. Liefert die gefilterte Distanz.
    @discardableResult
    func recordRSSI(
        beaconName: String,
        rawDistance: Double,
        rssi: Int,
        quality: Float,
        timestamp: TimeInterval
    ) -> Double {
        let key = BeaconSourceKey(beaconName: beaconName, source: .rssi)
        guard admit(rawDistance, key: key, at: timestamp) else {
            return measurements[key]?.distanceMeters ?? rawDistance
        }
        let filtered: Double
        switch config.filterKind {
        case .kalman:
            filtered = filters[key]?.filter(rawDistance) ?? rawDistance
        case .timeConstant:
            let log = 10 * log10(max(rawDistance, 1e-6))
            filtered = pow(10, (timeFilters[key]?.update(log, at: timestamp) ?? log) / 10)
        }
        measurements[key] = BeaconSourceMeasurement(
            distanceMeters: filtered,
            quality: quality,
            rssi: rssi,
            lastSeenAt: timestamp
        )
        return filtered
    }

    /// RSSI-Pfad der Pipeline: `.timeConstant` glaettet den Fenstermittelwert in dB und rechnet erst danach in
    /// Meter um; `.kalman` rechnet zuerst um und filtert die Distanz (Altverhalten). Liefert die Distanz.
    @discardableResult
    func recordRSSI(
        beaconName: String,
        averageRSSI: Double,
        referenceRSSI reference: Double,
        quality: Float,
        timestamp: TimeInterval
    ) -> Double {
        let key = BeaconSourceKey(beaconName: beaconName, source: .rssi)
        // The gate compares the unfiltered distance of this window with the held (filtered) distance.
        let candidate = PositioningPipeline.rssiDistance(rssi: averageRSSI, txPower: reference, config: config)
        guard admit(candidate, key: key, at: timestamp) else {
            return measurements[key]?.distanceMeters ?? candidate
        }
        let distance: Double
        switch config.filterKind {
        case .kalman:
            let raw = PositioningPipeline.rssiDistance(rssi: averageRSSI, txPower: reference, config: config)
            distance = boundedDistance(filters[key]?.filter(raw) ?? raw)
        case .timeConstant:
            let smoothed = timeFilters[key]?.update(averageRSSI, at: timestamp) ?? averageRSSI
            distance = boundedDistance(PositioningPipeline.rssiDistance(rssi: smoothed, txPower: reference, config: config))
        }
        measurements[key] = BeaconSourceMeasurement(
            distanceMeters: distance,
            quality: quality,
            rssi: Int(averageRSSI.rounded()),
            lastSeenAt: timestamp
        )
        return distance
    }

    // MARK: - Selection

    func hasFreshMeasurement(
        beaconName: String,
        source: BeaconMeasurementSource,
        at timestamp: TimeInterval
    ) -> Bool {
        guard let measurement = measurements[BeaconSourceKey(beaconName: beaconName, source: source)] else {
            return false
        }
        return isHeldFresh(measurement, at: timestamp)
    }

    func measurement(beaconName: String, source: BeaconMeasurementSource) -> BeaconSourceMeasurement? {
        measurements[BeaconSourceKey(beaconName: beaconName, source: source)]
    }

    /// Ranging, solange frisch; sonst RSSI, solange frisch; sonst keine Messung.
    public func selection(for beaconName: String, at timestamp: TimeInterval) -> BeaconMeasurementSelection? {
        for source in [BeaconMeasurementSource.ranging, .rssi] {
            if hasFreshMeasurement(beaconName: beaconName, source: source, at: timestamp),
               let measurement = measurement(beaconName: beaconName, source: source) {
                return BeaconMeasurementSelection(beaconName: beaconName, source: source, measurement: measurement)
            }
        }
        return nil
    }

    /// Verwirft veraltete Messungen und setzt den zugehoerigen Filter zurueck.
    func expireStaleMeasurements(at timestamp: TimeInterval) {
        for (key, measurement) in measurements where !isHeldFresh(measurement, at: timestamp) {
            // Age below -clockSkewToleranceSeconds: the clock stepped back (design D3).
            if timestamp - measurement.lastSeenAt < -config.clockSkewToleranceSeconds {
                clockExpiredSinceTake.insert(key.beaconName)
            }
            measurements[key] = nil
            pending[key] = nil
            lastAccepted[key] = nil
            filters[key]?.reset()
            timeFilters[key]?.reset()
        }
    }

    /// Eingang des Solvers: eine Messung pro Beacon aus der gewaehlten Quelle.
    /// Anzahl der Beacons mit gueltiger, frischer Messung (Anzeige und Tests ausserhalb des Pakets).
    public func activeMeasurementCount(at timestamp: TimeInterval) -> Int {
        activeMeasurements(at: timestamp).count
    }

    public func activeMeasurements(at timestamp: TimeInterval) -> [BeaconAnchorMeasurement] {
        anchors.keys.sorted().compactMap { name in
            guard let anchor = anchors[name],
                  let selected = selection(for: name, at: timestamp) else {
                return nil
            }
            let measurement = selected.measurement
            guard measurement.distanceMeters > 0,
                  measurement.distanceMeters <= Double(config.maxDistanceMeters), // saturated (== max) stays in, like the solver's `<=`
                  measurement.quality > 0 else {
                return nil
            }
            return BeaconAnchorMeasurement(
                beaconName: name,
                anchorPoint: anchor,
                distanceMeters: Float(measurement.distanceMeters),
                quality: measurement.quality,
                ageSeconds: Float(max(0, timestamp - measurement.lastSeenAt))
            )
        }
    }

    // MARK: - Diagnostics

    /// Spike test of design D1: the new value differs from the held one by more than
    /// `outlierMarginMeters + outlierMaxRadialSpeed * dt` AND the larger over the smaller exceeds `outlierRatio`.
    /// Both conditions are needed: the absolute term protects fast legitimate changes after a gap, the ratio term
    /// protects near-field noise. A non-finite `dt` counts as zero.
    static func isSpike(_ value: Double, held: Double, dt: TimeInterval, config: BeaconPositioningConfig) -> Bool {
        let elapsed = dt.isFinite ? max(0, dt) : 0
        let low = min(value, held)
        guard low > 0 else { return false }
        return abs(value - held) > config.outlierMarginMeters + config.outlierMaxRadialSpeed * elapsed
            && max(value, held) / low > config.outlierRatio
    }

    /// Spike gate in front of the per-beacon filter. `true`: the value goes on to the filter (and `pending` is
    /// cleared or, after confirmation, the filter is reset so that it starts at the value). `false`: the value is
    /// held as pending; the held measurement is not refreshed and ages out through the stale rule.
    private func admit(_ value: Double, key: BeaconSourceKey, at timestamp: TimeInterval) -> Bool {
        guard config.outlierRejection else {
            pending[key] = nil
            return true
        }
        guard let held = measurements[key], isHeldFresh(held, at: timestamp) else {
            pending[key] = nil
            lastAccepted[key] = value
            return true
        }
        let dt = timestamp - held.lastSeenAt
        guard Self.isSpike(value, held: lastAccepted[key] ?? held.distanceMeters, dt: dt, config: config) else {
            pending[key] = nil
            lastAccepted[key] = value
            return true
        }
        var entry = PendingSpike(value: value, lastAt: timestamp, count: 1)
        if let previous = pending[key],
           !Self.isSpike(value, held: previous.value, dt: timestamp - previous.lastAt, config: config) {
            entry.count = previous.count + 1
        }
        if entry.count >= max(1, config.outlierConfirmations) {
            pending[key] = nil
            lastAccepted[key] = value
            filters[key]?.reset()
            timeFilters[key]?.reset()
            return true
        }
        pending[key] = entry
        gatedSinceTake.insert("\(key.beaconName)/\(key.source.rawValue)")
        return false
    }

    /// Age window of a fresh measurement: `[-clockSkewToleranceSeconds, staleMeasurementSeconds)`.
    private func isHeldFresh(_ measurement: BeaconSourceMeasurement, at timestamp: TimeInterval) -> Bool {
        let age = timestamp - measurement.lastSeenAt
        return age >= -config.clockSkewToleranceSeconds && age < config.staleMeasurementSeconds
    }

    /// Gated and clock-expired names since the last call; clears them.
    func takeDiagnostics() -> PositioningDiagnostics {
        let result = PositioningDiagnostics(
            gatedMeasurements: gatedSinceTake.sorted(),
            droppedBeacon: nil,
            clockExpired: clockExpiredSinceTake.sorted()
        )
        gatedSinceTake.removeAll()
        clockExpiredSinceTake.removeAll()
        return result
    }

    // MARK: - Tick

    /// Genau eine Loesung pro Tick, unabhaengig davon, wie viele Callbacks eintrafen.
    func solveTick<Result>(
        at timestamp: TimeInterval,
        _ solve: ([BeaconAnchorMeasurement]) -> Result
    ) -> Result {
        expireStaleMeasurements(at: timestamp)
        solveCount += 1
        callbacksSinceLastTick = 0
        return solve(activeMeasurements(at: timestamp))
    }
}
