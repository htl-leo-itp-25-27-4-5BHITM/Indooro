import IndooroModels
import XCTest
@testable import IndooroPositioning

/// fix-positioning-pipeline-defects D6: numeric fallback only inside the same UUID (spec "Layout beacons are matched
/// by identity with numeric fallback"). Fixture elements are synthetic.
final class BeaconIdentityMatchingTests: XCTestCase {
    private let uuidU = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    private let uuidV = UUID(uuidString: "99999999-2222-3333-4444-555555555555")!

    private func beacon(_ name: String, uuid: UUID?, major: UInt16?, minor: UInt16?) -> IndooroBeacon {
        IndooroBeacon(id: name, name: name, beaconUUID: uuid, beaconMajor: major, beaconMinor: minor, positionX: 1, positionY: 1)
    }

    private func catalogFromElements(_ json: String) throws -> BeaconCatalog {
        let data = Data("""
        {"shopName": "Test", "gridSize": {"width": 12, "height": 12}, "elements": [\(json)]}
        """.utf8)
        let layout = try JSONDecoder().decode(LayoutData.self, from: data)
        return BeaconCatalog(elements: layout.elements)
    }

    func testLayoutWithoutMajorMinorMatchesByTrailingInteger() throws {
        let catalog = try catalogFromElements("""
        {"id": 1, "type": "beacon", "beaconId": "Beacon 3", "beaconUUID": "\(uuidU.uuidString)", "x": 1, "y": 1}
        """)
        let match = catalog.match(BeaconIdentity(uuid: uuidU, major: 3, minor: 3))
        XCTAssertEqual(match.name, "Beacon 3")
        XCTAssertNotEqual(match, .unmatched)
    }

    func testFallbackInsideSameUUIDWhenExplicitIdentityDiffers() {
        let catalog = BeaconCatalog(beacons: [beacon("Indooro3", uuid: uuidU, major: 1, minor: 30)])
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 9, minor: 3)), .fallback("Indooro3"))
    }

    func testForeignUUIDWithCollidingMinorIsUnmatched() {
        let catalog = BeaconCatalog(beacons: [beacon("Indooro3", uuid: uuidU, major: 1, minor: 30)])
        let result = catalog.match(BeaconIdentity(uuid: uuidV, major: 9, minor: 3))
        XCTAssertEqual(result, .unmatched)
        XCTAssertNil(catalog.rangingName(for: BeaconIdentity(uuid: uuidV, major: 9, minor: 3)))
        XCTAssertNil(catalog.explicitName(for: BeaconIdentity(uuid: uuidV, major: 9, minor: 3)))
    }

    func testLayoutBeaconWithoutUUIDIsNeverMatchedByFallback() {
        let catalog = BeaconCatalog(beacons: [beacon("Indooro3", uuid: nil, major: nil, minor: nil)])
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 3, minor: 3)), .unmatched)
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 7, minor: 3)), .unmatched)
    }

    func testNamePathIsRejectedForFramesWithAnUnmatchedIBeaconIdentity() {
        XCTAssertFalse(BeaconCatalog.acceptsNamePath(identity: BeaconIdentity(uuid: uuidV, major: 9, minor: 3)))
        XCTAssertTrue(BeaconCatalog.acceptsNamePath(identity: nil))
    }

    func testExactMatchWinsOverFallbackCandidate() {
        let catalog = BeaconCatalog(beacons: [
            beacon("Indooro3", uuid: uuidU, major: 1, minor: 30),
            beacon("Indooro7", uuid: uuidU, major: 9, minor: 3)
        ])
        // Trailing integer 3 of "Indooro3" would also match minor 3, but the exact identity of "Indooro7" wins.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 9, minor: 3)), .exact("Indooro7"))
    }

    func testFallbackOrderBothThenMinorThenMajor() {
        let catalog = BeaconCatalog(beacons: [
            beacon("Indooro5", uuid: uuidU, major: 100, minor: 101),
            beacon("Indooro4", uuid: uuidU, major: 102, minor: 103),
            beacon("Indooro6", uuid: uuidU, major: 104, minor: 105)
        ])
        // Both major and minor equal 4: preferred over a candidate that only equals the minor (5) or the major (6).
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 4, minor: 4)), .fallback("Indooro4"))
        // Minor beats major: minor 5 selects "Indooro5", although major 6 would select "Indooro6".
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 6, minor: 5)), .fallback("Indooro5"))
        // Only the major matches.
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 6, minor: 77)), .fallback("Indooro6"))
        XCTAssertEqual(catalog.match(BeaconIdentity(uuid: uuidU, major: 8, minor: 77)), .unmatched)
    }
}
