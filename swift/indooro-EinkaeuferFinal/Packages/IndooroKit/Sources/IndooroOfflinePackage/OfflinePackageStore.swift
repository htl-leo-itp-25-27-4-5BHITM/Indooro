import Foundation

/// A stored set that passed verification on load.
public struct OfflineStoredPackage: Equatable, Sendable {
    public let storeID: UUID
    public let manifest: OfflineManifest
    public let layout: Data
    public let beacons: Data
    public let catalogue: Data
    /// `nil` when `meta.json` is missing ("Stand unbekannt").
    public let confirmedAt: Date?

    public var catalogueTruncated: Bool { manifest.part(.catalogue).truncated }

    public func data(_ part: OfflinePart) -> Data {
        switch part {
        case .layout: return layout
        case .beacons: return beacons
        case .catalogue: return catalogue
        }
    }
}

public enum OfflinePackageStoreError: Error, Equatable, Sendable {
    case invalidSet(String)
    case io(String)
}

/// File store of the verified package sets (design D6). Layout: `<root>/<store-uuid-lowercase>/` with
/// `manifest.json`, `layout.json`, `beacons.json`, `catalogue.json` (exact verified bytes) and `meta.json`.
/// A set is written to a staging directory and swapped in as one step.
public struct OfflinePackageStore: Sendable {
    public static let defaultMaxStores = 5
    private static let metaFile = "meta.json"
    private static let summaryFile = "store.json"
    private static let manifestFile = "manifest.json"

    public let root: URL
    public let maxStores: Int
    private let hasher: any OfflineHasher

    public init(root: URL, maxStores: Int = OfflinePackageStore.defaultMaxStores, hasher: any OfflineHasher = PureOfflineHasher()) {
        self.root = root
        self.maxStores = maxStores
        self.hasher = hasher
    }

    private struct Meta: Codable { let schema: Int; let confirmedAt: String }

    private static func formatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }

    public func directory(for storeID: UUID) -> URL {
        root.appendingPathComponent(storeID.uuidString.lowercased(), isDirectory: true)
    }

    // MARK: Start-up

    /// Deletes leftover `*.staging-*` and `*.old-*` directories of interrupted replacements. When a crash left
    /// only the set that was put aside, it is restored first.
    public func cleanUp() {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: root.path) else { return }
        for name in names.sorted() where name.contains(".old-") {
            let storeName = String(name[..<name.range(of: ".old-")!.lowerBound])
            let target = root.appendingPathComponent(storeName, isDirectory: true)
            if !fm.fileExists(atPath: target.path) { try? fm.moveItem(at: root.appendingPathComponent(name), to: target) }
        }
        for name in names where name.contains(".staging-") || name.contains(".old-") {
            try? fm.removeItem(at: root.appendingPathComponent(name))
        }
    }

    // MARK: Reading

    public func storedStoreIDs() -> [UUID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.compactMap { UUID(uuidString: $0) }.sorted { $0.uuidString < $1.uuidString }
    }

    /// Only the small manifest file, no part hashing. The manifest is validated like a downloaded one, so a
    /// damaged file (for example without a part) is `nil` and never reaches code that expects all three parts.
    public func loadManifest(storeID: UUID) -> OfflineManifest? {
        guard let data = try? Data(contentsOf: directory(for: storeID).appendingPathComponent(Self.manifestFile)) else { return nil }
        return try? OfflineManifestValidator(hasher: hasher).validate(data, expectedStoreID: storeID)
    }

    public func isComplete(storeID: UUID) -> Bool {
        let dir = directory(for: storeID)
        let names = [Self.manifestFile] + OfflinePart.allCases.map(\.fileName)
        return names.allSatisfy { FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path) }
    }

    public func confirmedAt(storeID: UUID) -> Date? {
        guard let data = try? Data(contentsOf: directory(for: storeID).appendingPathComponent(Self.metaFile)),
              let meta = try? JSONDecoder().decode(Meta.self, from: data) else { return nil }
        return Self.formatter().date(from: meta.confirmedAt)
    }

    /// The store summary sidecar (`store.json`). `nil` when missing, undecodable, of another schema or of another
    /// store than the directory it lies in.
    public func loadStoreSummary(storeID: UUID) -> OfflineStoreSummary? {
        guard let data = try? Data(contentsOf: directory(for: storeID).appendingPathComponent(Self.summaryFile)),
              let summary = try? JSONDecoder().decode(OfflineStoreSummary.self, from: data),
              summary.schema == OfflineStoreSummary.currentSchema, summary.id == storeID else { return nil }
        return summary
    }

    /// Bytes of one stored part when its hash equals `expectedVersion`, else `nil` (not reused).
    public func verifiedPart(storeID: UUID, part: OfflinePart, expectedVersion: String) -> Data? {
        guard let data = try? Data(contentsOf: directory(for: storeID).appendingPathComponent(part.fileName)),
              hasher.hex(of: data) == expectedVersion else { return nil }
        return data
    }

    /// Reads the four files and recomputes every hash and the package version. Any mismatch deletes the set.
    public func loadVerified(storeID: UUID) -> OfflineStoredPackage? {
        let dir = directory(for: storeID)
        guard FileManager.default.fileExists(atPath: dir.path) else { return nil }
        let validator = OfflineManifestValidator(hasher: hasher)
        guard let manifestData = try? Data(contentsOf: dir.appendingPathComponent(Self.manifestFile)),
              let manifest = try? validator.validate(manifestData, expectedStoreID: storeID) else {
            discard(storeID)
            return nil
        }
        var bytes: [OfflinePart: Data] = [:]
        for part in OfflinePart.allCases {
            guard let data = verifiedPart(storeID: storeID, part: part, expectedVersion: manifest.version(of: part)) else {
                discard(storeID)
                return nil
            }
            bytes[part] = data
        }
        return OfflineStoredPackage(storeID: storeID, manifest: manifest, layout: bytes[.layout]!, beacons: bytes[.beacons]!,
                                    catalogue: bytes[.catalogue]!, confirmedAt: confirmedAt(storeID: storeID))
    }

    // MARK: Writing

    /// Writes the complete set to a staging directory and swaps it in. Input is verified first: the manifest must
    /// be valid for the store and every part must hash to its version. Nothing is written otherwise.
    public func replaceSet(storeID: UUID, manifest manifestData: Data, parts: [OfflinePart: Data], confirmedAt: Date) throws {
        let manifest: OfflineManifest
        do { manifest = try OfflineManifestValidator(hasher: hasher).validate(manifestData, expectedStoreID: storeID) }
        catch { throw OfflinePackageStoreError.invalidSet("manifest: \(error)") }
        for part in OfflinePart.allCases {
            guard let data = parts[part] else { throw OfflinePackageStoreError.invalidSet("missing \(part.rawValue)") }
            guard hasher.hex(of: data) == manifest.version(of: part) else { throw OfflinePackageStoreError.invalidSet("hash \(part.rawValue)") }
        }

        let fm = FileManager.default
        let target = directory(for: storeID)
        let staging = root.appendingPathComponent("\(storeID.uuidString.lowercased()).staging-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            excludeFromBackup(root)
            for part in OfflinePart.allCases { try parts[part]!.write(to: staging.appendingPathComponent(part.fileName)) }
            try Self.metaData(confirmedAt).write(to: staging.appendingPathComponent(Self.metaFile))
            // Client data outside the verified set: a package update keeps the existing store summary.
            let oldSummary = target.appendingPathComponent(Self.summaryFile)
            if fm.fileExists(atPath: oldSummary.path) {
                try fm.copyItem(at: oldSummary, to: staging.appendingPathComponent(Self.summaryFile))
            }
            // The manifest is written last: its presence marks a complete staging directory.
            try manifestData.write(to: staging.appendingPathComponent(Self.manifestFile))
            try swap(staging: staging, into: target)
        } catch {
            try? fm.removeItem(at: staging)
            throw OfflinePackageStoreError.io("\(error)")
        }
        evictIfNeeded(keeping: storeID)
    }

    /// Two renames on one volume (`replaceItemAt` fails for directories on Linux): old set aside, new set in,
    /// old set deleted. A crash between the renames is repaired by `cleanUp()`.
    private func swap(staging: URL, into target: URL) throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: target.path) else {
            try fm.moveItem(at: staging, to: target)
            return
        }
        let aside = root.appendingPathComponent("\(target.lastPathComponent).old-\(UUID().uuidString)", isDirectory: true)
        try fm.moveItem(at: target, to: aside)
        do {
            try fm.moveItem(at: staging, to: target)
        } catch {
            try? fm.moveItem(at: aside, to: target)
            throw error
        }
        try? fm.removeItem(at: aside)
    }

    /// Updates only `meta.json` (the set was confirmed again by the server).
    public func touchConfirmed(storeID: UUID, at date: Date) throws {
        do {
            try Self.metaData(date).write(to: directory(for: storeID).appendingPathComponent(Self.metaFile), options: .atomic)
        } catch {
            throw OfflinePackageStoreError.io("\(error)")
        }
    }

    /// Writes the store summary sidecar of an existing set (atomic). Not part of the manifest or any hash.
    public func saveStoreSummary(_ summary: OfflineStoreSummary, storeID: UUID) throws {
        guard summary.id == storeID else { throw OfflinePackageStoreError.invalidSet("summary of another store") }
        let dir = directory(for: storeID)
        guard FileManager.default.fileExists(atPath: dir.path) else { throw OfflinePackageStoreError.io("no stored set") }
        do {
            try JSONEncoder().encode(summary).write(to: dir.appendingPathComponent(Self.summaryFile), options: .atomic)
        } catch {
            throw OfflinePackageStoreError.io("\(error)")
        }
    }

    private static func metaData(_ date: Date) throws -> Data {
        try JSONEncoder().encode(Meta(schema: 1, confirmedAt: formatter().string(from: date)))
    }

    private func discard(_ storeID: UUID) {
        try? FileManager.default.removeItem(at: directory(for: storeID))
    }

    private func excludeFromBackup(_ url: URL) {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
    }

    /// More than `maxStores` sets: remove those with the oldest confirmed time (unknown time is oldest);
    /// the store just replaced is never removed.
    private func evictIfNeeded(keeping keep: UUID) {
        var ids = storedStoreIDs()
        while ids.count > maxStores {
            let candidates = ids.filter { $0 != keep }
            guard let oldest = candidates.min(by: { lhs, rhs in
                let l = confirmedAt(storeID: lhs) ?? .distantPast, r = confirmedAt(storeID: rhs) ?? .distantPast
                return l != r ? l < r : lhs.uuidString < rhs.uuidString
            }) else { return }
            discard(oldest)
            ids.removeAll { $0 == oldest }
        }
    }
}
