import IndooroModels
import XCTest
@testable import IndooroNavigation
@testable import IndooroPositioning

/// fix-positioning-pipeline-defects D2: one identity match with a UUID-restricted numeric fallback.
final class BeaconIdentityMatchingTests: XCTestCase {
    private let uuidU = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    private let uuidV = UUID(uuidString: "99999999-2222-3333-4444-555555555555")!

    private func element(_ id: Int, name: String, uuid: UUID?, major: Int?, minor: Int?) throws -> LayoutElement {
        var fields = "\"id\": \(id), \"type\": \"beacon\", \"beaconId\": \"\(name)\", \"x\": 1, \"y\": 1"
        if let uuid { fields += ", \"beaconUUID\": \"\(uuid.uuidString)\"" }
        if let major { fields += ", \"beaconMajor\": \(major)" }
        if let minor { fields += ", \"beaconMinor\": \(minor)" }
        return try JSONDecoder().decode(LayoutElement.self, from: Data("{\(fields)}".utf8))
    }

    private func catalog(_ elements: LayoutElement...) -> BeaconCatalog {
        BeaconCatalog(elements: elements)
    }

    func testExactMatchWins() throws {
        let catalog = catalog(
            try element(1, name: "Indooro3", uuid: uuidU, major: 1, minor: 3),
            try element(2, name: "Indooro7", uuid: uuidU, major: 1, minor: 9)
        )
        // Minor 9 equals no trailing number of the first beacon; exact identity of the second wins over any fallback.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 1, minor: 9)), .exact("Indooro7"))
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 1, minor: 3)), .exact("Indooro3"))
    }

    func testFallbackInsideTheSameUUIDWhenLayoutLacksMajorAndMinor() throws {
        let catalog = catalog(try element(1, name: "Beacon 3", uuid: uuidU, major: nil, minor: nil))
        XCTAssertEqual(BeaconCatalog(elements: []).beacons.count, 0)
        // Layout default major/minor = trailing integer 3, so this is in fact exact; use another identity for fallback.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 3, minor: 3)), .exact("Beacon 3"))
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 9, minor: 3)), .fallback("Beacon 3"))
    }

    func testForeignUUIDWithCollidingMinorIsUnmatched() throws {
        let catalog = catalog(try element(1, name: "Indooro3", uuid: uuidU, major: 1, minor: 3))
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidV, major: 9, minor: 3)), .unmatched)
        XCTAssertNil(catalog.rangingName(for: BeaconIdentity(uuid: uuidV, major: 9, minor: 3)))
    }

    func testLayoutBeaconWithoutUUIDIsNeverAFallbackCandidate() throws {
        let catalog = catalog(try element(1, name: "Indooro3", uuid: nil, major: nil, minor: nil))
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 9, minor: 3)), .unmatched)
    }

    func testFallbackOrderBothThenMinorThenMajor() throws {
        let catalog = catalog(
            try element(1, name: "Indooro5", uuid: uuidU, major: 50, minor: 50),
            try element(2, name: "Indooro7", uuid: uuidU, major: 70, minor: 70),
            try element(3, name: "Indooro2", uuid: uuidU, major: 20, minor: 20)
        )
        // major 7 and minor 7 both equal the trailing number of Indooro7.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 7, minor: 7)), .fallback("Indooro7"))
        // minor 5 matches Indooro5 even though major 2 matches Indooro2: minor beats major.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 2, minor: 5)), .fallback("Indooro5"))
        // only major 2 matches.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 2, minor: 99)), .fallback("Indooro2"))
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 98, minor: 99)), .unmatched)
    }

    func testNamePathOnlyForFramesWithoutIBeaconIdentity() {
        XCTAssertTrue(BeaconCatalog.acceptsNamePath(identity: nil))
        XCTAssertFalse(BeaconCatalog.acceptsNamePath(identity: BeaconIdentity(uuid: uuidV, major: 9, minor: 3)))
    }
}
