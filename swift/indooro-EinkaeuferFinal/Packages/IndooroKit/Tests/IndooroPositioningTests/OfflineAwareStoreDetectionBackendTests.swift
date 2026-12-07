import Foundation
import IndooroModels
import IndooroNetworking
import IndooroOfflinePackage
import IndooroPositioningTestSupport
import XCTest
@testable import IndooroPositioning

/// add-ios-offline-store-detection-from-stored-packages task 4.1: mapping of `APIError`, flow through
/// `StoreDetectionService` with a stored package, offline miss keeps the old behaviour, UUID fallback.
final class OfflineAwareStoreDetectionBackendTests: XCTestCase {
    private let storeID = UUID(uuidString: "7F3A0000-0000-4000-8000-00000000A001")!
    private let beaconUUID = UUID(uuidString: "01234567-89AB-CDEF-0123-456789ABCDEF")!
    private let byBeaconPath = "/mobile/stores/by-beacon"
    private let identitiesPath = "/mobile/stores/beacon-identities"
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeStore(beacons: [[String: Any]]) throws -> OfflinePackageStore {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("offline-aware-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let store = OfflinePackageStore(root: root)
        func json(_ object: Any) -> Data { try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) }
        let layout = json(["storeId": storeID.uuidString.lowercased(), "layout": ["elements": [Any]()]] as [String: Any])
        let beaconsPart = json(["storeId": storeID.uuidString.lowercased(), "beacons": beacons] as [String: Any])
        let catalogue = json(["storeId": storeID.uuidString.lowercased(), "storeCode": "S1", "truncated": false, "products": [Any]()] as [String: Any])
        let versions = [layout, beaconsPart, catalogue].map { OfflineSHA256.hex(of: $0) }
        let packageVersion = OfflineSHA256.hex(of: Data("\(OfflineManifest.format)\nlayout:\(versions[0])\nbeacons:\(versions[1])\ncatalogue:\(versions[2])\n".utf8))
        let parts: [[String: Any]] = [("layout", layout, versions[0]), ("beacons", beaconsPart, versions[1]), ("catalogue", catalogue, versions[2])].map {
            ["name": $0.0, "version": $0.2, "bytes": $0.1.count, "count": NSNull(), "truncated": false] as [String: Any]
        }
        let manifest = json(["format": OfflineManifest.format, "storeId": storeID.uuidString.lowercased(),
                             "packageVersion": packageVersion, "parts": parts] as [String: Any])
        try store.replaceSet(storeID: storeID, manifest: manifest,
                             parts: [.layout: layout, .beacons: beaconsPart, .catalogue: catalogue], confirmedAt: now)
        try store.saveStoreSummary(OfflineStoreSummary(id: storeID, storeCode: "S1", name: "Offline-Markt", city: "Leonding"), storeID: storeID)
        return store
    }

    private func storedBeacons() -> [[String: Any]] {
        [["beaconCode": "B-07", "uuid": "0123456789abcdef0123456789abcdef", "major": 1, "minor": 7] as [String: Any]]
    }

    private func backend(client: FakeAPIClient, store: OfflinePackageStore, deadline: TimeInterval = 4,
                         sleep: (@Sendable (TimeInterval) async throws -> Void)? = nil) -> OfflineAwareStoreDetectionBackend {
        let index = OfflineBeaconIndex.build(store: store)
        let current = now
        return OfflineAwareStoreDetectionBackend(online: APIStoreDetectionBackend(client: client), index: { index },
                                                 now: { current }, deadline: deadline, sleep: sleep)
    }

    // MARK: Mapping of APIError

    func testConnectivityFailuresFallBack() {
        XCTAssertTrue(OfflineAwareStoreDetectionBackend.isConnectivityFailure(APIError.offline))
        XCTAssertTrue(OfflineAwareStoreDetectionBackend.isConnectivityFailure(APIError.transport(.timedOut)))
        XCTAssertTrue(OfflineAwareStoreDetectionBackend.isConnectivityFailure(APIError.transport(.networkConnectionLost)))
        for status in [502, 503, 504] {
            XCTAssertTrue(OfflineAwareStoreDetectionBackend.isConnectivityFailure(APIError.http(status: status, message: nil)), "\(status)")
        }
    }

    func testOtherFailuresDoNotFallBack() {
        let errors: [APIError] = [.http(status: 404, message: nil), .http(status: 409, message: nil), .http(status: 400, message: nil),
                                  .http(status: 500, message: nil), .decoding("x"), .cancelled]
        for error in errors {
            XCTAssertFalse(OfflineAwareStoreDetectionBackend.isConnectivityFailure(error), "\(error)")
        }
        XCTAssertFalse(OfflineAwareStoreDetectionBackend.isConnectivityFailure(CancellationError()))
    }

    func testIdentityMapsToKeyAndBack() {
        let identity = BeaconIdentity(uuid: beaconUUID, major: 65_535, minor: 0)
        let key = OfflineAwareStoreDetectionBackend.key(identity)
        XCTAssertEqual(key, OfflineBeaconKey(uuid: beaconUUID, major: 65_535, minor: 0))
        XCTAssertEqual(OfflineAwareStoreDetectionBackend.identity(key), identity)
    }

    // MARK: Flow

    func testOfflineFailureWithStoredPackageDetectsTheStoreThroughTheService() async throws {
        let client = FakeAPIClient()
        client.respond(byBeaconPath, with: .failure(.offline))
        let service = StoreDetectionService(backend: backend(client: client, store: try makeStore(beacons: storedBeacons())), clock: TestClock())
        let identity = BeaconIdentity(uuid: beaconUUID, major: 1, minor: 7)
        await service.observe(BeaconSample(source: .advertisement(txPower: nil), rssi: -70, timestamp: 0, identity: identity))
        var iterator = service.events.makeAsyncIterator()
        guard case let .detected(response, key)? = await iterator.next() else { return XCTFail("expected detected") }
        XCTAssertEqual(response.store.name, "Offline-Markt")
        XCTAssertEqual(key, identity.uuidLookupKey)
        XCTAssertEqual(client.callCount(byBeaconPath), 1, "one failed online request, nothing else")
    }

    func testServerAnswering404IsNotFoundAndStoredPackageIsNotUsed() async throws {
        let client = FakeAPIClient()
        client.respond(byBeaconPath, with: .failure(.http(status: 404, message: nil)))
        let service = StoreDetectionService(backend: backend(client: client, store: try makeStore(beacons: storedBeacons())), clock: TestClock())
        await service.observe(BeaconSample(source: .advertisement(txPower: nil), rssi: -70,
                                           timestamp: 0, identity: BeaconIdentity(uuid: beaconUUID, major: 1, minor: 7)))
        var iterator = service.events.makeAsyncIterator()
        guard case .notFound? = await iterator.next() else { return XCTFail("expected notFound") }
    }

    func testConflictAnswerDoesNotUseTheStoredPackage() async throws {
        let client = FakeAPIClient()
        client.respond(byBeaconPath, with: .failure(.http(status: 409, message: nil)))
        let sut = backend(client: client, store: try makeStore(beacons: storedBeacons()))
        do {
            _ = try await sut.store(for: BeaconIdentity(uuid: beaconUUID, major: 1, minor: 7))
            XCTFail("expected the 409 error")
        } catch {
            XCTAssertEqual(error as? APIError, .http(status: 409, message: nil))
        }
    }

    func testOfflineMissKeepsTheOldBehaviour() async throws {
        let client = FakeAPIClient()
        client.respond(byBeaconPath, with: .failure(.offline))
        let clock = TestClock()
        let service = StoreDetectionService(backend: backend(client: client, store: try makeStore(beacons: storedBeacons())), clock: clock)
        let unknown = BeaconIdentity(uuid: beaconUUID, major: 1, minor: 99)
        let sample = BeaconSample(source: .advertisement(txPower: nil), rssi: -70, timestamp: 0, identity: unknown)
        await service.observe(sample)
        await service.observe(sample)
        XCTAssertEqual(client.callCount(byBeaconPath), 2, "no cooldown after a failure: the next sample asks again")
        // The backend rethrows the original failure, so the service has nothing to report: no `notFound`, no cooldown.
        do {
            _ = try await backend(client: client, store: try makeStore(beacons: storedBeacons())).store(for: unknown)
            XCTFail("an offline miss must not look like a 404")
        } catch {
            XCTAssertEqual(error as? APIError, .offline)
        }
    }

    func testDetectionUUIDsFallBackToStoredPackages() async throws {
        let client = FakeAPIClient()
        client.respond(identitiesPath, with: .failure(.transport(.timedOut)))
        let sut = backend(client: client, store: try makeStore(beacons: storedBeacons()))
        let uuids = try await sut.detectionUUIDs()
        XCTAssertEqual(uuids, [beaconUUID])
    }

    func testOnlineDetectionUUIDsTakePrecedence() async throws {
        let client = FakeAPIClient()
        let other = "fedcba9876543210fedcba9876543210"
        client.respond(identitiesPath, with: .success(Data("{\"uuids\":[\"\(other)\"]}".utf8)))
        let sut = backend(client: client, store: try makeStore(beacons: storedBeacons()))
        let uuids = try await sut.detectionUUIDs()
        XCTAssertFalse(uuids.contains(beaconUUID))
    }
}
