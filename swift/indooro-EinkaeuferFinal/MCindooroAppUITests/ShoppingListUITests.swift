import XCTest

/// Tabs „Einkauf“ und „Suchen“: empty list, categories of the store, planning with a quantity, summary, toggling a row
/// (rebuild-ios-shopper-experience 3.2).
final class ShoppingListUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testEmptyListLeadsToCategoriesAndPlannedItemsAppearInTheList() {
        let app = UITestSupport.launchApp()
        let findProducts = app.buttons["Artikel suchen"]
        XCTAssertTrue(findProducts.waitForExistence(timeout: UITestSupport.timeout), "Leere Liste ohne „Artikel suchen“")
        XCTAssertFalse(app.buttons["Einkauf starten"].exists)
        findProducts.tap()

        let category = app.buttons[UITestSupport.milkShelfLabel]
        XCTAssertTrue(category.waitForExistence(timeout: UITestSupport.timeout), "Kategorie des Markts fehlt")
        category.tap()
        let add = app.buttons["Einplanen"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: UITestSupport.timeout), "Kategorie ohne Produkte")
        add.tap()
        let more = app.buttons["Noch eins"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: UITestSupport.timeout), "Mengenwahl fehlt")
        more.tap()
        XCTAssertTrue(app.staticTexts["Auf der Liste: 2"].waitForExistence(timeout: UITestSupport.timeout))

        UITestSupport.openTab("Einkauf", in: app)
        let summary = app.staticTexts["1 Artikel offen, 1 Stopp im Markt"]
        XCTAssertTrue(summary.waitForExistence(timeout: UITestSupport.timeout), "Zusammenfassung fehlt")
        XCTAssertTrue(app.buttons["Einkauf starten"].exists)

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND value == %@", UITestSupport.milkShelfLabel, "Offen")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: UITestSupport.timeout), "Artikelzeile fehlt")
        row.tap()
        XCTAssertTrue(app.staticTexts["Alles erledigt"].waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(app.staticTexts["Erledigt"].exists, "Abschnitt „Erledigt“ fehlt")
        XCTAssertFalse(app.buttons["Einkauf starten"].exists)
    }
}
