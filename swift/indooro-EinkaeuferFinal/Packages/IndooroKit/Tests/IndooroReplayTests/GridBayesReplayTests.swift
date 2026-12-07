import XCTest
import IndooroNavigation
@testable import IndooroReplay

/// `gridBayes` through the headless replay (SIMULATED recording: `NavigationFixtures/synthetic`, not a measurement).
final class GridBayesReplayTests: XCTestCase {
    func testReplayWithGridBayesIsDeterministicAndFillsTheUncertaintyFields() throws {
        let first = try ReplayFixtures.run(strategies: [.gridBayes])
        let second = try ReplayFixtures.run(strategies: [.gridBayes])
        XCTAssertEqual(try first.json(), try second.json(), "two runs write identical output")
        XCTAssertEqual(first.csv(), second.csv())
        XCTAssertEqual(first.tickCSV(.gridBayes), second.tickCSV(.gridBayes))
        XCTAssertTrue(first.hasEvaluableEpochs)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: first.json()) as? [String: Any])
        let text = String(decoding: try first.json(), as: UTF8.self)
        XCTAssertTrue(text.contains("gridBayes"))
        XCTAssertTrue(text.contains("spreadMeters"))
        XCTAssertFalse(json.isEmpty)
    }

    func testGridBayesAndTrilaterationRunSideBySide() throws {
        let both = try ReplayFixtures.run(strategies: [.trilateration, .gridBayes])
        XCTAssertEqual(both.strategies.map(\.id), [.trilateration, .gridBayes])
        // the trilateration column does not depend on the second strategy
        let alone = try ReplayFixtures.run(strategies: [.trilateration])
        XCTAssertEqual(alone.tickCSV(.trilateration), both.tickCSV(.trilateration))
    }
}
