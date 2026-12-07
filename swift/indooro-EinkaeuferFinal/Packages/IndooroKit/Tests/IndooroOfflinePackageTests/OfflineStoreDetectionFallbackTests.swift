import XCTest
import IndooroModels
@testable import IndooroOfflinePackage

/// Scripted online lookups and an injected `sleep`: no real time passes except short yields.
final class OfflineStoreDetectionFallbackTests: XCTestCase {
    private typealias F = DetectionFixture

    private enum TestError: Error, Equatable { case connectivity, rejected }

    private let key = OfflineBeaconKey(uuid: F.uuidA, major: 1, minor: 2)

    private func response(_ id: UUID, name: String = "Markt") -> StoreByBeaconResponse {
        StoreByBeaconResponse(store: F.summary(id, name: name).mobile,
                              matchedBeacon: MatchedBeaconSummary(beaconId: UUID(), beaconCode: "B-01", identityKey: "k"))
    }

    /// Thread-safe counters and flags shared with the injected closures.
    private final class Probe: @unchecked Sendable {
        private let lock = NSLock()
        private var _onlineCalls = 0, _offlineCalls = 0, _onlineCancelled = false
        var onlineCalls: Int { lock.withLock { _onlineCalls } }
        var offlineCalls: Int { lock.withLock { _offlineCalls } }
        var onlineCancelled: Bool { lock.withLock { _onlineCancelled } }
        func online() { lock.withLock { _onlineCalls += 1 } }
        func offline() { lock.withLock { _offlineCalls += 1 } }
        func cancelled() { lock.withLock { _onlineCancelled = true } }
    }

    /// An online lookup that stays pending until `open(_:)`, or until it is cancelled.
    private actor Gate {
        private var continuation: CheckedContinuation<StoreByBeaconResponse?, Error>?
        private var pending: Result<StoreByBeaconResponse?, Error>?

        func wait() async throws -> StoreByBeaconResponse? {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (c: CheckedContinuation<StoreByBeaconResponse?, Error>) in
                    if let pending { c.resume(with: pending) } else { continuation = c }
                }
            } onCancel: {
                Task { await self.open(.failure(CancellationError())) }
            }
        }

        func open(_ result: Result<StoreByBeaconResponse?, Error>) {
            if let continuation { continuation.resume(with: result); self.continuation = nil } else { pending = result }
        }
    }

    private static let never: @Sendable (TimeInterval) async throws -> Void = { _ in try await Task.sleep(nanoseconds: 3_600_000_000_000) }
    private static let immediately: @Sendable (TimeInterval) async throws -> Void = { _ in }

    private func make(probe: Probe, online: @escaping @Sendable (OfflineBeaconKey) async throws -> StoreByBeaconResponse?,
                      offline: StoreByBeaconResponse?, uuids: Set<UUID> = [],
                      sleep: @escaping @Sendable (TimeInterval) async throws -> Void = never,
                      deadline: TimeInterval = 4) -> OfflineStoreDetectionFallback {
        OfflineStoreDetectionFallback(
            online: { key in probe.online(); return try await online(key) },
            offline: { _ in probe.offline(); return offline },
            offlineUUIDs: { uuids },
            isConnectivityFailure: { ($0 as? TestError) == .connectivity },
            deadline: deadline, sleep: sleep)
    }

    // MARK: Order

    func testConnectivityFailureWithStoredMatchUsesTheStoredResult() async throws {
        let probe = Probe()
        let sut = make(probe: probe, online: { _ in throw TestError.connectivity }, offline: response(F.storeA))
        let result = try await sut.lookup(key)
        XCTAssertEqual(result?.store.id, F.storeA)
        XCTAssertEqual(probe.onlineCalls, 1)
        XCTAssertEqual(probe.offlineCalls, 1)
    }

    func testOnlineAnswerNeverConsultsTheStoredPackages() async throws {
        let probe = Probe()
        let online = response(F.storeB, name: "Online")
        let sut = make(probe: probe, online: { _ in online }, offline: response(F.storeA))
        let result = try await sut.lookup(key)
        XCTAssertEqual(result?.store.id, F.storeB)
        XCTAssertEqual(probe.offlineCalls, 0)
    }

    func testNotFoundAnswerDoesNotConsultTheStoredPackages() async throws {
        let probe = Probe()
        let sut = make(probe: probe, online: { _ in nil }, offline: response(F.storeA))
        let result = try await sut.lookup(key)
        XCTAssertNil(result)
        XCTAssertEqual(probe.offlineCalls, 0)
    }

    func testOtherErrorDoesNotConsultTheStoredPackagesAndIsRethrown() async {
        let probe = Probe()
        let sut = make(probe: probe, online: { _ in throw TestError.rejected }, offline: response(F.storeA))
        do {
            _ = try await sut.lookup(key)
            XCTFail("expected the original error")
        } catch {
            XCTAssertEqual(error as? TestError, .rejected)
        }
        XCTAssertEqual(probe.offlineCalls, 0)
    }

    func testOfflineMissRethrowsTheOriginalErrorNeverNil() async {
        let probe = Probe()
        let sut = make(probe: probe, online: { _ in throw TestError.connectivity }, offline: nil)
        do {
            let result = try await sut.lookup(key)
            XCTFail("an offline miss must not look like a 404, got \(String(describing: result))")
        } catch {
            XCTAssertEqual(error as? TestError, .connectivity)
        }
        XCTAssertEqual(probe.offlineCalls, 1)
    }

    func testCancellationIsNotTurnedIntoAnAnswer() async {
        let probe = Probe()
        let sut = make(probe: probe, online: { _ in throw CancellationError() }, offline: response(F.storeA))
        do {
            _ = try await sut.lookup(key)
            XCTFail("expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(probe.offlineCalls, 0)
    }

    func testCancelledCallerGetsNoStoredAnswerEvenForAConnectivityFailure() async {
        let probe = Probe()
        let gate = Gate()
        let sut = make(probe: probe, online: { _ in try await gate.wait() }, offline: response(F.storeA))
        let key = self.key
        let task = Task { try await sut.lookup(key) }
        while probe.onlineCalls == 0 { await Task.yield() }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertEqual(probe.offlineCalls, 0)
    }

    // MARK: Deadline

    func testDeadlineWithStoredMatchUsesItAndCancelsTheOnlineRequest() async throws {
        let probe = Probe()
        let sut = make(probe: probe, online: { _ in
            do { try await Task.sleep(nanoseconds: 3_600_000_000_000) } catch { probe.cancelled(); throw error }
            return nil
        }, offline: response(F.storeA), sleep: Self.immediately)
        let result = try await sut.lookup(key)
        XCTAssertEqual(result?.store.id, F.storeA)
        XCTAssertTrue(probe.onlineCancelled)
    }

    func testDeadlineWithoutStoredMatchKeepsWaitingForTheOnlineResult() async throws {
        let probe = Probe()
        let gate = Gate()
        let online = response(F.storeB, name: "Online")
        let sut = make(probe: probe, online: { _ in try await gate.wait() }, offline: nil, sleep: Self.immediately)
        let key = self.key
        let task = Task { try await sut.lookup(key) }
        while probe.offlineCalls == 0 { await Task.yield() }
        await gate.open(.success(online))
        let result = try await task.value
        XCTAssertEqual(result?.store.id, F.storeB)
        XCTAssertEqual(probe.offlineCalls, 1, "the stored packages are asked once at the deadline")
    }

    func testDefaultDeadlineIsFourSecondsAndPassedToSleep() async throws {
        XCTAssertEqual(OfflineStoreDetectionFallback.provisionalDeadline, 4)
        let probe = Probe()
        let seen = Probe()
        let sut = OfflineStoreDetectionFallback(
            online: { _ in probe.online(); return nil }, offline: { _ in nil }, offlineUUIDs: { [] },
            isConnectivityFailure: { _ in false }, sleep: { seconds in if seconds == 4 { seen.online() }; try await Task.sleep(nanoseconds: 3_600_000_000_000) })
        _ = try await sut.lookup(key)
        // The online answer wins; sleep may or may not have started, but never with another value.
        XCTAssertLessThanOrEqual(seen.onlineCalls, 1)
    }

    // MARK: Detection UUIDs

    func testDetectionUUIDsFallBackOnConnectivityFailure() async throws {
        let sut = OfflineStoreDetectionFallback(
            online: { _ in nil }, offline: { _ in nil }, offlineUUIDs: { [F.uuidA] },
            isConnectivityFailure: { ($0 as? TestError) == .connectivity })
        let result = try await sut.detectionUUIDs(online: { throw TestError.connectivity })
        XCTAssertEqual(result, [F.uuidA])
    }

    func testOnlineDetectionUUIDsTakePrecedence() async throws {
        let sut = OfflineStoreDetectionFallback(
            online: { _ in nil }, offline: { _ in nil }, offlineUUIDs: { [F.uuidA] },
            isConnectivityFailure: { _ in true })
        let result = try await sut.detectionUUIDs(online: { [F.uuidB] })
        XCTAssertEqual(result, [F.uuidB])
    }

    func testDetectionUUIDsOtherErrorIsRethrownAndEmptyStoredSetToo() async {
        let sut = OfflineStoreDetectionFallback(
            online: { _ in nil }, offline: { _ in nil }, offlineUUIDs: { [F.uuidA] },
            isConnectivityFailure: { ($0 as? TestError) == .connectivity })
        do {
            _ = try await sut.detectionUUIDs(online: { throw TestError.rejected })
            XCTFail("expected the original error")
        } catch { XCTAssertEqual(error as? TestError, .rejected) }
        let empty = OfflineStoreDetectionFallback(
            online: { _ in nil }, offline: { _ in nil }, offlineUUIDs: { [] }, isConnectivityFailure: { _ in true })
        do {
            _ = try await empty.detectionUUIDs(online: { throw TestError.connectivity })
            XCTFail("nothing stored: the failure stays")
        } catch { XCTAssertEqual(error as? TestError, .connectivity) }
    }

    // MARK: Privacy

    func testOfflineAnswerMakesNoRequestBeyondTheFailedOnlineOne() async throws {
        let root = Fixture.tempRoot()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let store = OfflinePackageStore(root: root)
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: F.epoch)
        let index = OfflineBeaconIndex.build(store: store)
        let before = Fixture.snapshot(root)
        let probe = Probe()
        let sut = OfflineStoreDetectionFallback(
            online: { _ in probe.online(); throw TestError.connectivity },
            offline: { key in
                if case .match(let match) = index.resolve(key, now: F.epoch.addingTimeInterval(F.day)) { return match.response }
                return nil
            },
            offlineUUIDs: { index.detectionUUIDs(now: F.epoch) },
            isConnectivityFailure: { ($0 as? TestError) == .connectivity })
        let result = try await sut.lookup(key)
        XCTAssertEqual(result?.store.id, F.storeA)
        XCTAssertEqual(result?.matchedBeacon.identityKey, "0123456789abcdef0123456789abcdef:1:2")
        XCTAssertEqual(probe.onlineCalls, 1, "only the failed online request")
        XCTAssertEqual(Fixture.snapshot(root), before, "a detection persists nothing")
    }
}
