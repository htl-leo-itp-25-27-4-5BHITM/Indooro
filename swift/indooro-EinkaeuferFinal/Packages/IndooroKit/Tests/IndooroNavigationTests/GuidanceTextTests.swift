import XCTest
#if canImport(simd)
import simd
#endif
@testable import IndooroNavigation

/// Requirements "Instruction wording is German, whole metres and in one place" and
/// "The accessibility label is complete without the screen".
final class GuidanceTextTests: XCTestCase {
    private func instruction(
        _ points: [(Float, Float)], progress: Float, trusted: Bool = true, title: String? = nil,
        landmarks: [GuidanceLandmark] = []
    ) -> GuidanceInstruction {
        GuidanceRoute.make(
            polyline: points.map { SIMD2<Float>($0.0, $0.1) }, stopTitle: title, landmarks: landmarks, config: .default
        ).instruction(atProgress: progress, positionTrusted: trusted, config: .default)
    }

    private let rightTurn: [(Float, Float)] = [(0, 0), (10, 0), (10, 5)]

    func testAllTurnTextsWithDistance() {
        let expected: [(GuidanceManeuver, String)] = [
            (.turn(.left, .normal), "In 12 Meter links abbiegen"),
            (.turn(.right, .normal), "In 12 Meter rechts abbiegen"),
            (.turn(.left, .slight), "In 12 Meter leicht links halten"),
            (.turn(.right, .slight), "In 12 Meter leicht rechts halten"),
            (.turn(.left, .sharp), "In 12 Meter scharf links abbiegen"),
            (.turn(.right, .sharp), "In 12 Meter scharf rechts abbiegen"),
            (.uTurn, "In 12 Meter wenden"),
        ]
        for (maneuver, text) in expected {
            XCTAssertEqual(GuidanceText.turnText(maneuver, distanceMeters: 12, approximate: false), text)
        }
    }

    func testAllTurnTextsImminent() {
        let expected: [(GuidanceManeuver, String)] = [
            (.turn(.left, .normal), "Jetzt links abbiegen"),
            (.turn(.right, .normal), "Jetzt rechts abbiegen"),
            (.turn(.left, .slight), "Jetzt leicht links halten"),
            (.turn(.right, .slight), "Jetzt leicht rechts halten"),
            (.turn(.left, .sharp), "Jetzt scharf links abbiegen"),
            (.turn(.right, .sharp), "Jetzt scharf rechts abbiegen"),
            (.uTurn, "Jetzt wenden"),
        ]
        for (maneuver, text) in expected {
            XCTAssertEqual(GuidanceText.turnText(maneuver, distanceMeters: 1.9, approximate: false), text)
            XCTAssertEqual(GuidanceText.turnText(maneuver, distanceMeters: 0, approximate: false), text)
        }
        XCTAssertEqual(
            GuidanceText.turnText(.turn(.right, .normal), distanceMeters: 2.0, approximate: false),
            "In 2 Meter rechts abbiegen"
        )
    }

    func testApproximatePrefix() {
        XCTAssertEqual(
            GuidanceText.turnText(.turn(.left, .normal), distanceMeters: 12, approximate: true),
            "Ungefähr in 12 Meter links abbiegen"
        )
        XCTAssertEqual(
            GuidanceText.turnText(.uTurn, distanceMeters: 1, approximate: true), "Ungefähr jetzt wenden"
        )
    }

    func testDistanceRoundingAndSingular() {
        XCTAssertEqual(GuidanceText.distance(12.4), "12 Meter")
        XCTAssertEqual(GuidanceText.distance(12.5), "13 Meter")
        XCTAssertEqual(GuidanceText.distance(0.2), "1 Meter")
        XCTAssertEqual(GuidanceText.distance(1.0), "1 Meter")
        XCTAssertEqual(GuidanceText.distance(.nan), "1 Meter")
    }

    func testRoundingScenarios() {
        XCTAssertEqual(instruction([(0, 0), (12.5, 0), (12.5, 5)], progress: 0).text, "In 13 Meter rechts abbiegen")
        XCTAssertEqual(instruction([(0, 0), (2.6, 0), (2.6, 5)], progress: 0).text, "In 3 Meter rechts abbiegen")
    }

    func testClassWordingFromRoutes() {
        XCTAssertEqual(instruction([(0, 0), (10, 0), (15, 5)], progress: 0).text, "In 10 Meter leicht rechts halten")
        XCTAssertEqual(instruction([(0, 0), (10, 0), (5, 5)], progress: 0).text, "In 10 Meter scharf rechts abbiegen")
        XCTAssertEqual(instruction([(0, 0), (10, 0), (0, 1)], progress: 0).text, "In 10 Meter wenden")
    }

    func testTurnAtDistanceAndImminent() {
        XCTAssertEqual(instruction(rightTurn, progress: 0).text, "In 10 Meter rechts abbiegen")
        XCTAssertEqual(instruction(rightTurn, progress: 8.5).text, "Jetzt rechts abbiegen")
    }

    func testArrivalTexts() {
        XCTAssertEqual(instruction(rightTurn, progress: 9.6, title: "Milch").text, "In 5 Meter: Milch")
        XCTAssertEqual(instruction(rightTurn, progress: 15, title: "Milch").text, "Ziel erreicht: Milch")
        XCTAssertEqual(instruction(rightTurn, progress: 9.6, title: nil).text, "In 5 Meter: Ziel")
        XCTAssertEqual(instruction(rightTurn, progress: 15, title: nil).text, "Ziel erreicht")
        XCTAssertEqual(instruction(rightTurn, progress: 9.6, title: "  ").text, "In 5 Meter: Ziel")
        XCTAssertEqual(instruction(rightTurn, progress: 15, title: "\n").text, "Ziel erreicht")
    }

    func testPositionNotTrusted() {
        let a = instruction(rightTurn, progress: 0, trusted: false)
        let b = instruction(rightTurn, progress: 8.5, trusted: false)
        let c = instruction(rightTurn, progress: 9.6, trusted: false)
        XCTAssertEqual(a.text, "Ungefähr in 10 Meter rechts abbiegen")
        XCTAssertEqual(b.text, "Ungefähr jetzt rechts abbiegen")
        XCTAssertEqual(c.text, "In 5 Meter: Ziel")
        XCTAssertTrue(a.isApproximate && b.isApproximate && c.isApproximate)
        XCTAssertFalse(instruction(rightTurn, progress: 0).isApproximate)
    }

    // MARK: Accessibility label

    func testLabelTwoTurnsInARow() {
        let i = instruction([(0, 0), (10, 0), (10, 10), (0, 10)], progress: 0)
        XCTAssertEqual(i.accessibilityLabel, "In 10 Meter rechts abbiegen. Danach rechts abbiegen.")
    }

    func testLabelWithAreaName() {
        let landmarks = [GuidanceLandmark(name: "Backmittel", point: SIMD2(5, 2))]
        let i = instruction([(0, 0), (10, 0), (10, 10), (0, 10)], progress: 0, landmarks: landmarks)
        XCTAssertEqual(i.detailText, "Entlang \u{201E}Backmittel\u{201C}")
        XCTAssertEqual(
            i.accessibilityLabel, "In 10 Meter rechts abbiegen. Entlang „Backmittel“. Danach rechts abbiegen."
        )
    }

    func testLabelNextTurnFarAway() {
        let i = instruction([(0, 0), (10, 0), (10, 20), (0, 20)], progress: 0)
        XCTAssertEqual(i.accessibilityLabel, "In 10 Meter rechts abbiegen.")
    }

    func testLabelArrivalHasNoFollowUp() {
        let i = instruction(rightTurn, progress: 9.6, title: "Milch")
        XCTAssertEqual(i.accessibilityLabel, "In 5 Meter: Milch.")
    }

    func testLabelUTurnFollowUpAndClassWords() {
        // Right turn, then a U-turn 5 m later.
        let uTurn = instruction([(0, 0), (10, 0), (10, 5), (10, 1)], progress: 0)
        XCTAssertTrue(uTurn.accessibilityLabel.hasSuffix("Danach wenden."), uTurn.accessibilityLabel)
        XCTAssertEqual(GuidanceText.followUpText(.turn(.right, .slight)), "Danach leicht rechts halten")
        XCTAssertEqual(GuidanceText.followUpText(.turn(.left, .sharp)), "Danach scharf links abbiegen")
        XCTAssertEqual(GuidanceText.followUpText(.uTurn), "Danach wenden")
    }

    func testLabelHasNoAbbreviationsOrSymbols() {
        let i = instruction([(0, 0), (10, 0), (10, 10), (0, 10)], progress: 0)
        XCTAssertFalse(i.accessibilityLabel.contains("m "))
        XCTAssertFalse(i.accessibilityLabel.contains("→"))
        XCTAssertTrue(i.accessibilityLabel.hasSuffix(".") && !i.accessibilityLabel.hasSuffix(".."))
    }
}
