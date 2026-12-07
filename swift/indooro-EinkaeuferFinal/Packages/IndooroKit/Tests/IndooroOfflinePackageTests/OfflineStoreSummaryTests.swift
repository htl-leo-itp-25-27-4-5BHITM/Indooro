import XCTest
import IndooroModels
@testable import IndooroOfflinePackage

final class OfflineStoreSummaryTests: XCTestCase {
    private func makeStore() -> (OfflinePackageStore, URL) {
        let root = Fixture.tempRoot()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return (OfflinePackageStore(root: root), root)
    }

    private func installFixturePackage(_ store: OfflinePackageStore, storeID: UUID = Fixture.storeID, marker: String = "a") throws {
        let package = Fixture.package(marker: marker)
        try store.replaceSet(storeID: storeID, manifest: package.manifest,
                             parts: [.layout: package.layout, .beacons: package.beacons, .catalogue: package.catalogue],
                             confirmedAt: DetectionFixture.epoch)
    }

    func testRoundTripWithAllFields() throws {
        let full = OfflineStoreSummary(id: Fixture.storeID, storeCode: "S1", name: "Markt", city: "Leonding", address: "Hauptstr. 1, 4060 Leonding",
                                       street: "Hauptstr. 1", zipCode: "4060", country: "AT", latitude: 48.27, longitude: 14.25)
        let decoded = try JSONDecoder().decode(OfflineStoreSummary.self, from: JSONEncoder().encode(full))
        XCTAssertEqual(decoded, full)
        XCTAssertEqual(decoded.schema, 1)
        XCTAssertEqual(decoded.mobile.id, Fixture.storeID)
        XCTAssertEqual(decoded.mobile.latitude, 48.27)
        XCTAssertEqual(OfflineStoreSummary(decoded.mobile), full)
    }

    func testRoundTripWithoutOptionalFields() throws {
        let minimal = DetectionFixture.summary(Fixture.storeID)
        let decoded = try JSONDecoder().decode(OfflineStoreSummary.self, from: JSONEncoder().encode(minimal))
        XCTAssertEqual(decoded, minimal)
        XCTAssertNil(decoded.address)
        XCTAssertNil(decoded.latitude)
    }

    func testSaveThenLoad() throws {
        let (store, _) = makeStore()
        try installFixturePackage(store)
        try store.saveStoreSummary(DetectionFixture.summary(Fixture.storeID, name: "Eins"), storeID: Fixture.storeID)
        XCTAssertEqual(store.loadStoreSummary(storeID: Fixture.storeID)?.name, "Eins")
        try store.saveStoreSummary(DetectionFixture.summary(Fixture.storeID, name: "Zwei"), storeID: Fixture.storeID)
        XCTAssertEqual(store.loadStoreSummary(storeID: Fixture.storeID)?.name, "Zwei")
    }

    func testSidecarOfAnotherStoreIsIgnored() throws {
        let (store, _) = makeStore()
        try installFixturePackage(store)
        let foreign = try JSONEncoder().encode(DetectionFixture.summary(Fixture.otherStoreID))
        try foreign.write(to: store.directory(for: Fixture.storeID).appendingPathComponent("store.json"))
        XCTAssertNil(store.loadStoreSummary(storeID: Fixture.storeID))
        XCTAssertThrowsError(try store.saveStoreSummary(DetectionFixture.summary(Fixture.otherStoreID), storeID: Fixture.storeID))
    }

    func testUndecodableBytesGiveNil() throws {
        let (store, _) = makeStore()
        try installFixturePackage(store)
        try Data("not json".utf8).write(to: store.directory(for: Fixture.storeID).appendingPathComponent("store.json"))
        XCTAssertNil(store.loadStoreSummary(storeID: Fixture.storeID))
        XCTAssertNil(store.loadStoreSummary(storeID: Fixture.otherStoreID), "no directory at all")
    }

    func testReplaceSetKeepsSidecar() throws {
        let (store, _) = makeStore()
        try installFixturePackage(store, marker: "a")
        try store.saveStoreSummary(DetectionFixture.summary(Fixture.storeID, name: "Bleibt"), storeID: Fixture.storeID)
        try installFixturePackage(store, marker: "b")
        XCTAssertEqual(store.loadStoreSummary(storeID: Fixture.storeID)?.name, "Bleibt")
        XCTAssertNotNil(store.loadVerified(storeID: Fixture.storeID))
    }

    func testEvictionRemovesSidecarWithDirectory() throws {
        let root = Fixture.tempRoot()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let store = OfflinePackageStore(root: root, maxStores: 1)
        try DetectionFixture.install(store, storeID: DetectionFixture.storeA, entries: [], confirmedAt: DetectionFixture.epoch.addingTimeInterval(-DetectionFixture.day))
        try DetectionFixture.install(store, storeID: DetectionFixture.storeB, entries: [], confirmedAt: DetectionFixture.epoch)
        XCTAssertNil(store.loadStoreSummary(storeID: DetectionFixture.storeA))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directory(for: DetectionFixture.storeA).path))
        XCTAssertNotNil(store.loadStoreSummary(storeID: DetectionFixture.storeB))
    }

    func testSetWithoutSidecarLoadsAsBefore() throws {
        let (store, _) = makeStore()
        try installFixturePackage(store)
        XCTAssertNotNil(store.loadVerified(storeID: Fixture.storeID))
        XCTAssertNil(store.loadStoreSummary(storeID: Fixture.storeID))
        XCTAssertTrue(store.isComplete(storeID: Fixture.storeID))
    }
}
