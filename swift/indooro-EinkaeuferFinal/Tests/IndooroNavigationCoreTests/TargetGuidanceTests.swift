import IndooroModels
import XCTest
@testable import IndooroNavigationCore

final class TargetGuidanceTests: XCTestCase {
    private let butter = Product(id: 1, name: "Butter", price: 2.49, layoutCode: "310/1/1/1")
    private let milk = Product(id: 2, name: "Milch", price: 1.29, layoutCode: "320/1/1/1")

    func testStartActivatesGuidanceForThatProductOnly() {
        var guidance = TargetGuidance()
        XCTAssertFalse(guidance.isActive(for: butter))

        guidance.start(butter)

        XCTAssertTrue(guidance.isActive(for: butter))
        XCTAssertFalse(guidance.isActive(for: milk))
    }

    func testSameTargetKeepsGuidance() {
        var guidance = TargetGuidance()
        guidance.start(butter)

        guidance.targetChanged(to: butter)

        XCTAssertTrue(guidance.isActive(for: butter))
    }

    func testOtherOrClearedTargetEndsGuidance() {
        for next in [milk, nil] {
            var guidance = TargetGuidance()
            guidance.start(butter)

            guidance.targetChanged(to: next)

            XCTAssertFalse(guidance.isActive(for: butter))
        }
    }

    func testStopTextPrefersShelf() {
        XCTAssertEqual(TargetGuidance.stopText(productName: "Butter", shelfText: "Gang 3 links"), "Weg zu Gang 3 links")
        XCTAssertEqual(TargetGuidance.stopText(productName: "Butter", shelfText: nil), "Weg zu Butter")
    }
}
