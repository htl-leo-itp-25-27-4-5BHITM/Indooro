import XCTest
@testable import IndooroOfflinePackage

final class OfflinePackageSyncServiceTests: XCTestCase {
    private var root: URL!
    private let clock = FixedClock()

    override func setUp() { root = Fixture.tempRoot() }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private var store: OfflinePackageStore { OfflinePackageStore(root: root) }

    private func service(_ transport: FakeOfflineTransport) -> OfflinePackageSyncService {
        let clock = self.clock
        return OfflinePackageSyncService(transport: transport, store: store, clock: { clock.now })
    }

    private func partResults(_ package: Fixture.Package) -> [OfflinePart: [Result<Data, OfflineTransportError>]] {
        [.layout: [.success(package.layout)], .beacons: [.success(package.beacons)], .catalogue: [.success(package.catalogue)]]
    }

    private func install(_ package: Fixture.Package) throws {
        try store.replaceSet(storeID: Fixture.storeID, manifest: package.manifest,
                             parts: [.layout: package.layout, .beacons: package.beacons, .catalogue: package.catalogue],
                             confirmedAt: clock.now.addingTimeInterval(-3600))
    }

    private func storedBytes() -> [String: Data] { Fixture.snapshot(store.directory(for: Fixture.storeID)) }

    func testFirstSyncDownloadsAllPartsAndStoresTheSet() async throws {
        let package = Fixture.package()
        let transport = FakeOfflineTransport(manifests: [.success(package.manifest)], parts: partResults(package))
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .updated([.layout, .beacons, .catalogue]))
        let partRequests = await transport.partRequests
        XCTAssertEqual(partRequests.sorted(), ["part:beacons", "part:catalogue", "part:layout"])
        let loaded = try XCTUnwrap(store.loadVerified(storeID: Fixture.storeID))
        XCTAssertEqual(loaded.catalogue, package.catalogue)
        XCTAssertEqual(loaded.confirmedAt, clock.now)
    }

    func testUnchangedPackageSendsNoPartRequest() async throws {
        let package = Fixture.package()
        try install(package)
        let transport = FakeOfflineTransport(manifests: [.success(package.manifest)])
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .upToDate)
        let requests = await transport.log
        XCTAssertEqual(requests, ["manifest"])
        XCTAssertEqual(store.loadVerified(storeID: Fixture.storeID)?.confirmedAt, clock.now, "confirmed time updated")
    }

    func testOnlyChangedPartIsDownloaded() async throws {
        let old = Fixture.package()
        try install(old)
        let newer = Fixture.package(catalogue: Fixture.cataloguePart(products: [Fixture.product(9, "Neu")]))
        let transport = FakeOfflineTransport(manifests: [.success(newer.manifest)], parts: partResults(newer))
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .updated([.catalogue]))
        let partRequests = await transport.partRequests
        XCTAssertEqual(partRequests, ["part:catalogue"])
        let loaded = try XCTUnwrap(store.loadVerified(storeID: Fixture.storeID))
        XCTAssertEqual(loaded.layout, old.layout)
        XCTAssertEqual(loaded.beacons, old.beacons)
        XCTAssertEqual(loaded.catalogue, newer.catalogue)
    }

    func testCorruptStoredPartIsDownloadedAgain() async throws {
        let package = Fixture.package()
        try install(package)
        try Data("broken".utf8).write(to: store.directory(for: Fixture.storeID).appendingPathComponent("layout.json"))
        let newer = Fixture.package(catalogue: Fixture.cataloguePart(products: [Fixture.product(9, "Neu")]))
        // Same layout version as stored, but the stored layout bytes are corrupt: they must not be reused.
        let transport = FakeOfflineTransport(manifests: [.success(newer.manifest)], parts: partResults(newer))
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .updated([.layout, .catalogue]))
        XCTAssertEqual(store.loadVerified(storeID: Fixture.storeID)?.layout, package.layout)
    }

    func testDamagedStoredManifestIsNotTrustedAndDoesNotCrash() async throws {
        let package = Fixture.package()
        try install(package)
        // Valid JSON of the right shape but without the three parts: must be treated as no usable stored manifest.
        let damaged = Fixture.json(["format": OfflineManifest.format, "storeId": Fixture.storeID.uuidString.lowercased(),
                                    "packageVersion": String(repeating: "0", count: 64), "parts": [Any]()])
        try damaged.write(to: store.directory(for: Fixture.storeID).appendingPathComponent("manifest.json"))
        XCTAssertNil(store.loadManifest(storeID: Fixture.storeID))
        let transport = FakeOfflineTransport(manifests: [.success(package.manifest)], parts: partResults(package))
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .updated([.layout, .beacons, .catalogue]))
        XCTAssertNotNil(store.loadVerified(storeID: Fixture.storeID))
    }

    func testWrongHashThenSuccess() async throws {
        let package = Fixture.package()
        var parts = partResults(package)
        parts[.catalogue] = [.success(Data("{\"stale\":1}".utf8)), .success(package.catalogue)]
        let transport = FakeOfflineTransport(manifests: [.success(package.manifest)], parts: parts)
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .updated([.layout, .beacons, .catalogue]))
        let manifests = await transport.manifestRequests
        XCTAssertEqual(manifests, 2, "manifest requested again after the wrong hash")
        XCTAssertEqual(store.loadVerified(storeID: Fixture.storeID)?.catalogue, package.catalogue)
    }

    func testDriftBetweenManifestAndPartSecondManifestMatches() async throws {
        let first = Fixture.package()
        let second = Fixture.package(catalogue: Fixture.cataloguePart(products: [Fixture.product(7, "Frisch")]))
        var parts = partResults(second)
        parts[.layout] = [.success(second.layout)]
        let transport = FakeOfflineTransport(manifests: [.success(first.manifest), .success(second.manifest)], parts: parts)
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .updated([.layout, .beacons, .catalogue]))
        XCTAssertEqual(store.loadVerified(storeID: Fixture.storeID)?.catalogue, second.catalogue)
    }

    func testPermanentDriftEndsAfterThreeAttempts() async throws {
        let old = Fixture.package(marker: "old")
        try install(old)
        let before = storedBytes()
        let newer = Fixture.package(marker: "new")
        let transport = FakeOfflineTransport(manifests: [.success(newer.manifest)],
                                             parts: [.layout: [.success(Data("x".utf8))], .beacons: [.success(Data("x".utf8))], .catalogue: [.success(Data("x".utf8))]])
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .failed(.inconsistent))
        let manifests = await transport.manifestRequests
        XCTAssertEqual(manifests, 3)
        XCTAssertEqual(storedBytes(), before, "stored set unchanged")
    }

    func testNotAvailableKeepsStoredSet() async throws {
        try install(Fixture.package())
        let before = storedBytes()
        let transport = FakeOfflineTransport(manifests: [.failure(.notFound)])
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .notAvailable)
        XCTAssertEqual(storedBytes(), before)
    }

    func testServerBusyCarriesRetryAfter() async throws {
        try install(Fixture.package())
        let before = storedBytes()
        let transport = FakeOfflineTransport(manifests: [.failure(.serverBusy(retryAfter: 30))])
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .serverBusy(retryAfter: 30))
        XCTAssertEqual(storedBytes(), before)
        let withoutHeader = await service(FakeOfflineTransport(manifests: [.failure(.serverBusy(retryAfter: nil))])).sync(storeID: Fixture.storeID)
        XCTAssertEqual(withoutHeader, .serverBusy(retryAfter: 30), "fixed server default of EP-41 decision 8")
    }

    func testOfflineAndOtherTransportFailures() async throws {
        try install(Fixture.package())
        let before = storedBytes()
        let offline = await service(FakeOfflineTransport(manifests: [.failure(.offline)])).sync(storeID: Fixture.storeID)
        XCTAssertEqual(offline, .offline)
        let other = await service(FakeOfflineTransport(manifests: [.failure(.other("HTTP 500"))])).sync(storeID: Fixture.storeID)
        XCTAssertEqual(other, .failed(.transport("HTTP 500")))
        XCTAssertEqual(storedBytes(), before)
    }

    func testFailureWhileDownloadingKeepsStoredSet() async throws {
        let old = Fixture.package(marker: "old")
        try install(old)
        let before = storedBytes()
        let newer = Fixture.package(marker: "new", catalogue: Fixture.cataloguePart(products: [Fixture.product(9, "Neu")]))
        var parts = partResults(newer)
        parts[.catalogue] = [.failure(.offline)]
        let transport = FakeOfflineTransport(manifests: [.success(newer.manifest)], parts: parts)
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .offline)
        XCTAssertEqual(storedBytes(), before)
    }

    func testCataloguePart503IsServerBusy() async throws {
        let package = Fixture.package()
        var parts = partResults(package)
        parts[.catalogue] = [.failure(.serverBusy(retryAfter: 12))]
        let outcome = await service(FakeOfflineTransport(manifests: [.success(package.manifest)], parts: parts)).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .serverBusy(retryAfter: 12))
        XCTAssertNil(store.loadVerified(storeID: Fixture.storeID))
    }

    func testUnreadablePartIsNotStored() async throws {
        let old = Fixture.package(marker: "old")
        try install(old)
        let before = storedBytes()
        // Hash matches the manifest but the bytes are not a catalogue.
        let junk = Data("[1,2,3]".utf8)
        let newer = Fixture.package(marker: "old", catalogue: junk)
        let transport = FakeOfflineTransport(manifests: [.success(newer.manifest)], parts: partResults(newer))
        let outcome = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(outcome, .failed(.partUnreadable(.catalogue)))
        XCTAssertEqual(storedBytes(), before)
    }

    func testInvalidManifestsNeverDownload() async throws {
        let package = Fixture.package()
        var wrongFormat = Fixture.manifestObject(layout: package.layout, beacons: package.beacons, catalogue: package.catalogue)
        wrongFormat["format"] = "indooro-offline-store-package/2"
        var wrongVersion = Fixture.manifestObject(layout: package.layout, beacons: package.beacons, catalogue: package.catalogue)
        wrongVersion["packageVersion"] = String(repeating: "0", count: 64)
        let otherStore = Fixture.manifestObject(layout: package.layout, beacons: package.beacons, catalogue: package.catalogue, storeID: Fixture.otherStoreID)
        let cases: [([String: Any], OfflineSyncOutcome)] = [
            (wrongFormat, .failed(.unsupportedFormat("indooro-offline-store-package/2"))),
            (wrongVersion, .failed(.manifestInconsistent)),
            (otherStore, .failed(.storeMismatch)),
        ]
        for (object, expected) in cases {
            let transport = FakeOfflineTransport(manifests: [.success(Fixture.json(object))], parts: partResults(package))
            let outcome = await service(transport).sync(storeID: Fixture.storeID)
            XCTAssertEqual(outcome, expected)
            let requests = await transport.log
            XCTAssertEqual(requests, ["manifest"])
        }
        XCTAssertNil(store.loadVerified(storeID: Fixture.storeID))
    }

    func testConcurrentCallsShareOneRun() async throws {
        let package = Fixture.package()
        let transport = FakeOfflineTransport(manifests: [.success(package.manifest)], parts: partResults(package), delayNanos: 100_000_000)
        let svc = service(transport)
        async let first = svc.sync(storeID: Fixture.storeID)
        async let second = svc.sync(storeID: Fixture.storeID)
        let (a, b) = await (first, second)
        XCTAssertEqual(a, b)
        let manifests = await transport.manifestRequests
        XCTAssertEqual(manifests, 1)
        let partRequests = await transport.partRequests
        XCTAssertEqual(partRequests.count, 3)
        // A later call starts a new run.
        _ = await svc.sync(storeID: Fixture.storeID)
        let after = await transport.manifestRequests
        XCTAssertEqual(after, 2)
    }

    func testSyncOfOneStoreWritesOnlyItsDirectory() async throws {
        let package = Fixture.package()
        let transport = FakeOfflineTransport(manifests: [.success(package.manifest)], parts: partResults(package))
        _ = await service(transport).sync(storeID: Fixture.storeID)
        XCTAssertEqual(store.storedStoreIDs(), [Fixture.storeID])
        XCTAssertNil(store.loadVerified(storeID: Fixture.otherStoreID))
    }
}
