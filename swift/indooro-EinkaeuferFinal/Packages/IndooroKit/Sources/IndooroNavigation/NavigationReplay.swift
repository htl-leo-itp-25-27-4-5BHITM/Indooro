import IndooroModels
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif

// MARK: - Aufzeichnungsformat (JSON Lines, design.md D11)

/// Ein Stopp eines aufgezeichneten Plans.
public struct RecordedStop: Codable, Equatable {
    public var id: String
    public var title: String
    public var x: Float
    public var y: Float

    public init(id: String, title: String, x: Float, y: Float) {
        self.id = id
        self.title = title
        self.x = x
        self.y = y
    }

    public init(_ stop: NavigationStop) {
        self.init(id: stop.id, title: stop.title, x: stop.mapPoint.x, y: stop.mapPoint.y)
    }

    public var navigationStop: NavigationStop {
        NavigationStop(id: id, title: title, mapPoint: SIMD2(x, y))
    }
}

public enum MeasurementSourceKind: String, Codable, Equatable, Sendable {
    case rssi
    case ranging
}

/// Rohmessung: RSSI-Sample (CoreBluetooth) oder Ranging-Callback (CoreLocation) eines Layout-Beacons.
public struct MeasurementRecord: Codable, Equatable {
    public var t: TimeInterval
    public var source: MeasurementSourceKind
    public var beacon: String
    public var rssi: Int
    public var accuracy: Double?
    public var proximity: BeaconProximityClass?
    public var txPower: Float?

    public init(
        t: TimeInterval,
        source: MeasurementSourceKind,
        beacon: String,
        rssi: Int,
        accuracy: Double? = nil,
        proximity: BeaconProximityClass? = nil,
        txPower: Float? = nil
    ) {
        self.t = t
        self.source = source
        self.beacon = beacon
        self.rssi = rssi
        self.accuracy = accuracy
        self.proximity = proximity
        self.txPower = txPower
    }
}

public struct LayoutRecord: Codable, Equatable {
    public var t: TimeInterval
    public var layoutId: String?
    public var revision: Int
    public var shopName: String?

    public init(t: TimeInterval, layoutId: String? = nil, revision: Int, shopName: String? = nil) {
        self.t = t
        self.layoutId = layoutId
        self.revision = revision
        self.shopName = shopName
    }
}

public enum NavigationEventKind: String, Codable, Equatable {
    case startTour
    case stopDone
    case stopSkipped
    case listChanged
    case replan
    case routeModeToggled
    case calibrate
    case stopTour
    case setTarget
    case clearTarget
}

public struct EventRecord: Codable, Equatable {
    public var t: TimeInterval
    public var kind: NavigationEventKind
    /// Plan, wie ihn die App an die Session gegeben hat (Reihenfolge der App).
    public var plan: [RecordedStop]?
    /// `calibrate` und `setTarget`: Kartenpunkt.
    public var x: Float?
    public var y: Float?
    /// `true`: Replay ordnet `plan` mit `TourPlanner` ab der aktuellen Position neu
    /// (synthetische Fixtures); die App schreibt es nie.
    public var optimize: Bool?

    public init(
        t: TimeInterval,
        kind: NavigationEventKind,
        plan: [RecordedStop]? = nil,
        x: Float? = nil,
        y: Float? = nil,
        optimize: Bool? = nil
    ) {
        self.t = t
        self.kind = kind
        self.plan = plan
        self.x = x
        self.y = y
        self.optimize = optimize
    }
}

/// Bodenwahrheit (Long-Press auf der Karte im Debug-Modus).
public struct TruthRecord: Codable, Equatable {
    public var t: TimeInterval
    public var x: Float
    public var y: Float
    /// Optionaler Referenzpunkt-Marker (`^M[0-9]{1,3}$`, indooro-recording/2); ohne Auswahl entfaellt das Feld.
    public var marker: String?
    /// Art der Bodenwahrheit (indooro-recording/3): Referenzpunkt oder fortlaufende Spur; `nil` bei aelteren Aufnahmen.
    public var kind: TruthKind?

    public init(t: TimeInterval, x: Float, y: Float, marker: String? = nil, kind: TruthKind? = nil) {
        self.t = t
        self.x = x
        self.y = y
        self.marker = marker
        self.kind = kind
    }
}

/// `truth.kind` (indooro-recording/3).
public enum TruthKind: String, Codable, Equatable, CaseIterable {
    case marker, continuous
}

/// Messszenario aus dem Messprotokoll (indooro-recording/2).
public enum SessionScenario: String, Codable, Equatable, CaseIterable {
    case S1, S2, S3, S4
}

/// Rolle der Aufnahme (indooro-recording/2).
public enum SessionRole: String, Codable, Equatable, CaseIterable {
    case calibration, evaluation, exploration
}

/// Herkunft einer Aufnahme (indooro-recording/3). `unknown` ist ein reiner Leserwert (nie im Schreibformat):
/// Er entsteht in `resolve`, wird nicht dekodiert und nicht kodiert.
public enum RecordingOrigin: String, Codable, Equatable, CaseIterable {
    case measured, external, simulated, unknown

    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let value = RecordingOrigin(rawValue: raw), value != .unknown else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath, debugDescription: "Unrecognized recording origin '\(raw)'"
            ))
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        guard self != .unknown else {
            throw EncodingError.invalidValue(self, .init(codingPath: encoder.codingPath, debugDescription: "unknown is a reader-only value"))
        }
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    /// Ergebnis der gemeinsamen Tabelle `recording/schema/origin-resolution.json`: nur eine explizite
    /// `origin`-Angabe einer Sitzung ab `/3` zaehlt; `/2`, fehlende Sitzung und fehlende Angabe ergeben `unknown`.
    /// Der Dateiname beeinflusst das Ergebnis nie (Parameter nur zur Dokumentation und fuer Aufrufer).
    public static func resolve(session: SessionRecord?, fileName: String?) -> RecordingOrigin {
        guard let session, session.schema != "indooro-recording/2" else { return .unknown }
        return session.origin ?? .unknown
    }
}

/// `session.environment` (indooro-recording/3).
public struct RecordingEnvironment: Codable, Equatable {
    public var layoutId: String?
    public var beaconCount: Int?
    public var ceilingHeightM: Double?

    public init(layoutId: String? = nil, beaconCount: Int? = nil, ceilingHeightM: Double? = nil) {
        self.layoutId = layoutId
        self.beaconCount = beaconCount
        self.ceilingHeightM = ceilingHeightM
    }
}

/// Eintrag in `session.beacons` (indooro-recording/3).
public struct DeclaredBeacon: Codable, Equatable {
    public var id: String
    public var x: Double
    public var y: Double
    public var measuredPower: Int?
    public var txPower: Double?
    public var intervalMs: Int?

    public init(id: String, x: Double, y: Double, measuredPower: Int? = nil, txPower: Double? = nil, intervalMs: Int? = nil) {
        self.id = id
        self.x = x
        self.y = y
        self.measuredPower = measuredPower
        self.txPower = txPower
        self.intervalMs = intervalMs
    }
}

/// Quelle `kind: dataset` (externer, oeffentlicher Datensatz).
public struct DatasetSource: Codable, Equatable {
    public var datasetId: String
    public var licence: String
    public var citation: String
    public var converter: String
    public var doi: String?
    public var url: String?
    public var archiveSha256: String?

    public init(
        datasetId: String, licence: String, citation: String, converter: String,
        doi: String? = nil, url: String? = nil, archiveSha256: String? = nil
    ) {
        self.datasetId = datasetId
        self.licence = licence
        self.citation = citation
        self.converter = converter
        self.doi = doi
        self.url = url
        self.archiveSha256 = archiveSha256
    }
}

/// `session.source` (indooro-recording/3), je nach `kind` Simulator oder Datensatz.
public enum RecordingSource: Codable, Equatable {
    case simulator(generator: String, version: String, seed: Int, scenarioId: String, parameterHash: String)
    case dataset(DatasetSource)

    private enum Keys: String, CodingKey { case kind, generator, version, seed, scenarioId, parameterHash }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        switch try container.decode(String.self, forKey: .kind) {
        case "simulator":
            self = .simulator(
                generator: try container.decode(String.self, forKey: .generator),
                version: try container.decode(String.self, forKey: .version),
                seed: try container.decode(Int.self, forKey: .seed),
                scenarioId: try container.decode(String.self, forKey: .scenarioId),
                parameterHash: try container.decode(String.self, forKey: .parameterHash)
            )
        case "dataset":
            self = .dataset(try DatasetSource(from: decoder))
        case let other:
            throw DecodingError.dataCorruptedError(forKey: .kind, in: container, debugDescription: "Unrecognized source kind '\(other)'")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        switch self {
        case .simulator(let generator, let version, let seed, let scenarioId, let parameterHash):
            try container.encode("simulator", forKey: .kind)
            try container.encode(generator, forKey: .generator)
            try container.encode(version, forKey: .version)
            try container.encode(seed, forKey: .seed)
            try container.encode(scenarioId, forKey: .scenarioId)
            try container.encode(parameterHash, forKey: .parameterHash)
        case .dataset(let dataset):
            try container.encode("dataset", forKey: .kind)
            try dataset.encode(to: encoder)
        }
    }
}

/// Erste Zeile einer Aufnahme (indooro-recording/2 und /3). Bewusst ohne Freitext (ausser dem begrenzten
/// `source.citation`), Geraetename oder Geraete-ID. `app`, `deviceModel`, `os` fehlen bei `simulated` und `external`.
public struct SessionRecord: Codable, Equatable {
    public var t: TimeInterval
    public var schema: String
    public var app: String?
    public var deviceModel: String?
    public var os: String?
    public var origin: RecordingOrigin?
    public var receiver: String?
    public var scenario: SessionScenario?
    public var role: SessionRole?
    public var shadowMode: Bool?
    public var environment: RecordingEnvironment?
    public var source: RecordingSource?
    public var beacons: [DeclaredBeacon]?

    public init(
        t: TimeInterval,
        schema: String,
        app: String? = nil,
        deviceModel: String? = nil,
        os: String? = nil,
        origin: RecordingOrigin? = nil,
        receiver: String? = nil,
        scenario: SessionScenario? = nil,
        role: SessionRole? = nil,
        shadowMode: Bool? = nil,
        environment: RecordingEnvironment? = nil,
        source: RecordingSource? = nil,
        beacons: [DeclaredBeacon]? = nil
    ) {
        self.t = t
        self.schema = schema
        self.app = app
        self.deviceModel = deviceModel
        self.os = os
        self.origin = origin
        self.receiver = receiver
        self.scenario = scenario
        self.role = role
        self.shadowMode = shadowMode
        self.environment = environment
        self.source = source
        self.beacons = beacons
    }
}

/// Sync-Marke zur zeitlichen Zuordnung externer Referenzen (`label` = `^sync-[0-9]{1,4}$`).
public struct SyncRecord: Codable, Equatable {
    public var t: TimeInterval
    public var label: String

    public init(t: TimeInterval, label: String) {
        self.t = t
        self.label = label
    }
}

/// Reine Hilfsfunktionen fuer die Metadaten von indooro-recording/2 (ohne UIKit, testbar).
public enum RecordingMetadata {
    public static let schema = "indooro-recording/2"
    /// Schema-Versionen, die dieser Leser kennt (der Schreiber bleibt bis Task 7.1 bei `/2`).
    public static let supportedSchemas = ["indooro-recording/2", "indooro-recording/3"]

    /// ASCII digits U+0030...U+0039 only, judged on Unicode scalars (not `Character`s: `5` + U+0301 is one
    /// grapheme that sorts between "0" and "9").
    private static func isDigits(_ scalars: Substring.UnicodeScalarView, maxCount: Int) -> Bool {
        !scalars.isEmpty && scalars.count <= maxCount && scalars.allSatisfy { (0x30...0x39).contains($0.value) }
    }

    private static func hasScalarPrefix(_ text: String, _ prefix: String) -> Bool {
        text.unicodeScalars.starts(with: prefix.unicodeScalars)
    }

    /// `M<n>` fuer 0...999, sonst `nil`.
    public static func markerLabel(_ number: Int) -> String? {
        guard number >= 0, number <= 999 else { return nil }
        return "M\(number)"
    }

    /// `sync-<n>` fuer 0...9999, sonst `nil`.
    public static func syncLabel(_ number: Int) -> String? {
        guard number >= 0, number <= 9999 else { return nil }
        return "sync-\(number)"
    }

    public static func isValidMarker(_ text: String) -> Bool {
        hasScalarPrefix(text, "M") && isDigits(Substring(text).unicodeScalars.dropFirst(1), maxCount: 3)
    }

    public static func isValidSyncLabel(_ text: String) -> Bool {
        hasScalarPrefix(text, "sync-") && isDigits(Substring(text).unicodeScalars.dropFirst(5), maxCount: 4)
    }

    /// `CFBundleShortVersionString (CFBundleVersion)`, auf erlaubte Zeichen `[0-9A-Za-z .()_-]` und 32 Zeichen begrenzt.
    public static func appString(shortVersion: String?, build: String?) -> String {
        let allowed = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz .()_-")
        let raw = "\(shortVersion ?? "0") (\(build ?? "0"))"
        return String(String(raw.filter { allowed.contains($0) }).prefix(32))
    }

    /// Hardware-Modellkennung (`utsname.machine`), auf `[0-9,_A-Za-z]` und 32 Zeichen begrenzt.
    /// Passt das Ergebnis nicht zum Praefix-Muster, wird `arm64` geschrieben (nie Freitext).
    public static func deviceModelString(machine: String) -> String {
        let allowed = Set("0123456789,_ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
        let cleaned = String(String(machine.filter { allowed.contains($0) }).prefix(32))
        let prefixes = ["iPhone", "iPad", "iPod", "arm64", "x86_64"]
        return prefixes.contains(where: { cleaned.hasPrefix($0) }) ? cleaned : "arm64"
    }

    /// `iOS <major>.<minor>[.<patch>]`.
    public static func osString(major: Int, minor: Int, patch: Int) -> String {
        patch > 0 ? "iOS \(major).\(minor).\(patch)" : "iOS \(major).\(minor)"
    }

    public static func sessionRecord(
        t: TimeInterval,
        shortVersion: String?,
        build: String?,
        machine: String,
        osMajor: Int,
        osMinor: Int,
        osPatch: Int,
        scenario: SessionScenario?,
        role: SessionRole?
    ) -> SessionRecord {
        SessionRecord(
            t: t,
            schema: schema,
            app: appString(shortVersion: shortVersion, build: build),
            deviceModel: deviceModelString(machine: machine),
            os: osString(major: osMajor, minor: osMinor, patch: osPatch),
            scenario: scenario,
            role: role
        )
    }
}

/// Schrittzaehler (CMPedometer). `steps` ist kumulativ seit Aufzeichnungsstart.
public struct StepRecord: Codable, Equatable {
    public var t: TimeInterval
    public var steps: Int
    /// Meter (kumulativ, sofern vom Schrittzaehler geliefert).
    public var distance: Double?
    public var source: String // "pedometer"

    public init(t: TimeInterval, steps: Int, distance: Double? = nil, source: String) {
        self.t = t
        self.steps = steps
        self.distance = distance
        self.source = source
    }
}

/// Kompasspeilung (CLHeading).
public struct HeadingRecord: Codable, Equatable {
    public var t: TimeInterval
    /// Kompasspeilung 0-360, true north wenn verfuegbar.
    public var degrees: Double
    /// Grad, >= 0.
    public var accuracy: Double
    public var source: String // "compass"

    public init(t: TimeInterval, degrees: Double, accuracy: Double, source: String) {
        self.t = t
        self.degrees = degrees
        self.accuracy = accuracy
        self.source = source
    }
}

/// iBeacon, den das Geraet hoerte, der aber zu keinem Beacon im aktiven Layout passt (nur Diagnose; der Replay ignoriert die Zeile).
/// Ohne diese Zeilen waere eine falsch registrierte Hardware in der Aufnahme unsichtbar.
public struct ScanRecord: Codable, Equatable {
    public var t: TimeInterval
    public var major: Int
    public var minor: Int
    public var rssi: Int

    public init(t: TimeInterval, major: Int, minor: Int, rssi: Int) {
        self.t = t
        self.major = major
        self.minor = minor
        self.rssi = rssi
    }
}

/// Eine Zeile der Aufzeichnung: `{"type":"measurement"|"layout"|"event"|"truth"|"step"|"heading"|"scan"|"session"|"sync", ...}`.
public enum NavigationRecordLine: Codable, Equatable {
    case measurement(MeasurementRecord)
    case layout(LayoutRecord)
    case event(EventRecord)
    case truth(TruthRecord)
    case step(StepRecord)
    case heading(HeadingRecord)
    case scan(ScanRecord)
    case session(SessionRecord)
    case sync(SyncRecord)

    private enum TypeKey: String, CodingKey { case type }
    private enum LineType: String, Codable { case measurement, layout, event, truth, step, heading, scan, session, sync }

    /// Nur der Typ einer Zeile; unbekannte Typen werden beim Parsen uebersprungen.
    private struct TypeOnly: Decodable {
        let type: String
    }

    public var timestamp: TimeInterval {
        switch self {
        case .measurement(let record): return record.t
        case .layout(let record): return record.t
        case .event(let record): return record.t
        case .truth(let record): return record.t
        case .step(let record): return record.t
        case .heading(let record): return record.t
        case .scan(let record): return record.t
        case .session(let record): return record.t
        case .sync(let record): return record.t
        }
    }

    public init(from decoder: Decoder) throws {
        let type = try decoder.container(keyedBy: TypeKey.self).decode(LineType.self, forKey: .type)
        switch type {
        case .measurement: self = .measurement(try MeasurementRecord(from: decoder))
        case .layout: self = .layout(try LayoutRecord(from: decoder))
        case .event: self = .event(try EventRecord(from: decoder))
        case .truth: self = .truth(try TruthRecord(from: decoder))
        case .step: self = .step(try StepRecord(from: decoder))
        case .heading: self = .heading(try HeadingRecord(from: decoder))
        case .scan: self = .scan(try ScanRecord(from: decoder))
        case .session: self = .session(try SessionRecord(from: decoder))
        case .sync: self = .sync(try SyncRecord(from: decoder))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: TypeKey.self)
        switch self {
        case .measurement(let record):
            try container.encode(LineType.measurement, forKey: .type)
            try record.encode(to: encoder)
        case .layout(let record):
            try container.encode(LineType.layout, forKey: .type)
            try record.encode(to: encoder)
        case .event(let record):
            try container.encode(LineType.event, forKey: .type)
            try record.encode(to: encoder)
        case .truth(let record):
            try container.encode(LineType.truth, forKey: .type)
            try record.encode(to: encoder)
        case .step(let record):
            try container.encode(LineType.step, forKey: .type)
            try record.encode(to: encoder)
        case .heading(let record):
            try container.encode(LineType.heading, forKey: .type)
            try record.encode(to: encoder)
        case .scan(let record):
            try container.encode(LineType.scan, forKey: .type)
            try record.encode(to: encoder)
        case .session(let record):
            try container.encode(LineType.session, forKey: .type)
            try record.encode(to: encoder)
        case .sync(let record):
            try container.encode(LineType.sync, forKey: .type)
            try record.encode(to: encoder)
        }
    }

    // MARK: JSON Lines

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    /// Eine JSON-Zeile ohne Zeilenumbruch.
    public func jsonLine() throws -> String {
        String(decoding: try Self.encoder.encode(self), as: UTF8.self)
    }

    /// Zeilen mit unbekanntem `type` werden uebersprungen (Aufnahmen neuerer Builds bleiben lesbar);
    /// ungueltiges JSON und bekannte Typen mit kaputten Feldern werfen.
    public static func parse(jsonl: String) throws -> [NavigationRecordLine] {
        let decoder = JSONDecoder()
        return try jsonl
            .split(whereSeparator: \.isNewline)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .compactMap { text -> NavigationRecordLine? in
                let data = Data(text.utf8)
                let typeName = try decoder.decode(TypeOnly.self, from: data).type
                guard LineType(rawValue: typeName) != nil else { return nil }
                return try decoder.decode(NavigationRecordLine.self, from: data)
            }
    }

    public static func jsonl(_ lines: [NavigationRecordLine]) throws -> String {
        try lines.map { try $0.jsonLine() }.joined(separator: "\n") + "\n"
    }
}

// MARK: - Feld-Export (Tick-CSV)

extension NavigationReplay {
    static let csvHeader = "t,truth_x,truth_y,est_x,est_y,proj_x,proj_y,confidence,beacons_used,route_rebuild,stop_change"

    /// CSV je Tick mit Header `csvHeader`: Dezimalpunkt, 3 Nachkommastellen, leeres Feld fuer `nil`,
    /// `route_rebuild`/`stop_change` als 0/1. Endet mit Zeilenumbruch.
    public static func csv(ticks: [ReplayTick]) -> String {
        var lines = [csvHeader]
        lines.reserveCapacity(ticks.count + 1)
        for tick in ticks {
            let fields: [String] = [
                csvField(tick.t),
                csvField(tick.truth?.x), csvField(tick.truth?.y),
                csvField(tick.solved?.x), csvField(tick.solved?.y),
                csvField(tick.projected?.x), csvField(tick.projected?.y),
                csvField(tick.confidence),
                String(tick.beaconsUsed),
                tick.routeRebuild ? "1" : "0",
                tick.stopChange ? "1" : "0",
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func csvField<T: BinaryFloatingPoint>(_ value: T?) -> String {
        guard let value else { return "" }
        return String(format: "%.3f", Double(value))
    }
}

// MARK: - Replay

/// Kennzahlen eines Replays. Alle Felder ausser `planningSeconds` (Wandzeit) sind deterministisch;
/// die Gleichheit ignoriert deshalb `planningSeconds`.
public struct ReplayMetrics: Equatable {
    public var tickCount = 0
    public var durationSeconds: TimeInterval = 0
    /// Neu gebaute Routen durch die Off-Route-Regel (Routenbau mit bestehender Route, ausserhalb von Ereignissen).
    public var rerouteCount = 0
    public var reroutesPerMinute: Double = 0
    /// Wechsel des aktiven Stopps bei Positionsupdates (ohne dass ein Ereignis ihn ausgeloest hat).
    public var activeStopChangesWithoutEvent = 0
    /// Schritte der projizierten Position zwischen zwei Positionen, die groesser als das Gate des Schaetzers
    /// (`maxPlausibleSpeed * dt + jumpMargin`) sind; nicht gezaehlt direkt nach Kalibrierung.
    public var projectedJumps = 0
    /// Groesster Schritt der projizierten Position zwischen zwei Positionen (Meter), ohne Kalibrierungsschritte.
    public var maxProjectedStepMeters: Double = 0
    /// Abstand projizierte Position zur Bodenwahrheit am ersten Tick nach einem `truth`-Marker (Meter).
    public var meanLagMeters: Double?
    public var p95LagMeters: Double?
    /// Sekunden von der Wahrheit „ausserhalb der Route“ (> `offRouteDistance`) bis zum Reroute.
    public var offRouteDetectionDelays: [Double] = []
    public var lowConfidenceToggles = 0
    /// Summe der Tickintervalle im Zustand `PositionDisplay.unknown` (fix-positioning-pipeline-defects D1).
    public var unknownSeconds: TimeInterval = 0
    /// Laengste zusammenhaengende Zeit im Zustand `lastKnown` (Sekunden, in Tickintervallen gezaehlt).
    public var maxLastKnownSeconds: TimeInterval = 0
    /// Reroutes, waehrend die Bodenwahrheit innerhalb von `offRouteDistance` der aktiven Route liegt.
    public var falseReroutes = 0
    /// Sekunden von der Wahrheit „ausserhalb der Gangmenge der Route“ bis zum Reroute (nur mit Gang-Lookup).
    public var wrongAisleDetectionDelays: [Double] = []
    /// Summe der Tickintervalle, in denen die Positionsqualitaet nicht tracking und nicht unknown ist.
    public var degradedSeconds: TimeInterval = 0
    /// Wechsel der Art der Positionsqualitaet (tracking, degraded, unknown); ein Ursachenwechsel zaehlt nicht.
    public var qualityToggles = 0
    /// Wechsel des aktuellen Gangs im Gang-Tracker.
    public var aisleSwitchCount = 0
    /// Wandzeit der Planung je Planungsereignis (Sekunden); nicht deterministisch.
    public var planningSeconds: [Double] = []
    /// Gebaute Routen insgesamt (Start, Ereignisse, Ursprungswechsel, Off-Route); nur Diagnose, nicht Teil der Gleichheit.
    public var routeBuildCount = 0

    public static func == (lhs: ReplayMetrics, rhs: ReplayMetrics) -> Bool {
        lhs.tickCount == rhs.tickCount
            && lhs.durationSeconds == rhs.durationSeconds
            && lhs.rerouteCount == rhs.rerouteCount
            && lhs.reroutesPerMinute == rhs.reroutesPerMinute
            && lhs.activeStopChangesWithoutEvent == rhs.activeStopChangesWithoutEvent
            && lhs.projectedJumps == rhs.projectedJumps
            && lhs.maxProjectedStepMeters == rhs.maxProjectedStepMeters
            && lhs.meanLagMeters == rhs.meanLagMeters
            && lhs.p95LagMeters == rhs.p95LagMeters
            && lhs.offRouteDetectionDelays == rhs.offRouteDetectionDelays
            && lhs.lowConfidenceToggles == rhs.lowConfidenceToggles
            && lhs.unknownSeconds == rhs.unknownSeconds
            && lhs.maxLastKnownSeconds == rhs.maxLastKnownSeconds
            && lhs.falseReroutes == rhs.falseReroutes
            && lhs.wrongAisleDetectionDelays == rhs.wrongAisleDetectionDelays
            && lhs.degradedSeconds == rhs.degradedSeconds
            && lhs.qualityToggles == rhs.qualityToggles
            && lhs.aisleSwitchCount == rhs.aisleSwitchCount
    }
}

/// Ein Tick des Replays fuer den Feld-Export (`NavigationReplay.csv`). Nur Beobachtung, keine Metrik.
public struct ReplayTick: Equatable {
    /// Tickzeitpunkt (Aufzeichnungszeit).
    public var t: TimeInterval
    /// Letzter Bodenwahrheits-Marker, sofern er im selben Raster wie die Off-Route-Pruefung liegt (sonst `nil`).
    public var truth: SIMD2<Float>?
    /// Vom Solver geloester Rohpunkt (`PositioningTick.solvedPoint`).
    public var solved: SIMD2<Float>?
    /// Projizierte Position (`PositioningTick.projectedPoint`).
    public var projected: SIMD2<Float>?
    public var confidence: Float
    /// Frische Messungen zur Tick-Zeit (Eingang des Solvers, `BeaconMeasurementStore.activeMeasurements`).
    public var beaconsUsed: Int
    /// `core.routeBuildCount` hat sich in diesem Tick erhoeht.
    public var routeRebuild: Bool
    /// `core.activeStopID` hat sich in diesem Tick geaendert.
    public var stopChange: Bool
    /// Anzeigezustand des Ticks (live, lastKnown, unknown).
    public var display: PositionDisplay
    /// Spread der Qualitaetseingabe (nur im Replay mit Qualitaet).
    public var spreadMeters: Float?
    /// Positionsqualitaet nach dem Tick: `tracking`, `degraded` oder `unknown`.
    public var qualityState: String = "tracking"
    /// Gang der Bodenwahrheit und der Schaetzung (nur mit Gang-Lookup; 0 = offene Flaeche).
    public var trueAisle: Int?
    public var estimatedAisle: Int?

    public init(
        t: TimeInterval,
        truth: SIMD2<Float>?,
        solved: SIMD2<Float>?,
        projected: SIMD2<Float>?,
        confidence: Float,
        beaconsUsed: Int,
        routeRebuild: Bool,
        stopChange: Bool,
        display: PositionDisplay? = nil
    ) {
        self.t = t
        self.truth = truth
        self.solved = solved
        self.projected = projected
        self.confidence = confidence
        self.beaconsUsed = beaconsUsed
        self.routeRebuild = routeRebuild
        self.stopChange = stopChange
        self.display = display ?? projected.map { .live($0) } ?? .unknown
    }
}

extension ReplayTick {
    func withQuality(spread: Float?, state: PositionQualityState, trueAisle: Int?, estimatedAisle: Int?) -> ReplayTick {
        var copy = self
        copy.spreadMeters = spread
        switch state {
        case .tracking: copy.qualityState = "tracking"
        case .degraded: copy.qualityState = "degraded"
        case .unknown: copy.qualityState = "unknown"
        }
        copy.trueAisle = trueAisle
        copy.estimatedAisle = estimatedAisle
        return copy
    }
}

extension NavigationReplay {
    static let qualityCSVHeader = "t,confidence,spread_m,state,true_aisle,est_aisle"

    /// Eingabe fuer `scripts/field/tune_quality_thresholds.py`: je Tick Konfidenz, Spread, Zustand, wahrer und
    /// geschaetzter Gang (leer ohne Wert). Dezimalpunkt, 3 Nachkommastellen, endet mit Zeilenumbruch.
    public static func qualityCSV(ticks: [ReplayTick]) -> String {
        var lines = [qualityCSVHeader]
        for tick in ticks {
            lines.append([
                csvField(tick.t),
                csvField(tick.confidence),
                csvField(tick.spreadMeters),
                tick.qualityState,
                tick.trueAisle.map(String.init) ?? "",
                tick.estimatedAisle.map(String.init) ?? "",
            ].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// Spielt eine Aufzeichnung durch dieselbe Kette wie die App: `PositioningPipeline`
/// (Messspeicher -> Solver -> Schaetzer -> Projektion) und `NavigationSessionCore` (+ `TourPlanner`).
/// Die virtuelle Uhr tickt alle `updateIntervalSeconds` ab der ersten Zeile.
/// Optionen des Replays fuer Positionsqualitaet und Gang. Default: wie bisher, ohne Qualitaetseingang.
public struct ReplayQualityOptions {
    /// Die Qualitaet der Strategie (`NavigationEstimateQuality.make`) und der Anzeigezustand gehen in die Session.
    public var useQualityInput = false
    /// Gang-Label einer Kartenposition (EP-02); fuer Gang-Tracker, Gangbedingung und die Gangmetriken.
    public var aisleLookup: NavigationAisleLookup?

    public init(useQualityInput: Bool = false, aisleLookup: NavigationAisleLookup? = nil) {
        self.useQualityInput = useQualityInput
        self.aisleLookup = aisleLookup
    }

    public static let none = ReplayQualityOptions()
}

public enum NavigationReplay {
    /// `entrance`: Eingangspunkt fuer den Routenstart ohne vertraute Position (Default nil = kein Eingang).
    /// Laeuft mit der Strategie `trilateration` (die bisherige Pipeline).
    public static func run(
        recording: [NavigationRecordLine],
        layout: LayoutData,
        config: StabilizedNavigationConfig = .default,
        entrance: SIMD2<Float>? = nil,
        quality: ReplayQualityOptions = .none,
        onTick: ((ReplayTick) -> Void)? = nil
    ) -> ReplayMetrics {
        let strategy = TrilaterationStrategy(context: PositioningStrategyContext(layout: layout, config: config))
        return run(recording: recording, layout: layout, config: config, entrance: entrance, using: strategy, quality: quality, onTick: onTick)
    }

    /// Wie `run`, mit einer Strategie aus der Registry (Default `trilateration`); wirft bei unbekannter Id.
    public static func run(
        recording: [NavigationRecordLine],
        layout: LayoutData,
        config: StabilizedNavigationConfig = .default,
        entrance: SIMD2<Float>? = nil,
        strategy id: PositioningStrategyID,
        registry: PositioningStrategyRegistryInstance = PositioningStrategyRegistry.shared,
        quality: ReplayQualityOptions = .none,
        onTick: ((ReplayTick) -> Void)? = nil
    ) throws -> ReplayMetrics {
        let strategy = try registry.make(id: id, context: PositioningStrategyContext(layout: layout, config: config))
        return run(recording: recording, layout: layout, config: config, entrance: entrance, using: strategy, quality: quality, onTick: onTick)
    }

    static func run(
        recording: [NavigationRecordLine],
        layout: LayoutData,
        config: StabilizedNavigationConfig,
        entrance: SIMD2<Float>?,
        using strategy: any PositionEstimating,
        quality: ReplayQualityOptions = .none,
        onTick: ((ReplayTick) -> Void)?
    ) -> ReplayMetrics {
        // Ohne motionAided werden Bewegungszeilen vor dem Sortieren entfernt: sie duerfen weder Tickraster
        // noch Dauer beeinflussen. Mit Flag bleiben sie in der Zeitleiste und speisen den Tracker.
        let timeline = recording.filter { line in
            switch line {
            case .step, .heading: return config.motion.motionAided
            case .measurement, .layout, .event, .truth: return true
            // scan, session und sync tragen keine Messung (Replay ignoriert sie, auch fuer Tickraster und Dauer).
            case .scan, .session, .sync: return false
            }
        }
        var replay = Replay(layout: layout, config: config, entrance: entrance, strategy: strategy, quality: quality, onTick: onTick)
        return replay.run(timeline.enumerated().sorted {
            $0.element.timestamp == $1.element.timestamp ? $0.offset < $1.offset : $0.element.timestamp < $1.element.timestamp
        }.map(\.element))
    }

    /// Beacons des Layouts wie in `BeaconManager.buildBeacons`.
    public static func layoutBeacons(_ layout: LayoutData) -> [(name: String, point: SIMD2<Float>)] {
        layout.elements.compactMap { element in
            guard element.type == "beacon", let name = element.beaconId else { return nil }
            return (name: name, point: SIMD2<Float>(Float(element.x), Float(element.y)))
        }
    }

    /// Referenz-RSSI je Beacon-Name aus `measuredPowerDbm` des Layouts (leer, wenn kein Beacon einen Wert traegt).
    public static func layoutReferenceRSSI(_ layout: LayoutData) -> [String: Double] {
        var result: [String: Double] = [:]
        for element in layout.elements where element.type == "beacon" {
            if let name = element.beaconId, let power = element.measuredPowerDbm {
                result[name] = Double(power)
            }
        }
        return result
    }

    /// Begehbarer Graph wie in `BeaconManager.rebuildNavigationPipeline` (Regale ohne Beacons).
    public static func makeGraph(_ layout: LayoutData) -> IndoorGraph {
        IndoorGraphBuilder.fromLayout(
            gridWidth: layout.gridSize.columns,
            gridHeight: layout.gridSize.rows,
            elements: layout.elements.filter { $0.type != "beacon" }
        )
    }

    private struct Replay {
        let config: StabilizedNavigationConfig
        let graph: IndoorGraph
        let strategy: any PositionEstimating
        var core: NavigationSessionCore
        var metrics = ReplayMetrics()

        var lastProjected: SIMD2<Float>?
        var lastProjectedTime: TimeInterval?
        var pendingTruth: [SIMD2<Float>] = []
        var latestTruth: (point: SIMD2<Float>, t: TimeInterval)?
        var truthOffRouteSince: TimeInterval?
        var suppressJumpCheck = false
        var lags: [Double] = []
        var lastKnownRun: TimeInterval = 0
        let qualityOptions: ReplayQualityOptions
        var wrongAisleSince: TimeInterval?
        var lastQualityKind = 0
        let onTick: ((ReplayTick) -> Void)?

        init(
            layout: LayoutData,
            config: StabilizedNavigationConfig,
            entrance: SIMD2<Float>?,
            strategy: any PositionEstimating,
            quality: ReplayQualityOptions,
            onTick: ((ReplayTick) -> Void)?
        ) {
            self.config = config
            self.qualityOptions = quality
            self.onTick = onTick
            graph = NavigationReplay.makeGraph(layout)
            self.strategy = strategy
            core = NavigationSessionCore(
                graph: graph,
                entrancePoint: entrance,
                routeConfig: config.route,
                confidenceConfig: config.confidence,
                qualityConfig: config.quality,
                aisleLookup: quality.aisleLookup
            )
        }

        mutating func run(_ lines: [NavigationRecordLine]) -> ReplayMetrics {
            guard let first = lines.first, let last = lines.last else { return metrics }
            let interval = config.beacon.updateIntervalSeconds
            let start = first.timestamp
            var nextTick = start + interval
            var index = 0
            var lastLowConfidence = core.isLowConfidence

            while index < lines.count {
                // Alle Zeilen bis zum Tickzeitpunkt, dann der Tick (Callbacks liegen vor dem Timer).
                while index < lines.count, lines[index].timestamp <= nextTick {
                    apply(lines[index])
                    index += 1
                }
                tick(at: nextTick)
                if core.isLowConfidence != lastLowConfidence {
                    metrics.lowConfidenceToggles += 1
                    lastLowConfidence = core.isLowConfidence
                }
                nextTick += interval
            }

            metrics.routeBuildCount = core.routeBuildCount
            metrics.durationSeconds = max(0, last.timestamp - start)
            if metrics.durationSeconds > 0 {
                metrics.reroutesPerMinute = Double(metrics.rerouteCount) / (metrics.durationSeconds / 60)
            }
            if !lags.isEmpty {
                metrics.meanLagMeters = lags.reduce(0, +) / Double(lags.count)
                let sorted = lags.sorted()
                let rank = Int((0.95 * Double(sorted.count)).rounded(.up)) - 1
                metrics.p95LagMeters = sorted[max(0, min(sorted.count - 1, rank))]
            }
            return metrics
        }

        // MARK: Zeilen

        private mutating func apply(_ line: NavigationRecordLine) {
            switch line {
            case .measurement(let record):
                applyMeasurement(record)
            case .layout:
                // Ein Replay laeuft gegen genau ein Layout (Parameter); die Zeile dokumentiert nur die Identitaet.
                break
            case .truth(let record):
                // `kind: continuous` is a position track (simulator, dataset), not a marker: marker-based metrics ignore it.
                guard record.kind != .continuous else { break }
                let point = SIMD2<Float>(record.x, record.y)
                pendingTruth.append(point)
                latestTruth = (point, record.t)
            case .event(let record):
                apply(event: record)
            case .step(let record):
                strategy.observe(.steps(cumulative: record.steps, t: record.t))
            case .heading(let record):
                strategy.observe(.heading(degrees: record.degrees, accuracy: record.accuracy, t: record.t))
            case .scan, .session, .sync:
                break
            }
        }

        private mutating func applyMeasurement(_ record: MeasurementRecord) {
            strategy.observe(BeaconObservation(record))
        }

        // MARK: Ereignisse

        private mutating func apply(event: EventRecord) {
            if let seed = lastProjected {
                core.seedPosition(seed)
            }

            switch event.kind {
            case .startTour:
                core.startTour(plan: plannedStops(event))
            case .listChanged:
                core.listChanged(plan: plannedStops(event))
            case .routeModeToggled:
                core.routeModeToggled(plan: plannedStops(event))
            case .replan:
                core.replanRequested(plan: plannedStops(event))
            case .stopDone:
                core.stopCompleted()
            case .stopSkipped:
                core.stopSkipped()
            case .calibrate:
                guard let x = event.x, let y = event.y else { return }
                let effective = strategy.calibrate(to: SIMD2(x, y), at: event.t)
                lastProjected = effective
                suppressJumpCheck = true
                core.manualCalibration(at: effective)
            case .stopTour:
                core.stopTour()
            case .setTarget:
                guard let x = event.x, let y = event.y else { return }
                core.setSingleTarget(SIMD2(x, y))
            case .clearTarget:
                core.clearTarget()
            }
        }

        /// Misst die Planung; mit `optimize` bestimmt `TourPlanner` die Reihenfolge, sonst gilt die aufgezeichnete.
        private mutating func plannedStops(_ event: EventRecord) -> [NavigationStop] {
            let recorded = (event.plan ?? []).map(\.navigationStop)
            let planStops = recorded.enumerated().map { offset, stop in
                TourPlanStop(id: stop.id, title: stop.title, mapPoint: stop.mapPoint, orderSeed: offset)
            }
            let start = lastProjected
            let clock = DispatchTime.now().uptimeNanoseconds
            let ordered = TourPlanner.order(
                stops: planStops,
                start: start,
                graph: graph,
                mode: .optimized,
                config: config.planning
            )
            metrics.planningSeconds.append(Double(DispatchTime.now().uptimeNanoseconds - clock) / 1_000_000_000)
            return event.optimize == true ? ordered.map(\.navigationStop) : recorded
        }

        // MARK: Tick

        private mutating func tick(at time: TimeInterval) {
            let result = strategy.estimate(at: time)
            metrics.tickCount += 1
            let beaconsUsed = result.beaconsUsed

            let activeBefore = core.activeStopID
            let reroutesBefore = core.rerouteCount
            let buildsBefore = core.routeBuildCount
            let display = result.display ?? result.point.map { PositionDisplay.live($0) } ?? .unknown
            let routeBefore = core.activeRoute
            let maxProgressBefore = core.maxRouteProgress
            let aislesBefore = qualityOptions.aisleLookup == nil ? Set<Int>() : core.routeAisleSet()
            var quality: NavigationEstimateQuality?
            if qualityOptions.useQualityInput {
                quality = NavigationEstimateQuality.make(from: result, config: config.quality)
                core.tickUpdated(
                    projected: result.point, confidence: result.confidence, at: time, trusted: true,
                    quality: quality, display: display
                )
            } else {
                core.tickUpdated(projected: result.point, confidence: result.confidence, at: time, positionUnknown: display == .unknown)
            }
            let routeRebuild = core.routeBuildCount > buildsBefore
            let stopChange = core.activeStopID != activeBefore

            if core.activeStopID != activeBefore {
                metrics.activeStopChangesWithoutEvent += 1
            }
            // Off-Route-Neubauten zaehlen; der Neubau von einer Fallback-Route auf die vertraute Position nicht.
            if core.rerouteCount > reroutesBefore {
                metrics.rerouteCount += 1
                if let since = truthOffRouteSince {
                    metrics.offRouteDetectionDelays.append(time - since)
                    truthOffRouteSince = nil
                }
                if let since = wrongAisleSince {
                    metrics.wrongAisleDetectionDelays.append(time - since)
                    wrongAisleSince = nil
                }
                if let route = routeBefore, let truth = latestTruth,
                   time - truth.t <= 2 * config.beacon.updateIntervalSeconds + 1e-6,
                   route.closestPoint(to: truth.point, preferredArc: maxProgressBefore).distance <= config.route.offRouteDistanceMeters {
                    metrics.falseReroutes += 1
                }
            }
            trackQuality(quality: quality, aislesBefore: aislesBefore, at: time)

            if let projected = result.point {
                if let previous = lastProjected, !suppressJumpCheck {
                    let step = simd_length(projected - previous)
                    let dt = Float(time - (lastProjectedTime ?? time))
                    metrics.maxProjectedStepMeters = max(metrics.maxProjectedStepMeters, Double(step))
                    if step > config.poseFusion.maxPlausibleSpeed * dt + config.poseFusion.jumpMargin {
                        metrics.projectedJumps += 1
                    }
                }
                suppressJumpCheck = false
                lastProjected = projected
                lastProjectedTime = time
                for truth in pendingTruth {
                    lags.append(Double(simd_length(projected - truth)))
                }
            }
            pendingTruth.removeAll()
            trackTruthOffRoute(at: time)

            switch display {
            case .live:
                lastKnownRun = 0
            case .lastKnown:
                lastKnownRun += config.beacon.updateIntervalSeconds
                metrics.maxLastKnownSeconds = max(metrics.maxLastKnownSeconds, lastKnownRun)
            case .unknown:
                lastKnownRun = 0
                metrics.unknownSeconds += config.beacon.updateIntervalSeconds
            }

            var truth: SIMD2<Float>?
            if let latest = latestTruth, time - latest.t <= 2 * config.beacon.updateIntervalSeconds + 1e-6 {
                truth = latest.point
            }
            onTick?(ReplayTick(
                t: time,
                truth: truth,
                solved: result.rawPoint,
                projected: result.point,
                confidence: result.confidence,
                beaconsUsed: beaconsUsed,
                routeRebuild: routeRebuild,
                stopChange: stopChange,
                display: display
            )
            .withQuality(
                spread: quality?.spreadRadiusMeters,
                state: core.positionQuality,
                trueAisle: truth.flatMap { t in qualityOptions.aisleLookup.map { $0(t) } },
                estimatedAisle: result.point.flatMap { p in qualityOptions.aisleLookup.map { $0(p) } }
            ))
        }

        /// Qualitaetsmetriken: Sekunden, Wechsel der Art, Gangwechsel, Beginn der Wahrheit ausserhalb der Routengaenge.
        private mutating func trackQuality(quality: NavigationEstimateQuality?, aislesBefore: Set<Int>, at time: TimeInterval) {
            let interval = config.beacon.updateIntervalSeconds
            let kind: Int
            switch core.positionQuality {
            case .tracking: kind = 0
            case .degraded:
                kind = 1
                metrics.degradedSeconds += interval
            case .unknown: kind = 2
            }
            if kind != lastQualityKind {
                metrics.qualityToggles += 1
                lastQualityKind = kind
            }
            metrics.aisleSwitchCount = core.aisleSwitchCount

            guard let lookup = qualityOptions.aisleLookup else { return }
            if let truth = latestTruth, time - truth.t <= 2 * interval + 1e-6 {
                let label = lookup(truth.point)
                if label > 0, !aislesBefore.isEmpty, !aislesBefore.contains(label) {
                    if wrongAisleSince == nil { wrongAisleSince = truth.t }
                } else {
                    wrongAisleSince = nil
                }
            } else {
                wrongAisleSince = nil
            }
        }

        /// Beginn der Zeit, in der die Wahrheit weiter als `offRouteDistance` von der aktiven Route entfernt ist.
        private mutating func trackTruthOffRoute(at time: TimeInterval) {
            guard let route = core.activeRoute, let truth = latestTruth,
                  time - truth.t <= 2 * config.beacon.updateIntervalSeconds + 1e-6 else {
                truthOffRouteSince = nil
                return
            }
            let distance = route.closestPoint(to: truth.point, preferredArc: core.maxRouteProgress).distance
            if distance > config.route.offRouteDistanceMeters {
                if truthOffRouteSince == nil { truthOffRouteSince = truth.t }
            } else {
                truthOffRouteSince = nil
            }
        }
    }
}
