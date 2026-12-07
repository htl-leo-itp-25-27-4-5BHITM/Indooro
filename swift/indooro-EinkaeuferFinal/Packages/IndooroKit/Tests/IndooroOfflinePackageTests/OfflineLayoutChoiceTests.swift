import XCTest
@testable import IndooroOfflinePackage

final class OfflineLayoutChoiceTests: XCTestCase {
    private let today = Date(timeIntervalSince1970: 1_800_000_000)
    private var lastWeek: Date { today.addingTimeInterval(-7 * 86_400) }

    func testPackageNewerThanCache() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: lastWeek, packageConfirmedAt: today, packageValid: true), .package)
    }

    func testCacheNewerThanPackage() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: today, packageConfirmedAt: lastWeek, packageValid: true), .layoutCache)
    }

    func testSameTimePrefersPackage() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: today, packageConfirmedAt: today, packageValid: true), .package)
    }

    func testCorruptPackageFallsBackToCache() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: lastWeek, packageConfirmedAt: today, packageValid: false), .layoutCache)
    }

    func testNothingAvailable() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: nil, packageConfirmedAt: nil, packageValid: false), .none)
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: nil, packageConfirmedAt: today, packageValid: false), .none)
    }

    func testPackageOnly() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: nil, packageConfirmedAt: lastWeek, packageValid: true), .package)
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: nil, packageConfirmedAt: nil, packageValid: true), .package)
    }

    func testUnknownPackageTimeLosesAgainstACache() {
        XCTAssertEqual(OfflineLayoutChoice.choose(cacheSavedAt: lastWeek, packageConfirmedAt: nil, packageValid: true), .layoutCache)
    }
}
