import Foundation
import IndooroModels
@testable import IndooroOfflinePackage

/// Fixtures for the offline store detection tests: stored sets of several stores with chosen beacons parts.
enum DetectionFixture {
    static let epoch = Date(timeIntervalSince1970: 1_800_000_000)
    static let day: TimeInterval = 86_400
    static let uuidA = UUID(uuidString: "01234567-89AB-CDEF-0123-456789ABCDEF")!
    static let uuidB = UUID(uuidString: "FEDCBA98-7654-3210-FEDC-BA9876543210")!
    static let storeA = UUID(uuidString: "7F3A0000-0000-4000-8000-00000000A001")!
    static let storeB = UUID(uuidString: "7F3A0000-0000-4000-8000-00000000B002")!
    static let storeC = UUID(uuidString: "7F3A0000-0000-4000-8000-00000000C003")!

    /// One entry of a beacons part. `uuid` is a raw string so that bad spellings can be stored.
    struct Entry {
        var code: String
        var uuid: String
        var major: Int?
        var minor: Int?
    }

    static func hex32(_ uuid: UUID) -> String { uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    static func entry(_ code: String, _ uuid: UUID, _ major: Int?, _ minor: Int?) -> Entry {
        Entry(code: code, uuid: hex32(uuid), major: major, minor: minor)
    }

    static func beaconsPart(storeID: UUID, _ entries: [Entry]) -> Data {
        let list: [[String: Any]] = entries.map {
            ["beaconCode": $0.code, "uuid": $0.uuid, "major": $0.major as Any? ?? NSNull(), "minor": $0.minor as Any? ?? NSNull()]
        }
        return Fixture.json(["storeId": storeID.uuidString.lowercased(), "beacons": list] as [String: Any])
    }

    static func summary(_ id: UUID, name: String = "Markt") -> OfflineStoreSummary {
        OfflineStoreSummary(id: id, storeCode: "S-\(id.uuidString.prefix(4))", name: name, city: "Leonding")
    }

    /// Writes a verified set for `storeID` with the given beacons part. `summary: false` leaves the sidecar out.
    @discardableResult
    static func install(_ store: OfflinePackageStore, storeID: UUID, entries: [Entry], confirmedAt: Date?,
                        summary withSummary: Bool = true) throws -> Data {
        let beacons = beaconsPart(storeID: storeID, entries)
        let manifest = Fixture.json(Fixture.manifestObject(layout: Fixture.layoutPart(), beacons: beacons,
                                                           catalogue: Fixture.cataloguePart(), storeID: storeID))
        try store.replaceSet(storeID: storeID, manifest: manifest,
                             parts: [.layout: Fixture.layoutPart(), .beacons: beacons, .catalogue: Fixture.cataloguePart()],
                             confirmedAt: confirmedAt ?? epoch)
        if confirmedAt == nil { try FileManager.default.removeItem(at: store.directory(for: storeID).appendingPathComponent("meta.json")) }
        if withSummary { try store.saveStoreSummary(summary(storeID), storeID: storeID) }
        return beacons
    }
}
