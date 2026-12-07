import XCTest
@testable import IndooroOfflinePackage

final class OfflineManifestTests: XCTestCase {
    private let validator = OfflineManifestValidator(hasher: PureOfflineHasher())
    private let package = Fixture.package()

    private func object() -> [String: Any] {
        Fixture.manifestObject(layout: package.layout, beacons: package.beacons, catalogue: package.catalogue)
    }

    private func validate(_ object: [String: Any], store: UUID = Fixture.storeID) throws -> OfflineManifest {
        try validator.validate(Fixture.json(object), expectedStoreID: store)
    }

    private func parts(_ object: [String: Any]) -> [[String: Any]] { object["parts"] as! [[String: Any]] }

    func testValidManifest() throws {
        let manifest = try validate(object())
        XCTAssertEqual(manifest.packageVersion, package.packageVersion)
        XCTAssertEqual(manifest.version(of: .catalogue), Fixture.hex(package.catalogue))
        XCTAssertNil(manifest.part(.layout).count, "layout count is null and valid")
        XCTAssertEqual(manifest.part(.beacons).count, 2)
    }

    func testUnknownFormat() {
        var o = object(); o["format"] = "indooro-offline-store-package/2"
        XCTAssertThrowsError(try validate(o)) {
            XCTAssertEqual($0 as? OfflineManifestError, .unsupportedFormat("indooro-offline-store-package/2"))
        }
    }

    func testStoreIdIsCaseInsensitiveAndMismatchIsDetected() throws {
        var o = object(); o["storeId"] = Fixture.storeID.uuidString.uppercased()
        XCTAssertNoThrow(try validate(o))
        XCTAssertThrowsError(try validate(object(), store: Fixture.otherStoreID)) {
            XCTAssertEqual($0 as? OfflineManifestError, .storeMismatch)
        }
    }

    func testMissingPart() {
        var o = object(); o["parts"] = Array(parts(o).dropLast())
        XCTAssertThrowsError(try validate(o)) { XCTAssertEqual($0 as? OfflineManifestError, .partsInvalid("catalogue")) }
    }

    func testDuplicatePart() {
        var o = object(); o["parts"] = parts(o) + [parts(o)[0]]
        XCTAssertThrowsError(try validate(o)) { XCTAssertEqual($0 as? OfflineManifestError, .partsInvalid("layout")) }
    }

    func testBadHexVersions() {
        for bad in ["XYZ", String(repeating: "A", count: 64), String(repeating: "a", count: 63), ""] {
            var o = object()
            var p = parts(o); p[1]["version"] = bad; o["parts"] = p
            XCTAssertThrowsError(try validate(o), bad) { XCTAssertEqual($0 as? OfflineManifestError, .partsInvalid("beacons")) }
        }
    }

    func testNegativeBytesAreRejected() {
        var o = object(); var p = parts(o); p[2]["bytes"] = -1; o["parts"] = p
        XCTAssertThrowsError(try validate(o)) { XCTAssertEqual($0 as? OfflineManifestError, .partsInvalid("catalogue")) }
    }

    func testWrongPackageVersion() {
        var o = object(); o["packageVersion"] = String(repeating: "0", count: 64)
        XCTAssertThrowsError(try validate(o)) { XCTAssertEqual($0 as? OfflineManifestError, .manifestInconsistent) }
    }

    func testExtraUnknownPartIsIgnored() throws {
        var o = object()
        o["parts"] = parts(o) + [["name": "recipes", "version": String(repeating: "1", count: 64), "bytes": 3, "count": 1, "truncated": false] as [String: Any]]
        XCTAssertNoThrow(try validate(o))
    }

    func testNotJsonIsUnreadable() {
        XCTAssertThrowsError(try validator.validate(Data("nope".utf8), expectedStoreID: Fixture.storeID)) {
            XCTAssertEqual($0 as? OfflineManifestError, .unreadable)
        }
    }

    func testTruncatedFlagIsKept() throws {
        let o = Fixture.manifestObject(layout: package.layout, beacons: package.beacons, catalogue: package.catalogue, truncated: true)
        XCTAssertTrue(try validate(o).part(.catalogue).truncated)
    }
}
