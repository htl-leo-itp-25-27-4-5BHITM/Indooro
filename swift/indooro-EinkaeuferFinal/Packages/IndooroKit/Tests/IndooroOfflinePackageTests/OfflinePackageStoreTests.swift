import XCTest
@testable import IndooroOfflinePackage

final class OfflinePackageStoreTests: XCTestCase {
    private var root: URL!
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() { root = Fixture.tempRoot() }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func store(max: Int = 5) -> OfflinePackageStore { OfflinePackageStore(root: root, maxStores: max) }

    private func save(_ store: OfflinePackageStore, _ id: UUID, _ package: Fixture.Package = Fixture.package(), at date: Date? = nil) throws {
        let manifest = Fixture.json(Fixture.manifestObject(layout: package.layout, beacons: package.beacons,
                                                           catalogue: package.catalogue, storeID: id))
        try store.replaceSet(storeID: id, manifest: manifest,
                             parts: [.layout: package.layout, .beacons: package.beacons, .catalogue: package.catalogue],
                             confirmedAt: date ?? t0)
    }

    private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))! }

    func testSaveAndLoadVerified() throws {
        let s = store()
        let package = Fixture.package()
        try save(s, Fixture.storeID, package)
        let loaded = try XCTUnwrap(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertEqual(loaded.layout, package.layout)
        XCTAssertEqual(loaded.beacons, package.beacons)
        XCTAssertEqual(loaded.catalogue, package.catalogue)
        XCTAssertEqual(loaded.manifest.packageVersion, package.packageVersion)
        XCTAssertEqual(loaded.confirmedAt, t0)
        XCTAssertTrue(s.isComplete(storeID: Fixture.storeID))
        XCTAssertEqual(s.loadManifest(storeID: Fixture.storeID)?.packageVersion, package.packageVersion)
        let dir = s.directory(for: Fixture.storeID)
        XCTAssertEqual(dir.lastPathComponent, Fixture.storeID.uuidString.lowercased())
        XCTAssertEqual(Set(Fixture.snapshot(dir).keys), ["/manifest.json", "/layout.json", "/beacons.json", "/catalogue.json", "/meta.json"])
    }

    func testReplaceSwapsTheWholeSet() throws {
        let s = store()
        try save(s, Fixture.storeID, Fixture.package(marker: "old"))
        let newer = Fixture.package(marker: "new")
        try save(s, Fixture.storeID, newer, at: t0.addingTimeInterval(60))
        let loaded = try XCTUnwrap(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertEqual(loaded.layout, newer.layout)
        XCTAssertEqual(loaded.confirmedAt, t0.addingTimeInterval(60))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).count, 1, "no staging or old directory left")
    }

    func testReplaceRejectsInconsistentInput() throws {
        let s = store()
        let package = Fixture.package()
        XCTAssertThrowsError(try s.replaceSet(storeID: Fixture.storeID, manifest: package.manifest,
                                              parts: [.layout: package.layout, .beacons: package.beacons], confirmedAt: t0))
        XCTAssertThrowsError(try s.replaceSet(storeID: Fixture.storeID, manifest: package.manifest,
                                              parts: [.layout: package.layout, .beacons: package.beacons, .catalogue: Data("x".utf8)], confirmedAt: t0))
        XCTAssertNil(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertTrue((try? FileManager.default.contentsOfDirectory(atPath: root.path))?.isEmpty ?? true, "nothing left behind")
    }

    func testInterruptedStagingIsCleanedAndOldSetUsed() throws {
        let s = store()
        let package = Fixture.package(marker: "old")
        try save(s, Fixture.storeID, package)
        let staging = root.appendingPathComponent("\(Fixture.storeID.uuidString.lowercased()).staging-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try Data("partial".utf8).write(to: staging.appendingPathComponent("layout.json"))
        let leftoverOld = root.appendingPathComponent("\(Fixture.storeID.uuidString.lowercased()).old-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: leftoverOld, withIntermediateDirectories: true)

        s.cleanUp()

        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: leftoverOld.path))
        XCTAssertEqual(s.loadVerified(storeID: Fixture.storeID)?.layout, package.layout)
        XCTAssertEqual(s.storedStoreIDs(), [Fixture.storeID], "staging directories are not stores")
    }

    func testCrashBetweenTheTwoRenamesRestoresTheOldSet() throws {
        let s = store()
        let package = Fixture.package(marker: "old")
        try save(s, Fixture.storeID, package)
        let target = s.directory(for: Fixture.storeID)
        let aside = root.appendingPathComponent("\(target.lastPathComponent).old-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: target, to: aside)
        s.cleanUp()
        XCTAssertEqual(s.loadVerified(storeID: Fixture.storeID)?.layout, package.layout)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path).count, 1)
    }

    func testCrashBetweenTheTwoRenamesWithCompleteStagingRestoresTheOldSetAndDropsStaging() throws {
        let s = store()
        let old = Fixture.package(marker: "old")
        let new = Fixture.package(marker: "new")
        try save(s, Fixture.storeID, old)
        let target = s.directory(for: Fixture.storeID)
        let id = Fixture.storeID.uuidString.lowercased()
        let aside = root.appendingPathComponent("\(id).old-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: target, to: aside)
        let staging = root.appendingPathComponent("\(id).staging-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        for part in OfflinePart.allCases { try new.data(part).write(to: staging.appendingPathComponent(part.fileName)) }
        try new.manifest.write(to: staging.appendingPathComponent("manifest.json"))
        s.cleanUp()
        XCTAssertEqual(s.loadVerified(storeID: Fixture.storeID)?.layout, old.layout)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [id])
    }

    func testCorruptFileDiscardsTheSet() throws {
        let s = store()
        try save(s, Fixture.storeID)
        let file = s.directory(for: Fixture.storeID).appendingPathComponent("catalogue.json")
        try Data("{\"tampered\":true}".utf8).write(to: file)
        XCTAssertNil(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: s.directory(for: Fixture.storeID).path), "set deleted")
        XCTAssertTrue(s.storedStoreIDs().isEmpty)
    }

    func testMissingFileDiscardsTheSet() throws {
        let s = store()
        try save(s, Fixture.storeID)
        try FileManager.default.removeItem(at: s.directory(for: Fixture.storeID).appendingPathComponent("beacons.json"))
        XCTAssertFalse(s.isComplete(storeID: Fixture.storeID))
        XCTAssertNil(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertTrue(s.storedStoreIDs().isEmpty)
    }

    func testMissingMetaGivesUnknownTime() throws {
        let s = store()
        try save(s, Fixture.storeID)
        try FileManager.default.removeItem(at: s.directory(for: Fixture.storeID).appendingPathComponent("meta.json"))
        let loaded = try XCTUnwrap(s.loadVerified(storeID: Fixture.storeID), "meta.json is client data, not part of the verified set")
        XCTAssertNil(loaded.confirmedAt)
    }

    func testTouchConfirmedUpdatesOnlyTheTime() throws {
        let s = store()
        let package = Fixture.package()
        try save(s, Fixture.storeID, package)
        try s.touchConfirmed(storeID: Fixture.storeID, at: t0.addingTimeInterval(500))
        let loaded = try XCTUnwrap(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertEqual(loaded.confirmedAt, t0.addingTimeInterval(500))
        XCTAssertEqual(loaded.catalogue, package.catalogue)
    }

    func testEvictionOfTheOldestOfSix() throws {
        let s = store()
        for n in 1...5 { try save(s, id(n), at: t0.addingTimeInterval(Double(n) * 10)) }
        XCTAssertEqual(s.storedStoreIDs().count, 5)
        try save(s, id(6), at: t0.addingTimeInterval(60))
        XCTAssertEqual(Set(s.storedStoreIDs()), Set((2...6).map(id)))
    }

    func testTheStoreBeingReplacedIsNeverEvicted() throws {
        let s = store(max: 2)
        try save(s, id(1), at: t0)
        try save(s, id(2), at: t0.addingTimeInterval(100))
        try save(s, id(3), at: t0.addingTimeInterval(200))
        XCTAssertEqual(Set(s.storedStoreIDs()), [id(2), id(3)])
        // id(2) is now the oldest; replacing it with an even older time must keep it and evict nobody else needlessly.
        try save(s, id(2), at: t0.addingTimeInterval(1))
        XCTAssertEqual(Set(s.storedStoreIDs()), [id(2), id(3)])
    }

    func testBackupExclusionOnRoot() throws {
        let s = store()
        try save(s, Fixture.storeID)
        #if os(Linux)
        throw XCTSkip("isExcludedFromBackup is not supported on Linux")
        #else
        let values = try root.resourceValues(forKeys: [.isExcludedFromBackupKey])
        XCTAssertEqual(values.isExcludedFromBackup, true)
        #endif
    }

    func testUnknownStoreIsAbsent() {
        let s = store()
        XCTAssertNil(s.loadVerified(storeID: Fixture.storeID))
        XCTAssertNil(s.loadManifest(storeID: Fixture.storeID))
        XCTAssertFalse(s.isComplete(storeID: Fixture.storeID))
        XCTAssertTrue(s.storedStoreIDs().isEmpty)
    }
}
