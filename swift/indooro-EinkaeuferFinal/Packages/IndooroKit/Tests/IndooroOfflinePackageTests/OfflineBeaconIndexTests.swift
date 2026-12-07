import XCTest
import IndooroModels
import IndooroPropertyKit
@testable import IndooroOfflinePackage

final class OfflineBeaconIndexTests: XCTestCase {
    private typealias F = DetectionFixture
    private let now = F.epoch.addingTimeInterval(40 * F.day)

    private func makeStore() -> OfflinePackageStore {
        let root = Fixture.tempRoot()
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return OfflinePackageStore(root: root)
    }

    private func key(_ uuid: UUID, _ major: UInt16, _ minor: UInt16) -> OfflineBeaconKey {
        OfflineBeaconKey(uuid: uuid, major: major, minor: minor)
    }

    private func age(_ days: Double) -> Date { now.addingTimeInterval(-days * F.day) }

    private func matchStore(_ resolution: OfflineBeaconResolution, file: StaticString = #filePath, line: UInt = #line) -> UUID? {
        guard case .match(let match) = resolution else { return nil }
        return match.store.id
    }

    // MARK: Rules of the server

    func testExactBeaconOfStoredStore() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        guard case .match(let match) = index.resolve(key(F.uuidA, 1, 2), now: now) else { return XCTFail("no match") }
        XCTAssertEqual(match.store.id, F.storeA)
        XCTAssertEqual(match.store.name, "Markt")
        XCTAssertEqual(match.beaconCode, "B-01")
        XCTAssertEqual(match.identityKey, "0123456789abcdef0123456789abcdef:1:2")
        XCTAssertEqual(match.confirmedAt, age(2))
        let response = match.response
        XCTAssertEqual(response.store.id, F.storeA)
        XCTAssertEqual(response.matchedBeacon.beaconId, OfflineStoreMatch.unknownBeaconId)
        XCTAssertEqual(response.matchedBeacon.identityKey, match.identityKey)
    }

    func testOtherMinorIsNotMatchedThroughTheUUID() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 3), now: now), .notFound)
        XCTAssertEqual(index.resolve(key(F.uuidB, 1, 2), now: now), .notFound)
    }

    func testUUIDOnlyAnswersOnlyWhenNoExactEntryExists() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("U-ONLY", F.uuidA, nil, nil)], confirmedAt: age(2))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(10))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeB, "exact wins although A is newer")
        guard case .match(let match) = index.resolve(key(F.uuidA, 9, 9), now: now) else { return XCTFail("no match") }
        XCTAssertEqual(match.store.id, F.storeA)
        XCTAssertEqual(match.identityKey, "0123456789abcdef0123456789abcdef", "UUID-only key has no major and minor")
        XCTAssertEqual(match.beaconCode, "U-ONLY")
    }

    func testNewerPackageWinsWhenTwoContainTheBeacon() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(20))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(5))
        // Design D4 text: "confirmed on day 20" and "day 5" are days of the clock, the later one wins.
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeB)
    }

    func testEqualConfirmedTimeGivesNoAnswer() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(5))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(5))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: now), .ambiguous)
    }

    func testStaleAndUndatedPackagesAreNotUsed() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(31))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: nil)
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: now), .notFound)
        XCTAssertEqual(index.detectionUUIDs(now: now), [])
    }

    func testExactlyMaximumAgeIsStillUsable() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(30))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeA)
    }

    func testAgeIsCheckedAtResolveTime() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: F.epoch)
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: F.epoch.addingTimeInterval(29 * F.day))), F.storeA)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: F.epoch.addingTimeInterval(31 * F.day)), .notFound)
    }

    func testFutureConfirmedTimeCountsAsAgeZero() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: now.addingTimeInterval(3 * F.day))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeA)
    }

    func testStaleCandidateDoesNotBlockAnOlderUsableOne() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(31))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(25))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeB)
    }

    // MARK: Damaged and incomplete sets

    func testDamagedBeaconsPartLeavesOtherSetsUsable() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-02", F.uuidB, 3, 4)], confirmedAt: age(2))
        try Data("{\"storeId\":\"x\",\"beacons\":[]}".utf8).write(to: store.directory(for: F.storeA).appendingPathComponent("beacons.json"))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: now), .notFound)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidB, 3, 4), now: now)), F.storeB)
    }

    func testSetWithoutSummaryIsSkippedAndCounted() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2), summary: false)
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-02", F.uuidB, 3, 4)], confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.skippedWithoutSummary, 1)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: now), .notFound)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidB, 3, 4), now: now)), F.storeB)
        XCTAssertEqual(index.detectionUUIDs(now: now), [F.uuidB])
    }

    func testSidecarOfAnotherStoreMeansNoDetectionFromThatPackage() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2), summary: false)
        try JSONEncoder().encode(F.summary(F.storeB)).write(to: store.directory(for: F.storeA).appendingPathComponent("store.json"))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.skippedWithoutSummary, 1)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: now), .notFound)
    }

    func testBeaconsPartOfAnotherStoreIsNotUsed() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2))
        // A verified set whose beacons part names store B inside the directory of store A.
        let foreign = F.beaconsPart(storeID: F.storeB, [F.entry("B-01", F.uuidB, 1, 2)])
        let manifest = Fixture.json(Fixture.manifestObject(layout: Fixture.layoutPart(), beacons: foreign,
                                                           catalogue: Fixture.cataloguePart(), storeID: F.storeA))
        try store.replaceSet(storeID: F.storeA, manifest: manifest,
                             parts: [.layout: Fixture.layoutPart(), .beacons: foreign, .catalogue: Fixture.cataloguePart()], confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.resolve(key(F.uuidB, 1, 2), now: now), .notFound)
    }

    func testBadEntriesAreSkipped() throws {
        let store = makeStore()
        let entries = [
            F.Entry(code: "BAD-UUID", uuid: "not-a-uuid", major: 1, minor: 2),
            F.Entry(code: "BIG-MAJOR", uuid: F.hex32(F.uuidA), major: 70_000, minor: 2),
            F.Entry(code: "NEG-MINOR", uuid: F.hex32(F.uuidA), major: 1, minor: -1),
            F.Entry(code: "ONLY-MAJOR", uuid: F.hex32(F.uuidA), major: 5, minor: nil),
            F.Entry(code: "ONLY-MINOR", uuid: F.hex32(F.uuidA), major: nil, minor: 6),
            F.entry("GOOD", F.uuidA, 1, 2),
        ]
        try F.install(store, storeID: F.storeA, entries: entries, confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.entryCount, 1)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeA)
        XCTAssertEqual(index.resolve(key(F.uuidA, 5, 6), now: now), .notFound)
        XCTAssertEqual(index.resolve(key(F.uuidA, 5, 2), now: now), .notFound)
    }

    func testMalformedEntryDoesNotDropItsNeighbours() throws {
        let store = makeStore()
        let raw = Fixture.json(["storeId": F.storeA.uuidString.lowercased(), "beacons": [
            ["beaconCode": 7, "uuid": F.hex32(F.uuidA), "major": 1, "minor": 1] as [String: Any],
            ["beaconCode": "OK", "uuid": F.hex32(F.uuidA), "major": 1, "minor": 2] as [String: Any],
        ]] as [String: Any])
        let manifest = Fixture.json(Fixture.manifestObject(layout: Fixture.layoutPart(), beacons: raw,
                                                           catalogue: Fixture.cataloguePart(), storeID: F.storeA))
        try store.replaceSet(storeID: F.storeA, manifest: manifest,
                             parts: [.layout: Fixture.layoutPart(), .beacons: raw, .catalogue: Fixture.cataloguePart()], confirmedAt: age(2))
        try store.saveStoreSummary(F.summary(F.storeA), storeID: F.storeA)
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeA)
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 1), now: now), .notFound)
    }

    func testUppercaseAndHyphenatedUUIDSpellingsAreNormalised() throws {
        let store = makeStore()
        let entry = F.Entry(code: "B-01", uuid: F.uuidA.uuidString, major: 1, minor: 2)
        try F.install(store, storeID: F.storeA, entries: [entry], confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        guard case .match(let match) = index.resolve(key(F.uuidA, 1, 2), now: now) else { return XCTFail("no match") }
        XCTAssertEqual(match.identityKey, "0123456789abcdef0123456789abcdef:1:2")
    }

    func testIdentityKeyTextOfBoundaryValues() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("MAX", F.uuidB, 65_535, 0)], confirmedAt: age(2))
        let index = OfflineBeaconIndex.build(store: store)
        guard case .match(let match) = index.resolve(key(F.uuidB, 65_535, 0), now: now) else { return XCTFail("no match") }
        XCTAssertEqual(match.identityKey, "fedcba9876543210fedcba9876543210:65535:0")
    }

    func testBuildReadsNoCataloguePart() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2)], confirmedAt: age(2))
        try Data("damaged catalogue".utf8).write(to: store.directory(for: F.storeA).appendingPathComponent("catalogue.json"))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(matchStore(index.resolve(key(F.uuidA, 1, 2), now: now)), F.storeA, "catalogue is not read by the index")
    }

    func testEmptyStoreGivesEmptyIndex() {
        let index = OfflineBeaconIndex.build(store: makeStore())
        XCTAssertEqual(index.resolve(key(F.uuidA, 1, 2), now: now), .notFound)
        XCTAssertEqual(index.detectionUUIDs(now: now), [])
        XCTAssertEqual(index.skippedWithoutSummary, 0)
    }

    // MARK: Detection UUIDs

    func testDetectionUUIDsOfUsablePackages() throws {
        let store = makeStore()
        try F.install(store, storeID: F.storeA, entries: [F.entry("B-01", F.uuidA, 1, 2), F.entry("B-02", F.uuidA, 1, 3)], confirmedAt: age(2))
        try F.install(store, storeID: F.storeB, entries: [F.entry("B-03", F.uuidB, nil, nil)], confirmedAt: age(2))
        try F.install(store, storeID: F.storeC, entries: [F.entry("OLD", UUID(), 1, 1)], confirmedAt: age(45))
        let index = OfflineBeaconIndex.build(store: store)
        XCTAssertEqual(index.detectionUUIDs(now: now), [F.uuidA, F.uuidB])
    }

    // MARK: Property

    private func randomPackages(_ rng: inout SplitMix64) -> [OfflineIndexedPackage] {
        let uuids = [F.uuidA, F.uuidB]
        let stores = [F.storeA, F.storeB, F.storeC]
        let times: [Date?] = [nil, now, age(1), age(5), age(5), age(29), age(31), now.addingTimeInterval(F.day)]
        return (0..<rng.nextInt(in: 0...3)).map { index in
            let entries: [OfflineIndexedEntry] = (0..<rng.nextInt(in: 0...4)).map { n in
                let uuidOnly = rng.nextInt(in: 0...3) == 0
                return OfflineIndexedEntry(beaconCode: "B\(index)-\(n)", uuid: rng.element(of: uuids),
                                           major: uuidOnly ? nil : UInt16(rng.nextInt(in: 1...2)),
                                           minor: uuidOnly ? nil : UInt16(rng.nextInt(in: 1...2)))
            }
            return OfflineIndexedPackage(summary: F.summary(stores[index]), confirmedAt: rng.element(of: times), entries: entries)
        }
    }

    func testPropertyResultNamesOnlyStoresThatHoldTheBeaconAndIgnoresOrder() {
        let failure = forAll("offline index", iterations: 300) { rng, _ in
            let packages = randomPackages(&rng)
            let query = key(rng.element(of: [F.uuidA, F.uuidB]), UInt16(rng.nextInt(in: 1...3)), UInt16(rng.nextInt(in: 1...3)))
            let index = OfflineBeaconIndex(packages: packages)
            let result = index.resolve(query, now: now)
            let shuffled = OfflineBeaconIndex(packages: rng.shuffle(packages)).resolve(query, now: now)
            if result != shuffled { return "order changes the result: \(result) vs \(shuffled)" }
            if case .match(let match) = result {
                guard let package = packages.first(where: { $0.summary.id == match.store.id }) else { return "unknown store" }
                let holds = package.entries.contains {
                    $0.uuid == query.uuid && (($0.major == nil && $0.minor == nil) || ($0.major == query.major && $0.minor == query.minor))
                }
                if !holds { return "store \(match.store.id) has no such beacon" }
                guard let confirmed = package.confirmedAt else { return "undated package used" }
                if now.timeIntervalSince(confirmed) > 30 * F.day { return "stale package used" }
            }
            return nil
        }
        XCTAssertNil(failure.map(String.init(describing:)))
    }
}
