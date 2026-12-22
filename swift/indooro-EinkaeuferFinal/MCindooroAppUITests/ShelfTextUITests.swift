import XCTest

/// Regaltext in Kundensprache statt des rohen layoutCode (add-ios-pilot-ui-tests 3.1 / Regaltext).
final class ShelfTextUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testPlannedProductShowsShelfTextInWords() {
        let app = UITestSupport.launchApp()

        UITestSupport.searchAndPlanFirstResult("Milch", in: app)

        // Der Treffer und danach die Einkaufsliste nennen denselben Ort, nie den layoutCode.
        for tab in ["Suchen", "Einkauf"] {
            UITestSupport.openTab(tab, in: app)
            let row = app.buttons
                .matching(NSPredicate(format: "label CONTAINS %@", UITestSupport.milkShelfLabel)).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: UITestSupport.timeout), "Regaltext fehlt in „\(tab)“")
            XCTAssertEqual(
                app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "520/2/")).count,
                0, "Der rohe layoutCode ist in „\(tab)“ sichtbar"
            )
        }
    }
}
