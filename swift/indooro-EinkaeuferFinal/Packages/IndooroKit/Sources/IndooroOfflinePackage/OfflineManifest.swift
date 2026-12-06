import Foundation

public enum OfflinePart: String, CaseIterable, Sendable, Codable {
    case layout, beacons, catalogue
    /// Stored file name inside the store directory.
    public var fileName: String { rawValue + ".json" }
}

public struct OfflineManifestPart: Codable, Equatable, Sendable {
    public let name: String
    public let version: String
    public let bytes: Int
    public let count: Int?
    public let truncated: Bool
}

/// Manifest of the server (EP-41). Unknown keys are ignored.
public struct OfflineManifest: Codable, Equatable, Sendable {
    public static let format = "indooro-offline-store-package/1"
    public let format: String
    public let storeId: String
    public let packageVersion: String
    public let parts: [OfflineManifestPart]

    /// Valid manifests contain every part exactly once; see `OfflineManifestValidator`.
    public func part(_ part: OfflinePart) -> OfflineManifestPart {
        parts.first { $0.name == part.rawValue }!
    }

    public func version(of part: OfflinePart) -> String { self.part(part).version }
}

public enum OfflineManifestError: Error, Equatable, Sendable {
    case unreadable
    case unsupportedFormat(String)
    case storeMismatch
    /// Associated value: the part name that is missing, duplicated or malformed.
    case partsInvalid(String)
    case manifestInconsistent
}

public struct OfflineManifestValidator: Sendable {
    private let hasher: any OfflineHasher

    public init(hasher: any OfflineHasher = PureOfflineHasher()) { self.hasher = hasher }

    public func validate(_ data: Data, expectedStoreID: UUID) throws -> OfflineManifest {
        guard let manifest = try? JSONDecoder().decode(OfflineManifest.self, from: data) else {
            throw OfflineManifestError.unreadable
        }
        guard manifest.format == OfflineManifest.format else { throw OfflineManifestError.unsupportedFormat(manifest.format) }
        guard let id = UUID(uuidString: manifest.storeId), id == expectedStoreID else { throw OfflineManifestError.storeMismatch }
        for part in OfflinePart.allCases {
            let matching = manifest.parts.filter { $0.name == part.rawValue }
            guard matching.count == 1, let entry = matching.first,
                  Self.isHex64(entry.version), entry.bytes >= 0, (entry.count ?? 0) >= 0 else {
                throw OfflineManifestError.partsInvalid(part.rawValue)
            }
        }
        let text = "\(OfflineManifest.format)\nlayout:\(manifest.version(of: .layout))\nbeacons:\(manifest.version(of: .beacons))\ncatalogue:\(manifest.version(of: .catalogue))\n"
        guard hasher.hex(of: Data(text.utf8)) == manifest.packageVersion else { throw OfflineManifestError.manifestInconsistent }
        return manifest
    }

    static func isHex64(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 102) }
    }
}
