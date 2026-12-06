import XCTest
@testable import IndooroOfflinePackage

final class OfflineScheduleTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let a = UUID(), b = UUID()

    func testFirstSyncIsAllowed() {
        XCTAssertTrue(OfflineSyncSchedule().isAllowed(storeID: a, at: t0))
    }

    func testMinimumIntervalOfFifteenMinutes() {
        var schedule = OfflineSyncSchedule()
        schedule.record(storeID: a, outcome: .upToDate, at: t0)
        XCTAssertFalse(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(899)))
        XCTAssertTrue(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(900)))
    }

    func testFailuresCountAsAttempts() {
        var schedule = OfflineSyncSchedule()
        schedule.record(storeID: a, outcome: .offline, at: t0)
        XCTAssertFalse(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(60)))
        schedule.record(storeID: a, outcome: .failed(.inconsistent), at: t0.addingTimeInterval(900))
        XCTAssertFalse(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(1000)))
    }

    func testIntervalIsPerStore() {
        var schedule = OfflineSyncSchedule()
        schedule.record(storeID: a, outcome: .updated([.catalogue]), at: t0)
        XCTAssertFalse(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(10)))
        XCTAssertTrue(schedule.isAllowed(storeID: b, at: t0.addingTimeInterval(10)))
    }

    func testServerBusyWaitsForRetryAfterAndMinimumInterval() {
        var schedule = OfflineSyncSchedule()
        schedule.record(storeID: a, outcome: .upToDate, at: t0.addingTimeInterval(-1000))
        schedule.record(storeID: a, outcome: .serverBusy(retryAfter: 30), at: t0)
        XCTAssertFalse(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(10)))
        XCTAssertTrue(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(30)), "retry-after passed and the interval since the last check too")

        var recent = OfflineSyncSchedule()
        recent.record(storeID: a, outcome: .upToDate, at: t0.addingTimeInterval(-10))
        recent.record(storeID: a, outcome: .serverBusy(retryAfter: 30), at: t0)
        XCTAssertFalse(recent.isAllowed(storeID: a, at: t0.addingTimeInterval(31)), "minimum interval still running")
        XCTAssertTrue(recent.isAllowed(storeID: a, at: t0.addingTimeInterval(891)))
    }

    func testLongRetryAfterWins() {
        var schedule = OfflineSyncSchedule()
        schedule.record(storeID: a, outcome: .serverBusy(retryAfter: 3600), at: t0)
        XCTAssertFalse(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(1800)))
        XCTAssertTrue(schedule.isAllowed(storeID: a, at: t0.addingTimeInterval(3600)))
    }

    func testForgetResets() {
        var schedule = OfflineSyncSchedule()
        schedule.record(storeID: a, outcome: .upToDate, at: t0)
        schedule.forget(storeID: a)
        XCTAssertTrue(schedule.isAllowed(storeID: a, at: t0))
    }
}
