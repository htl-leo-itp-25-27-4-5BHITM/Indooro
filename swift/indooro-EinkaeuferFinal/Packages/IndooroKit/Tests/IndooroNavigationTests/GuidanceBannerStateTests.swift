import XCTest
@testable import IndooroNavigation

/// Requirement "The banner state is a pure mapping of the instruction" (change add-ios-guidance-banner-ui).
final class GuidanceBannerStateTests: XCTestCase {
    private func instruction(
        step: Int = 0, _ maneuver: GuidanceManeuver = .turn(.right, .normal), distance: Float = 12,
        text: String = "In 12 Meter rechts abbiegen", detail: String? = nil,
        label: String = "In 12 Meter rechts abbiegen.", approximate: Bool = false
    ) -> GuidanceInstruction {
        GuidanceInstruction(
            stepIndex: step, maneuver: maneuver, distanceMeters: distance, text: text,
            detailText: detail, accessibilityLabel: label, isApproximate: approximate
        )
    }

    private func make(_ i: GuidanceInstruction?, route: Bool = true) -> GuidanceBannerState? {
        GuidanceBannerState.make(instruction: i, hasActiveRoute: route, config: .default)
    }

    func testTurnWithAreaName() throws {
        let i = instruction(detail: "Entlang „Backmittel“", label: "In 12 Meter rechts abbiegen. Entlang „Backmittel“.")
        let s = try XCTUnwrap(make(i))
        XCTAssertEqual(s.symbol, .turnRight)
        XCTAssertEqual(s.primaryText, "In 12 Meter rechts abbiegen")
        XCTAssertEqual(s.secondaryText, "Entlang „Backmittel“")
        XCTAssertEqual(s.accessibilityLabel, i.accessibilityLabel)
        XCTAssertFalse(s.isImminent)
        XCTAssertFalse(s.isApproximate)
    }

    func testNoRoute() {
        XCTAssertNil(make(instruction(), route: false))
    }

    func testMissingInstruction() {
        XCTAssertNil(make(nil))
    }

    func testDegenerateRoute() {
        XCTAssertNil(make(instruction(step: 0, .arrive, distance: 0.2, text: "Ziel erreicht")))
    }

    func testDegenerateBoundary() {
        XCTAssertNotNil(make(instruction(step: 0, .arrive, distance: 0.5, text: "Ziel")))
        XCTAssertNil(make(instruction(step: 0, .arrive, distance: 0.49, text: "Ziel")))
    }

    func testFinalArrivalStaysVisible() throws {
        let s = try XCTUnwrap(make(instruction(step: 2, .arrive, distance: 0, text: "Ziel erreicht: Milch", label: "Ziel erreicht: Milch.")))
        XCTAssertEqual(s.symbol, .arrive)
        XCTAssertTrue(s.isImminent)
        XCTAssertEqual(s.primaryText, "Ziel erreicht: Milch")
        XCTAssertNil(s.secondaryText)
    }

    func testSymbolTable() {
        let cases: [(GuidanceManeuver, GuidanceBannerSymbol)] = [
            (.turn(.left, .slight), .slightLeft), (.turn(.left, .normal), .turnLeft), (.turn(.left, .sharp), .turnLeft),
            (.turn(.right, .slight), .slightRight), (.turn(.right, .normal), .turnRight), (.turn(.right, .sharp), .turnRight),
            (.uTurn, .uTurn), (.arrive, .arrive),
        ]
        for (maneuver, symbol) in cases {
            XCTAssertEqual(make(instruction(step: 1, maneuver))?.symbol, symbol, "\(maneuver)")
        }
    }

    func testSymbolRawValuesAreSFSymbolNames() {
        XCTAssertEqual(GuidanceBannerSymbol.turnLeft.rawValue, "arrow.turn.up.left")
        XCTAssertEqual(GuidanceBannerSymbol.turnRight.rawValue, "arrow.turn.up.right")
        XCTAssertEqual(GuidanceBannerSymbol.slightLeft.rawValue, "arrow.up.left")
        XCTAssertEqual(GuidanceBannerSymbol.slightRight.rawValue, "arrow.up.right")
        XCTAssertEqual(GuidanceBannerSymbol.uTurn.rawValue, "arrow.uturn.down")
        XCTAssertEqual(GuidanceBannerSymbol.arrive.rawValue, "mappin.and.ellipse")
    }

    func testApproximateKeepsTexts() throws {
        let s = try XCTUnwrap(make(instruction(text: "Ungefähr in 12 Meter rechts abbiegen", approximate: true)))
        XCTAssertTrue(s.isApproximate)
        XCTAssertEqual(s.primaryText, "Ungefähr in 12 Meter rechts abbiegen")
    }

    func testImminentBoundary() {
        XCTAssertEqual(make(instruction(distance: 3.0))?.isImminent, false)
        XCTAssertEqual(make(instruction(distance: 2.9))?.isImminent, true)
    }

    func testDeterministic() {
        let i = instruction(detail: "x")
        XCTAssertEqual(make(i), make(i))
    }

    func testIdentifier() {
        XCTAssertEqual(GuidanceBannerState.accessibilityIdentifier, "guidanceBanner")
    }
}
