import XCTest

/// Ankunftsvorschlag im Modus „Ohne Ortung“: kein Vorschlag, „Erledigt“ funktioniert unveraendert.
final class ArrivalSuggestionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testNoArrivalSuggestionWithoutPositioningAndTheStopCanBeCompleted() {
        let app = UITestSupport.launchApp()

        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        UITestSupport.searchAndPlanFirstResult("Bananen", in: app)
        UITestSupport.searchAndPlanFirstResult("Brot", in: app)
        UITestSupport.openStoreLayout(in: app)
        UITestSupport.startTourFromList(in: app)
        XCTAssertTrue(
            UITestSupport.distance(startingWith: "ab Eingang ca.", in: app).waitForExistence(timeout: UITestSupport.timeout),
            "Entfernung ab Eingang erscheint nicht nach dem Tour-Start"
        )

        // Ohne Ortung gibt es keinen Ankunftsvorschlag (kurze Negativpruefung).
        let suggestion = app.descendants(matching: .any).matching(identifier: "arrivalSuggestion").firstMatch
        XCTAssertFalse(suggestion.waitForExistence(timeout: 2), "Ankunftsvorschlag erscheint ohne Ortung")

        let done = app.buttons["Alles gefunden"]
        XCTAssertTrue(done.waitForExistence(timeout: UITestSupport.timeout), "„Alles gefunden“ fehlt in der Tour")
        done.tap()

        XCTAssertTrue(app.staticTexts["Stopp 2 von 3"].waitForExistence(timeout: UITestSupport.timeout))
    }
}
