import XCTest
@testable import IndooroOfflinePackage

final class OfflineStandTextTests: XCTestCase {
    // 6 December 2026, 13:30 UTC
    private let date = Date(timeIntervalSince1970: 1_796_563_800)

    func testKnownTimeInTwoTimeZones() {
        XCTAssertEqual(OfflineStandText.text(confirmedAt: date, timeZone: TimeZone(identifier: "Europe/Vienna")!),
                       "Offline-Paket vom 06.12.2026, 14:30")
        XCTAssertEqual(OfflineStandText.text(confirmedAt: date, timeZone: TimeZone(identifier: "UTC")!),
                       "Offline-Paket vom 06.12.2026, 13:30")
    }

    func testDayChangesWithTheTimeZone() {
        let late = Date(timeIntervalSince1970: 1_796_598_000) // 23:00 UTC on 6 December
        XCTAssertEqual(OfflineStandText.text(confirmedAt: late, timeZone: TimeZone(identifier: "Europe/Vienna")!),
                       "Offline-Paket vom 07.12.2026, 00:00")
    }

    func testUnknownTime() {
        XCTAssertEqual(OfflineStandText.text(confirmedAt: nil, timeZone: .gmt), "Offline-Paket, Stand unbekannt")
    }

    func testTruncatedAddsSecondLine() {
        let lines = OfflineStandText.lines(confirmedAt: date, truncated: true, timeZone: .gmt)
        XCTAssertEqual(lines, ["Offline-Paket vom 06.12.2026, 13:30", "Katalog unvollständig: mehr als 10 000 Produkte."])
        XCTAssertEqual(OfflineStandText.lines(confirmedAt: date, truncated: false, timeZone: .gmt).count, 1)
    }

    func testFixedTexts() {
        XCTAssertEqual(OfflinePackageText.searchFeedback, "Offline-Suche: Ergebnisse können von der Online-Suche abweichen.")
        XCTAssertEqual(OfflinePackageText.catalogueIncomplete, "Katalog unvollständig: mehr als 10 000 Produkte.")
        XCTAssertTrue(OfflinePackageText.withoutPrice(count: 3).contains("3"))
    }
}
