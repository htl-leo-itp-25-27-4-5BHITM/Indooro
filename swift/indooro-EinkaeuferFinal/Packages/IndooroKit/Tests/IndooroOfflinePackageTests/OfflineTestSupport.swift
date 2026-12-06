import Foundation
@testable import IndooroOfflinePackage

/// Builds package parts, manifests and a scriptable transport. Versions are computed from bytes like the server does.
enum Fixture {
    static let storeID = UUID(uuidString: "7F3A0000-0000-4000-8000-00000000ABCD")!
    static let otherStoreID = UUID(uuidString: "7F3A0000-0000-4000-8000-00000000BEEF")!
    static let format = "indooro-offline-store-package/1"

    static func json(_ object: Any) -> Data {
        try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    static func hex(_ data: Data) -> String { OfflineSHA256.hex(of: data) }

    static func layoutPart(marker: String = "a") -> Data {
        json([
            "storeId": storeID.uuidString.lowercased(), "layoutId": "11111111-1111-4111-8111-111111111111",
            "source": "ACTIVE", "fallback": false,
            "layout": ["name": "Layout \(marker)", "elements": [[String: Any]]()] as [String: Any],
        ] as [String: Any])
    }

    static func beaconsPart(count: Int = 2) -> Data {
        let beacons: [[String: Any]] = (0..<count).map { index in
            ["beaconCode": "B\(index)", "uuid": "0123456789abcdef0123456789abcdef", "major": 1, "minor": index] as [String: Any]
        }
        return json(["storeId": storeID.uuidString.lowercased(), "beacons": beacons] as [String: Any])
    }

    static func product(_ id: Int, _ name: String, price: Double? = 1.5, code: String = "310/1/1/1") -> [String: Any] {
        ["id": id, "name": name, "price": price as Any? ?? NSNull(), "layoutCode": code] as [String: Any]
    }

    static func cataloguePart(products: [[String: Any]]? = nil, truncated: Bool = false) -> Data {
        let list = products ?? [product(1, "Butter"), product(2, "Vollmilch 1 l"), product(3, "Milchschnitte")]
        return json(["storeId": storeID.uuidString.lowercased(), "storeCode": "S1", "truncated": truncated, "products": list] as [String: Any])
    }

    static func packageVersion(layout: String, beacons: String, catalogue: String) -> String {
        hex(Data("\(format)\nlayout:\(layout)\nbeacons:\(beacons)\ncatalogue:\(catalogue)\n".utf8))
    }

    /// Manifest object; `tweak` can break single fields before serialisation.
    static func manifestObject(layout: Data, beacons: Data, catalogue: Data, storeID: UUID = Fixture.storeID,
                               truncated: Bool = false) -> [String: Any] {
        let lv = hex(layout), bv = hex(beacons), cv = hex(catalogue)
        return [
            "format": format, "storeId": storeID.uuidString.lowercased(),
            "packageVersion": packageVersion(layout: lv, beacons: bv, catalogue: cv),
            "parts": [
                ["name": "layout", "version": lv, "bytes": layout.count, "count": NSNull(), "truncated": false] as [String: Any],
                ["name": "beacons", "version": bv, "bytes": beacons.count, "count": 2, "truncated": false] as [String: Any],
                ["name": "catalogue", "version": cv, "bytes": catalogue.count, "count": 3, "truncated": truncated] as [String: Any],
            ],
        ]
    }

    struct Package {
        var layout: Data, beacons: Data, catalogue: Data
        var manifest: Data { Fixture.json(Fixture.manifestObject(layout: layout, beacons: beacons, catalogue: catalogue)) }
        var packageVersion: String {
            Fixture.packageVersion(layout: Fixture.hex(layout), beacons: Fixture.hex(beacons), catalogue: Fixture.hex(catalogue))
        }
        func data(_ part: OfflinePart) -> Data {
            switch part { case .layout: return layout; case .beacons: return beacons; case .catalogue: return catalogue }
        }
    }

    static func package(marker: String = "a", catalogue: Data? = nil) -> Package {
        Package(layout: layoutPart(marker: marker), beacons: beaconsPart(), catalogue: catalogue ?? cataloguePart())
    }

    static func tempRoot() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("offline-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Relative path -> bytes of every file below `directory`.
    static func snapshot(_ directory: URL) -> [String: Data] {
        var result: [String: Data] = [:]
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) else { return result }
        let base = directory.standardizedFileURL.path
        for case let url as URL in enumerator {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            if !isDir.boolValue {
                result[String(url.standardizedFileURL.path.dropFirst(base.count))] = try? Data(contentsOf: url)
            }
        }
        return result
    }
}

actor FakeOfflineTransport: OfflinePackageTransport {
    private var manifests: [Result<Data, OfflineTransportError>]
    private var parts: [OfflinePart: [Result<Data, OfflineTransportError>]]
    private(set) var log: [String] = []
    private let delayNanos: UInt64

    init(manifests: [Result<Data, OfflineTransportError>],
         parts: [OfflinePart: [Result<Data, OfflineTransportError>]] = [:], delayNanos: UInt64 = 0) {
        self.manifests = manifests
        self.parts = parts
        self.delayNanos = delayNanos
    }

    private static func pop(_ queue: inout [Result<Data, OfflineTransportError>]) -> Result<Data, OfflineTransportError> {
        queue.count > 1 ? queue.removeFirst() : queue[0]
    }

    func manifest(storeID: UUID) async throws -> Data {
        log.append("manifest")
        if delayNanos > 0 { try? await Task.sleep(nanoseconds: delayNanos) }
        return try Self.pop(&manifests).get()
    }

    func part(storeID: UUID, part: OfflinePart) async throws -> Data {
        log.append("part:\(part.rawValue)")
        var queue = parts[part] ?? [.failure(.notFound)]
        let result = Self.pop(&queue)
        parts[part] = queue
        return try result.get()
    }

    var partRequests: [String] { log.filter { $0.hasPrefix("part:") } }
    var manifestRequests: Int { log.filter { $0 == "manifest" }.count }
}

final class FixedClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date = Date(timeIntervalSince1970: 1_800_000_000)) { self.now = now }
}
