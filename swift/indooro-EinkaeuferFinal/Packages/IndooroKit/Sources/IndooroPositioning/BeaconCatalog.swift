import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif

/// Ergebnis der Zuordnung einer Funk-Identitaet zu einem Layout-Beacon.
public enum BeaconMatch: Equatable, Sendable {
    case exact(String)
    case fallback(String)
    case unmatched

    /// Name des Layout-Beacons bei exakter oder Fallback-Zuordnung.
    public var name: String? {
        switch self {
        case let .exact(name), let .fallback(name): return name
        case .unmatched: return nil
        }
    }
}

/// Beacons eines Layouts samt Zuordnung von Funk-Identitaeten zu Layout-Namen
/// (Logik von `BeaconManager.buildBeacons`, `matchingBeaconName` und `buildRangingConstraints`).
public struct BeaconCatalog: Sendable {
    public let beacons: [IndooroBeacon]

    public init(beacons: [IndooroBeacon]) {
        self.beacons = beacons
    }

    public init(elements: [LayoutElement]) {
        beacons = elements
            .filter { $0.type == "beacon" }
            .compactMap { element in
                guard let name = element.beaconId else { return nil }
                let fallback = Self.trailingInteger(in: name)
                return IndooroBeacon(
                    id: String(element.id),
                    name: name,
                    beaconUUID: BeaconUUIDNormalizer.uuid(from: element.beaconUUID),
                    beaconMajor: element.beaconMajor.map { UInt16(clamping: $0) } ?? fallback.map { UInt16(clamping: $0) },
                    beaconMinor: element.beaconMinor.map { UInt16(clamping: $0) } ?? fallback.map { UInt16(clamping: $0) },
                    referenceRSSIDBm: element.measuredPowerDbm.map(Double.init),
                    positionX: element.x,
                    positionY: element.y
                )
            }
    }

    public var names: [String] {
        beacons.map(\.name)
    }

    /// Ankerpunkte fuer `BeaconMeasurementStore.syncBeacons`.
    public var anchors: [(name: String, point: SIMD2<Float>)] {
        beacons.map { (name: $0.name, point: SIMD2<Float>(Float($0.positionX), Float($0.positionY))) }
    }

    /// Referenz-RSSI je Beacon-Name (nur Beacons mit `measuredPowerDbm`) fuer `BeaconMeasurementStore.syncBeacons`.
    public var referenceRSSI: [String: Double] {
        var result: [String: Double] = [:]
        for beacon in beacons {
            if let value = beacon.referenceRSSIDBm { result[beacon.name] = value }
        }
        return result
    }

    /// Exakte Zuordnung ueber UUID, Major und Minor.
    public func explicitName(for identity: BeaconIdentity) -> String? {
        beacons.first(where: {
            $0.beaconUUID == identity.uuid && $0.beaconMajor == identity.major && $0.beaconMinor == identity.minor
        })?.name
    }

    /// Zuordnung eines geranten oder beworbenen iBeacons (eine Implementierung fuer App und Engine):
    /// 1. exakt ueber UUID, Major und Minor;
    /// 2. sonst nur unter Layout-Beacons mit derselben UUID ueber die Endnummer des Namens
    ///    (Major und Minor, nur Minor, nur Major); ein Layout-Beacon ohne UUID ist nie Kandidat;
    /// 3. sonst `.unmatched`.
    public func match(_ identity: BeaconIdentity) -> BeaconMatch {
        if let explicit = explicitName(for: identity) {
            return .exact(explicit)
        }
        let candidates = beacons.filter { $0.beaconUUID == identity.uuid }
        let minor = Int(identity.minor)
        let major = Int(identity.major)
        if let match = candidates.first(where: {
            let trailing = Self.trailingInteger(in: $0.name)
            return trailing == minor && trailing == major
        }) {
            return .fallback(match.name)
        }
        if let match = candidates.first(where: { Self.trailingInteger(in: $0.name) == minor }) {
            return .fallback(match.name)
        }
        if let match = candidates.first(where: { Self.trailingInteger(in: $0.name) == major }) {
            return .fallback(match.name)
        }
        return .unmatched
    }

    /// Duenner Wrapper um `match`: Name bei exakter oder Fallback-Zuordnung.
    public func rangingName(for identity: BeaconIdentity) -> String? {
        match(identity).name
    }

    /// Der Name-enthaelt-Indooro-Pfad zeichnet nur Frames ohne iBeacon-Identitaet auf: ein Frame mit nicht
    /// zugeordneter Identitaet darf nicht ueber den Namen doch einem Layout-Beacon zugeschlagen werden.
    public static func acceptsNamePath(identity: BeaconIdentity?) -> Bool {
        identity == nil
    }

    /// Ranging-Constraints: je UUID ein UUID-weiter Filter, sonst je (UUID, Major). UUIDs der
    /// Store-Erkennung werden UUID-weit aufgenommen und verdraengen engere Filter derselben UUID.
    public func rangingConstraints(storeDetectionUUIDs: Set<UUID> = []) -> [BeaconConstraint] {
        var keys = Set(beacons.compactMap { beacon -> BeaconConstraint? in
            beacon.beaconUUID.map { BeaconConstraint(uuid: $0, major: beacon.beaconMajor) }
        })
        keys.formUnion(storeDetectionUUIDs.map { BeaconConstraint(uuid: $0, major: nil) })
        let wide = Set(keys.compactMap { $0.major == nil ? $0.uuid : nil })
        keys = keys.filter { $0.major == nil || !wide.contains($0.uuid) }
        return keys.sorted {
            if $0.uuid.uuidString == $1.uuid.uuidString {
                return ($0.major ?? 0) < ($1.major ?? 0)
            }
            return $0.uuid.uuidString < $1.uuid.uuidString
        }
    }

    static func trailingInteger(in value: String) -> Int? {
        let digits = value.reversed().prefix { $0.isNumber }.reversed()
        guard !digits.isEmpty else { return nil }
        return Int(String(digits))
    }
}
