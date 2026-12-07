import Foundation
import IndooroModels

/// Identity of a heard beacon. Own type because `BeaconIdentity` lives in the Apple-only `IndooroPositioning`.
public struct OfflineBeaconKey: Hashable, Sendable {
    public let uuid: UUID
    public let major: UInt16
    public let minor: UInt16

    public init(uuid: UUID, major: UInt16, minor: UInt16) {
        self.uuid = uuid
        self.major = major
        self.minor = minor
    }
}

public struct OfflineDetectionConfig: Equatable, Sendable {
    /// Provisional planner's guess, NOT measured and without a source (design D5, open question 2).
    public static let provisionalMaxAge: TimeInterval = 30 * 86_400

    public var maxAge: TimeInterval

    public init(maxAge: TimeInterval = OfflineDetectionConfig.provisionalMaxAge) {
        self.maxAge = maxAge
    }
}

/// Result of resolving a beacon from stored packages.
public struct OfflineStoreMatch: Equatable, Sendable {
    /// The package carries no database id of the beacon and no reader needs it (design D3): documented placeholder.
    public static let unknownBeaconId = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    public let store: MobileStoreSummary
    public let beaconCode: String
    /// `<32 hex>:<major>:<minor>` for an exact entry, `<32 hex>` for a UUID-only entry.
    public let identityKey: String
    public let confirmedAt: Date

    /// The same shape an online lookup returns, so the store entry decision treats both alike.
    public var response: StoreByBeaconResponse {
        StoreByBeaconResponse(store: store,
                              matchedBeacon: MatchedBeaconSummary(beaconId: Self.unknownBeaconId, beaconCode: beaconCode, identityKey: identityKey))
    }
}

public enum OfflineBeaconResolution: Equatable, Sendable {
    case match(OfflineStoreMatch)
    case notFound
    /// Several packages confirmed at the same time contain the beacon: never guess.
    case ambiguous
}

/// One usable beacon entry of a stored package. `major` and `minor` are both `nil` for a UUID-only registration.
public struct OfflineIndexedEntry: Equatable, Sendable {
    public let beaconCode: String
    public let uuid: UUID
    public let major: UInt16?
    public let minor: UInt16?

    public init(beaconCode: String, uuid: UUID, major: UInt16?, minor: UInt16?) {
        self.beaconCode = beaconCode
        self.uuid = uuid
        self.major = major
        self.minor = minor
    }
}

public struct OfflineIndexedPackage: Sendable {
    public let summary: OfflineStoreSummary
    public let confirmedAt: Date?
    public let entries: [OfflineIndexedEntry]

    public init(summary: OfflineStoreSummary, confirmedAt: Date?, entries: [OfflineIndexedEntry]) {
        self.summary = summary
        self.confirmedAt = confirmedAt
        self.entries = entries
    }
}

/// In-memory index of the `beacons` parts of the verified stored packages (design D3, D4, D5, D8).
/// Pure logic: reads local files in `build`, never the network; nothing is persisted.
public struct OfflineBeaconIndex: Sendable {
    public let skippedWithoutSummary: Int
    private let packages: [OfflineIndexedPackage]
    private let config: OfflineDetectionConfig

    public init(packages: [OfflineIndexedPackage], skippedWithoutSummary: Int = 0, config: OfflineDetectionConfig = OfflineDetectionConfig()) {
        self.packages = packages
        self.skippedWithoutSummary = skippedWithoutSummary
        self.config = config
    }

    /// Number of usable entries over all packages (before the age check).
    public var entryCount: Int { packages.reduce(0) { $0 + $1.entries.count } }

    // MARK: Build

    /// Reads per stored store the manifest, the hash-checked `beacons` part, `meta.json` and `store.json`; not the
    /// catalogue. A set whose manifest or beacons part fails verification, or whose beacons part names another
    /// store, is left out. A set without a summary is counted in `skippedWithoutSummary`.
    public static func build(store: OfflinePackageStore, config: OfflineDetectionConfig = OfflineDetectionConfig()) -> OfflineBeaconIndex {
        var packages: [OfflineIndexedPackage] = []
        var skipped = 0
        for storeID in store.storedStoreIDs() {
            guard let manifest = store.loadManifest(storeID: storeID),
                  let data = store.verifiedPart(storeID: storeID, part: .beacons, expectedVersion: manifest.version(of: .beacons)),
                  let entries = parseEntries(data, storeID: storeID) else { continue }
            guard let summary = store.loadStoreSummary(storeID: storeID) else {
                skipped += 1
                continue
            }
            packages.append(OfflineIndexedPackage(summary: summary, confirmedAt: store.confirmedAt(storeID: storeID), entries: entries))
        }
        return OfflineBeaconIndex(packages: packages, skippedWithoutSummary: skipped, config: config)
    }

    private struct RawPart: Decodable {
        let storeId: UUID
        let beacons: [Lossy<RawEntry>]
    }

    private struct RawEntry: Decodable {
        let beaconCode: String
        let uuid: String
        let major: Int?
        let minor: Int?
    }

    /// An entry that cannot be decoded becomes `nil` and never drops its neighbours.
    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    private static func parseEntries(_ data: Data, storeID: UUID) -> [OfflineIndexedEntry]? {
        guard let part = try? JSONDecoder().decode(RawPart.self, from: data), part.storeId == storeID else { return nil }
        return part.beacons.compactMap { lossy -> OfflineIndexedEntry? in
            guard let raw = lossy.value,
                  let normalized = BeaconUUIDNormalizer.normalizedUUIDString(from: raw.uuid), let uuid = UUID(uuidString: normalized) else { return nil }
            switch (raw.major, raw.minor) {
            case (nil, nil):
                return OfflineIndexedEntry(beaconCode: raw.beaconCode, uuid: uuid, major: nil, minor: nil)
            case let (major?, minor?):
                guard let major = UInt16(exactly: major), let minor = UInt16(exactly: minor) else { return nil }
                return OfflineIndexedEntry(beaconCode: raw.beaconCode, uuid: uuid, major: major, minor: minor)
            default:
                return nil
            }
        }
    }

    // MARK: Resolve

    private func isUsable(_ package: OfflineIndexedPackage, now: Date) -> Bool {
        guard let confirmed = package.confirmedAt else { return false }
        // A confirmed time in the future (clock change) counts as age 0.
        return max(0, now.timeIntervalSince(confirmed)) <= config.maxAge
    }

    /// UUIDs of the usable packages, for ranging when `beacon-identities` cannot be loaded.
    public func detectionUUIDs(now: Date) -> Set<UUID> {
        var result: Set<UUID> = []
        for package in packages where isUsable(package, now: now) { for entry in package.entries { result.insert(entry.uuid) } }
        return result
    }

    private struct Candidate {
        let package: OfflineIndexedPackage
        let entry: OfflineIndexedEntry
    }

    /// Exact entries of all usable packages first; only without any, UUID-only entries; else `.notFound`.
    public func resolve(_ key: OfflineBeaconKey, now: Date) -> OfflineBeaconResolution {
        let usable = packages.filter { isUsable($0, now: now) }
        func candidates(where predicate: (OfflineIndexedEntry) -> Bool) -> [Candidate] {
            usable.flatMap { package in package.entries.filter(predicate).map { Candidate(package: package, entry: $0) } }
        }
        var found = candidates { $0.uuid == key.uuid && $0.major == key.major && $0.minor == key.minor }
        if found.isEmpty { found = candidates { $0.uuid == key.uuid && $0.major == nil && $0.minor == nil } }
        guard !found.isEmpty else { return .notFound }

        // One candidate per store (the smallest beacon code, so the order of the entries does not matter), then the
        // latest confirmed time wins; a tie between stores is no answer (design D4).
        var perStore: [UUID: Candidate] = [:]
        for candidate in found {
            if let existing = perStore[candidate.package.summary.id], existing.entry.beaconCode <= candidate.entry.beaconCode { continue }
            perStore[candidate.package.summary.id] = candidate
        }
        let ranked = perStore.values.sorted { ($0.package.confirmedAt ?? .distantPast) > ($1.package.confirmedAt ?? .distantPast) }
        if ranked.count > 1, ranked[0].package.confirmedAt == ranked[1].package.confirmedAt { return .ambiguous }
        let winner = ranked[0]
        let hex = key.uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let identityKey = winner.entry.major == nil ? hex : "\(hex):\(key.major):\(key.minor)"
        return .match(OfflineStoreMatch(store: winner.package.summary.mobile, beaconCode: winner.entry.beaconCode,
                                        identityKey: identityKey, confirmedAt: winner.package.confirmedAt!))
    }
}
