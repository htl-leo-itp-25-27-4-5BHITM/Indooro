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

        let category = app.buttons["Molkereiprodukte"]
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
    /// Long press opens the quantity menu without ticking; a single item can be changed; destructive actions ask first.
    func testRowMenuQuantityAndTheQuestionsBeforeDeleting() {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        UITestSupport.openTab("Einkauf", in: app)

        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND value == %@", UITestSupport.milkShelfLabel, "Offen")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: UITestSupport.timeout), "Artikelzeile fehlt")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Menge 1 von ")).firstMatch.exists)

        row.press(forDuration: 1.2)
        let more = app.buttons["Eins mehr"]
        XCTAssertTrue(more.waitForExistence(timeout: UITestSupport.timeout), "Langes Drücken öffnet das Menü nicht")
        more.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Menge 2 von ")).firstMatch
            .waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertFalse(app.staticTexts["Alles erledigt"].exists, "Langes Drücken darf nicht abhaken")

        row.swipeLeft()
        let delete = app.buttons["Löschen"]
        XCTAssertTrue(delete.waitForExistence(timeout: UITestSupport.timeout))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "swipe-delete"
        shot.lifetime = .keepAlways
        add(shot)
        row.swipeRight()

        row.tap()
        XCTAssertTrue(app.staticTexts["Alles erledigt"].waitForExistence(timeout: UITestSupport.timeout))
        app.buttons["Mehr"].firstMatch.tap()
        app.buttons["Erledigtes entfernen"].tap()
        let alert = app.alerts["Erledigtes entfernen?"]
        XCTAssertTrue(alert.waitForExistence(timeout: UITestSupport.timeout), "Rückfrage fehlt")
        alert.buttons["Entfernen"].tap()
        XCTAssertTrue(app.buttons["Artikel suchen"].waitForExistence(timeout: UITestSupport.timeout))
    }

}
