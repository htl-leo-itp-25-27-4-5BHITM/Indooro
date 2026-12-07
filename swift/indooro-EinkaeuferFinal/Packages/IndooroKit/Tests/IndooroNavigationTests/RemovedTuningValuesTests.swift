import XCTest
@testable import IndooroNavigation

/// fix-positioning-pipeline-defects, requirement "Positioning pipeline parameters have documented defaults",
/// scenario "Removed tuning values are gone": no removed tuning value exists in `StabilizedNavigationConfig`.
final class RemovedTuningValuesTests: XCTestCase {
    private func labels(of value: Any, into result: inout [String]) {
        for child in Mirror(reflecting: value).children {
            guard let label = child.label else { continue }
            result.append(label)
            labels(of: child.value, into: &result)
        }
    }

    func testNoRemovedTuningValueExistsInTheConfig() {
        var found: [String] = []
        labels(of: StabilizedNavigationConfig.default, into: &found)
        // Sanity: the walk reaches nested groups and current values, so an empty forbidden match is not vacuous.
        for expected in ["beacon", "updateIntervalSeconds", "turnPenaltyMeters", "recoverThreshold", "twoOptMaxPasses", "jumpMargin"] {
            XCTAssertTrue(found.contains(expected), "walk did not reach \(expected)")
        }
        // Display update interval and smoothing, iBeacon accuracy blend, accuracy jump clamp, map-matcher weight,
        // prediction, reroute cooldown, minimum reroute movement, route replacement relevance.
        let removed = ["displayupdate", "displayinterval", "displaysmoothing", "displayalpha", "blend", "jumpclamp",
                       "accuracyclamp", "mapmatcher", "matcherweight", "predict", "cooldown", "reroutemovement",
                       "replacement", "relevance"].map { $0.lowercased() }
        let hits = found.filter { label in removed.contains { label.lowercased().contains($0) } }
        XCTAssertEqual(hits, [], "removed tuning values are back in StabilizedNavigationConfig")
    }
}
