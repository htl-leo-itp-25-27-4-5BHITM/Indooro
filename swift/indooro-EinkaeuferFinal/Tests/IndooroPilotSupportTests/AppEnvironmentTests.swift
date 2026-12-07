import XCTest
import IndooroNavigation
@testable import IndooroPilotSupport

final class AppEnvironmentTests: XCTestCase {
    func testMissingOrInvalidProfileDefaultsToPilot() {
        XCTAssertEqual(AppEnvironment.parseProfile(nil), .pilot)
        XCTAssertEqual(AppEnvironment.parseProfile("invalid"), .pilot)
    }
    func testFullAndExplicitOverride() {
        XCTAssertEqual(AppEnvironment.parseProfile("full"), .full)
        XCTAssertEqual(AppEnvironment.parseProfile("full", override: ""), .full)
        XCTAssertEqual(AppEnvironment.parseProfile("pilot", override: "full"), .full)
        XCTAssertEqual(AppEnvironment.parseProfile("full", override: "pilot"), .pilot)
        XCTAssertEqual(AppEnvironment.parseProfile("full", override: "invalid"), .pilot)
    }
    func testAPIRejectsCredentialsQueryAndUnexpectedPath() {
        for value in ["https://user:pass@example.org/api", "https://example.org/api?q=x", "https://example.org/other", "garbage"] {
            XCTAssertNil(AppEnvironment.parseAPIURL(value))
        }
        XCTAssertEqual(AppEnvironment.parseAPIURL("https://example.org/api/")?.absoluteString, "https://example.org/api")
    }
    func testPositioningStrategyDefaultsToTrilateration() {
        let resolved = AppEnvironment.resolvePositioningStrategy(infoValue: nil, environment: [:], isDebugBuild: true)
        XCTAssertEqual(resolved.id, .trilateration)
        XCTAssertNil(resolved.warning)
        let empty = AppEnvironment.resolvePositioningStrategy(
            infoValue: "  ", environment: ["INDOORO_POSITIONING_STRATEGY": ""], isDebugBuild: true
        )
        XCTAssertEqual(empty.id, .trilateration)
        XCTAssertNil(empty.warning)
    }
    func testPositioningStrategyEnvironmentOnlyInDebugAndBeforeInfoPlist() {
        let environment = ["INDOORO_POSITIONING_STRATEGY": "trilateration"]
        XCTAssertEqual(
            AppEnvironment.resolvePositioningStrategy(infoValue: "kalman2", environment: environment, isDebugBuild: true).id,
            .trilateration
        )
        // Release ignores the variable: the Info.plist value (unknown here) decides and falls back.
        let release = AppEnvironment.resolvePositioningStrategy(infoValue: "kalman2", environment: environment, isDebugBuild: false)
        XCTAssertEqual(release.id, .trilateration)
        XCTAssertEqual(release.warning, "unknown positioning strategy kalman2, using trilateration")
    }
    func testUnknownPositioningStrategyFallsBackWithOneWarning() {
        let resolved = AppEnvironment.resolvePositioningStrategy(
            infoValue: nil, environment: ["INDOORO_POSITIONING_STRATEGY": "kalman2"], isDebugBuild: true
        )
        XCTAssertEqual(resolved.id, .trilateration)
        XCTAssertEqual(resolved.warning, "unknown positioning strategy kalman2, using trilateration")
    }
    func testReferenceOnlyPositioningStrategyIsRejectedInTheApp() {
        let resolved = AppEnvironment.resolvePositioningStrategy(infoValue: "weightedCentroid", environment: [:], isDebugBuild: false)
        XCTAssertEqual(resolved.id, .trilateration)
        XCTAssertEqual(resolved.warning, "positioning strategy weightedCentroid is reference-only, using trilateration")
    }
    func testSettingsOverrideSelectsGridBayesOnlyInDebugAndEmptyKeepsDefault() {
        let chosen = AppEnvironment.resolvePositioningStrategy(
            infoValue: nil, environment: [:], isDebugBuild: true, override: "gridBayes"
        )
        XCTAssertEqual(chosen.id.rawValue, "gridBayes")
        XCTAssertNil(chosen.warning)
        // Release builds never read the settings value.
        let release = AppEnvironment.resolvePositioningStrategy(
            infoValue: nil, environment: [:], isDebugBuild: false, override: "gridBayes"
        )
        XCTAssertEqual(release.id, .trilateration)
        // Empty (the "Standard" entry) and unset give the legacy default.
        for value in ["", "  ", nil] as [String?] {
            XCTAssertEqual(
                AppEnvironment.resolvePositioningStrategy(infoValue: nil, environment: [:], isDebugBuild: true, override: value).id,
                .trilateration
            )
        }
        // The settings value wins over the DEBUG environment variable.
        XCTAssertEqual(
            AppEnvironment.resolvePositioningStrategy(
                infoValue: nil, environment: ["INDOORO_POSITIONING_STRATEGY": "gridBayes"], isDebugBuild: true, override: "trilateration"
            ).id,
            .trilateration
        )
    }
    func testArrivalTuningAcceptsOnlyPositiveFiniteNumbers() {
        XCTAssertEqual(AppEnvironment.parsePositiveSetting("2.5"), 2.5)
        XCTAssertEqual(AppEnvironment.parsePositiveSetting(" 4 "), 4)
        for value in [nil, "", "abc", "0", "-1", "nan", "inf", "1,5"] as [String?] {
            XCTAssertNil(AppEnvironment.parsePositiveSetting(value), "\(String(describing: value))")
        }
    }
    func testArrivalTuningReadsBothKeysAndIgnoresInvalidOnes() {
        let both = AppEnvironment.arrivalSuggestionTuning(environment: [
            "INDOORO_ARRIVAL_RADIUS_M": "4",
            "INDOORO_ARRIVAL_DWELL_S": "2.5",
        ])
        XCTAssertEqual(both, AppEnvironment.ArrivalSuggestionTuning(radiusMeters: 4, dwellSeconds: 2.5))

        let invalid = AppEnvironment.arrivalSuggestionTuning(environment: [
            "INDOORO_ARRIVAL_RADIUS_M": "0",
            "INDOORO_ARRIVAL_DWELL_S": "-3",
        ])
        XCTAssertEqual(invalid, AppEnvironment.ArrivalSuggestionTuning(radiusMeters: nil, dwellSeconds: nil))
        XCTAssertEqual(AppEnvironment.arrivalSuggestionTuning(environment: [:]),
                       AppEnvironment.ArrivalSuggestionTuning(radiusMeters: nil, dwellSeconds: nil))
    }
    func testSessionBoundsTimeouts() {
        XCTAssertEqual(AppEnvironment.session.configuration.timeoutIntervalForRequest, 15)
        XCTAssertEqual(AppEnvironment.session.configuration.timeoutIntervalForResource, 15)
    }
}
