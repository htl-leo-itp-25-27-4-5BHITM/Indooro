import IndooroNavigation
import XCTest
@testable import IndooroReplay

/// `--map-matching on|off` of `indooro-replay` (library level). Synthetic fixture, NOT a measurement.
final class ReplayMapMatchingOptionTests: XCTestCase {
    private func run(_ mapMatching: Bool) throws -> ReplayComparisonResult {
        try ReplayComparison.run(
            recordingJSONL: ReplayFixtures.recordingText(),
            layoutJSON: ReplayFixtures.layoutData(),
            recordingName: ReplayFixtures.recordingName,
            options: ReplayComparisonOptions(mapMatching: mapMatching)
        )
    }

    func testOffByDefaultAddsNothingToTheSummary() throws {
        let summary = try run(false).summaryText()
        XCTAssertFalse(summary.contains("Kartenabgleich"))
        let implicit = try ReplayFixtures.run().summaryText()
        XCTAssertEqual(summary, implicit)
    }

    func testOnPrintsTheThreeDiagnosticValues() throws {
        let result = try run(true)
        XCTAssertTrue(result.config.mapMatching.enabled)
        let summary = result.summaryText()
        XCTAssertTrue(summary.contains("projectedShelfCrossings"), summary)
        XCTAssertTrue(summary.contains("mapMatchHeldTicks"))
        XCTAssertTrue(summary.contains("mapMatchRelocations"))
        XCTAssertTrue(result.epochs.contains { $0.estimates[.trilateration]?.mapMatch != nil })
    }
}
