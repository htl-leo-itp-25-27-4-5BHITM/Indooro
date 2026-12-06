import Foundation
import IndooroNavigation
import XCTest
@testable import IndooroReplay

/// fix-positioning-pipeline-defects task 6.3: A/B of the distance filter on the committed SYNTHETIC testraum fixture.
/// Prints `FILTERAB` lines (simulated data, regression values, not field accuracy).
final class FilterKindComparisonTests: XCTestCase {
    func testPrintFilterAB() throws {
        let text = try ReplayFixtures.recordingText()
        var rows: [(String, BeaconFilterKind, Double?)] = [("kalman", .kalman, nil)]
        for tau in [0.5, 1.0, 2.0, 3.0] { rows.append(("tau=\(tau)", .timeConstant, tau)) }
        for (label, kind, tau) in rows {
            let options = ReplayComparisonOptions(filterKind: kind, distanceFilterTimeConstantSeconds: tau)
            let result = try ComparisonRunner.run(text: text, options: options)
            print("FILTERAB \(label) \(result)")
        }
    }
}

enum ComparisonRunner {
    static func run(text: String, options: ReplayComparisonOptions) throws -> String {
        let result = try ReplayComparison.run(
            recordingJSONL: text,
            layoutJSON: ReplayFixtures.layoutData(),
            recordingName: ReplayFixtures.recordingName,
            strategies: [.trilateration],
            options: options
        )
        let json = try JSONSerialization.jsonObject(with: result.json()) as? [String: Any]
        let summary = (json?["summary"] as? [String: [String: Any]])?["trilateration"] ?? [:]
        let keys = ["median", "p90", "p95", "within2", "within3", "outageRate", "jumpRate"]
        return keys.map { "\($0)=\(summary[$0] ?? "-")" }.joined(separator: " ")
    }
}
