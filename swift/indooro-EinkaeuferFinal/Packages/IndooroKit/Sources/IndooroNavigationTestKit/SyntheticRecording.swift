import IndooroModels
import Foundation
#if canImport(simd)
import simd
#endif
import IndooroNavigation

/// Signal constants of the synthetic generator. They are assumptions (simulator defaults of
/// `docs/engineering/research/beacon-signal/PARAMETERS.md`), deliberately NOT the solver defaults, so that a fixture
/// cannot confirm the pipeline with its own constants (fix-positioning-pipeline-defects D5). Not measurements.
public struct SignalTruth: Equatable, Sendable {
    /// RSSI at 1 m in dBm.
    public var p1m = -65.0
    public var exponent = 2.3
    /// Per-beacon offset, N(0, sigma) in dB, drawn once per beacon from the seeded generator.
    public var beaconOffsetSigmaDB = 1.5
    /// Per-packet fast fading, N(0, sigma) in dB.
    public var fadingSigmaDB = 3.5
    public var packetIntervalSeconds = 0.5
    public var packetLoss = 0.1
    public var sensitivityDBm = -95.0
    /// Ranging is aggregated once per window (mean of the packets of the window, rounded).
    public var rangingWindowSeconds = 1.0

    public init() {}
}

/// Which generator `SyntheticRecording` uses.
public enum SignalModel: Equatable, Sendable {
    /// Old generator: distance plus Gaussian metres, ranging per tick, RSSI from the solver's own constants
    /// (-72 dBm, exponent 2.8). Circular; kept only for golden traces and the baseline comparison.
    case legacyCircular
    case signalTruth(SignalTruth)
}

/// Baut synthetische Aufzeichnungen (`NavigationRecordLine`) aus Wahrheitsbewegungen auf dem Demo-Layout
/// mit eingespeisten Beacons. Je Tick (0.35 s) entstehen Messzeilen aller Beacons in Reichweite
/// (Distanz + Gauss-Rauschen), eine Wahrheitszeile und optional Ereignisse.
public struct SyntheticRecording {
    public let layout: LayoutData
    public let beacons: [(name: String, point: SIMD2<Float>)]
    public var source: MeasurementSourceKind = .ranging
    public var noiseSigmaMeters = 0.3
    public var beaconDropoutProbability = 0.0
    public var tick: TimeInterval = 0.35
    /// Default: non-circular `SignalTruth`. Golden traces pin `.legacyCircular`.
    public var signalModel: SignalModel = .signalTruth(SignalTruth())

    public private(set) var lines: [NavigationRecordLine] = []
    public private(set) var clock: TimeInterval
    private var rng: SplitMix64
    private let range: Float = 10.5
    private var beaconOffsets: [String: Double] = [:]
    private let origin: TimeInterval
    private var rangingWindowStart: TimeInterval
    private var windowRSSI: [String: [Double]] = [:]

    public init(layout: LayoutData, seed: UInt64, start: TimeInterval = 1_000_000) {
        self.layout = layout
        beacons = NavigationReplay.layoutBeacons(layout)
        clock = start
        origin = start
        rangingWindowStart = start
        rng = SplitMix64(seed: seed)
        lines.append(.layout(LayoutRecord(t: start, layoutId: layout.layoutId, revision: 1, shopName: layout.shopName)))
    }

    // MARK: Ereignisse

    public mutating func event(_ kind: NavigationEventKind, plan: [RecordedStop]? = nil, x: Float? = nil, y: Float? = nil, optimize: Bool? = nil) {
        lines.append(.event(EventRecord(t: clock, kind: kind, plan: plan, x: x, y: y, optimize: optimize)))
    }

    // MARK: Bewegung

    public mutating func stand(at point: SIMD2<Float>, seconds: TimeInterval) {
        for _ in 0..<Int((seconds / tick).rounded()) {
            emit(truth: point)
        }
    }

    /// `outlierEvery`: in jedem n-ten Tick meldet ein Beacon eine um `outlierMeters` zu grosse Distanz (Einzelausreisser).
    public mutating func walk(_ polyline: [SIMD2<Float>], speed: Double, outlierEvery: Int? = nil, outlierMeters: Float = 6) {
        let path = SyntheticWalk(polyline: polyline, speedMetersPerSecond: speed)
        let steps = Int((Double(path.totalLength) / speed / tick).rounded(.up))
        for step in 0...steps {
            let truth = path.truth(atDistance: Float(speed * tick * Double(step)))
            var spike: Float = 0
            if let outlierEvery, step > 0, step % outlierEvery == 0 {
                spike = outlierMeters
            }
            emit(truth: truth, rangeSpike: spike)
        }
    }

    /// Alle Beacons verstummen (Truth laeuft weiter, z. B. waehrend eines Funklochs).
    public mutating func blackout(seconds: TimeInterval, truth: SIMD2<Float>) {
        for _ in 0..<Int((seconds / tick).rounded()) {
            emit(truth: truth, visible: false)
        }
    }

    private mutating func emit(truth: SIMD2<Float>, rangeSpike: Float = 0, visible: Bool = true) {
        lines.append(.truth(TruthRecord(t: clock, x: truth.x, y: truth.y)))
        if visible {
            // Der Beacon mit der kleinsten Distanz uebernimmt den Ausreisser (staerkster Einfluss).
            let spikeBeacon = rangeSpike > 0
                ? beacons.min { simd_length($0.point - truth) < simd_length($1.point - truth) }?.name
                : nil
            for beacon in beacons {
                var distance = simd_length(beacon.point - truth)
                guard distance <= range else { continue }
                if beacon.name == spikeBeacon { distance += rangeSpike }
                if beaconDropoutProbability > 0, rng.nextUnit() < beaconDropoutProbability { continue }
                if case .signalTruth(let signal) = signalModel {
                    emitPackets(of: beacon.name, distance: Double(distance), signal: signal)
                    continue
                }
                switch source {
                case .ranging:
                    let accuracy = max(0.4, Double(distance) + rng.nextGaussian(sigma: noiseSigmaMeters))
                    lines.append(.measurement(MeasurementRecord(
                        t: clock - 0.1, source: .ranging, beacon: beacon.name,
                        rssi: -Int((55 + 4 * distance).rounded()), accuracy: accuracy,
                        proximity: distance < 1 ? .immediate : (distance < 4 ? .near : .far),
                        txPower: nil
                    )))
                case .rssi:
                    for sample in 0..<3 {
                        let rssi = -72 - 28 * log10(Double(max(distance, 0.4))) + rng.nextGaussian(sigma: 1.5)
                        lines.append(.measurement(MeasurementRecord(
                            t: clock - 0.25 + 0.08 * Double(sample), source: .rssi, beacon: beacon.name,
                            rssi: Int(rssi.rounded()), accuracy: nil, proximity: nil, txPower: nil
                        )))
                    }
                }
            }
        }
        if case .signalTruth(let signal) = signalModel {
            flushRanging(signal: signal)
        }
        clock += tick
    }

    // MARK: SignalTruth

    /// Packets of one beacon whose times fall into this tick; RSSI from the truth constants, never from the solver's.
    private mutating func emitPackets(of name: String, distance: Double, signal: SignalTruth) {
        let offset: Double
        if let known = beaconOffsets[name] {
            offset = known
        } else {
            offset = rng.nextGaussian(sigma: signal.beaconOffsetSigmaDB)
            beaconOffsets[name] = offset
        }
        // Packets at multiples of the interval inside (clock - tick, clock].
        var packetTime = ceil((clock - tick + 1e-9 - origin) / signal.packetIntervalSeconds) * signal.packetIntervalSeconds + origin
        while packetTime <= clock + 1e-9 {
            if rng.nextUnit() >= signal.packetLoss {
                let rssi = signal.p1m - 10 * signal.exponent * log10(max(distance, 0.1)) + offset
                    + rng.nextGaussian(sigma: signal.fadingSigmaDB)
                if rssi >= signal.sensitivityDBm {
                    switch source {
                    case .rssi:
                        lines.append(.measurement(MeasurementRecord(
                            t: packetTime, source: .rssi, beacon: name,
                            rssi: Int(rssi.rounded()), accuracy: nil, proximity: nil, txPower: nil
                        )))
                    case .ranging:
                        windowRSSI[name, default: []].append(rssi)
                    }
                }
            }
            packetTime += signal.packetIntervalSeconds
        }
    }

    /// Ranging once per window: mean RSSI of the window's packets, `accuracy` by an illustrative log-distance formula
    /// with the beacon's own measured power (`SignalTruth.p1m`, as a calibrated beacon would advertise it) and exponent
    /// 2.0 (not Apple's algorithm). The model mismatch (exponent 2.0 vs truth 2.3) is intended.
    private mutating func flushRanging(signal: SignalTruth) {
        guard source == .ranging, clock - rangingWindowStart + 1e-9 >= signal.rangingWindowSeconds else { return }
        rangingWindowStart += signal.rangingWindowSeconds
        for beacon in beacons {
            guard let values = windowRSSI[beacon.name], !values.isEmpty else { continue }
            let mean = values.reduce(0, +) / Double(values.count)
            let rssi = Int(mean.rounded())
            let accuracy = pow(10, (signal.p1m - Double(rssi)) / (10 * 2.0))
            lines.append(.measurement(MeasurementRecord(
                t: clock, source: .ranging, beacon: beacon.name,
                rssi: rssi, accuracy: accuracy,
                proximity: accuracy < 1 ? .immediate : (accuracy < 4 ? .near : .far),
                txPower: nil
            )))
        }
        windowRSSI.removeAll()
    }
}
