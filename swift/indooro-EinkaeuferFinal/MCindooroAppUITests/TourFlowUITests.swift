import XCTest

/// Tour: Produkte planen, Store öffnen, Tour starten, Stopp erledigen (add-ios-pilot-ui-tests 3.2).
final class TourFlowUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testTourFromEntranceThroughUndoNotFoundAndFinish() {
        let app = UITestSupport.launchApp()

        // Drei Produkte aus drei verschiedenen Regalen, damit die Tour drei Stopps hat.
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        UITestSupport.searchAndPlanFirstResult("Bananen", in: app)
        UITestSupport.searchAndPlanFirstResult("Brot", in: app)
        UITestSupport.openStoreLayout(in: app)
        UITestSupport.startTourFromList(in: app)

        XCTAssertTrue(app.staticTexts["Stopp 1 von 3"].waitForExistence(timeout: UITestSupport.timeout), "Tour-Kopf fehlt")
        XCTAssertTrue(
            UITestSupport.distance(startingWith: "ab Eingang ca.", in: app).waitForExistence(timeout: UITestSupport.timeout),
            "Entfernung ab Eingang fehlt"
        )
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Tab-Leiste ist während der Tour sichtbar")
        let title = app.staticTexts["tourStopTitle"].label
        XCTAssertFalse(title.hasPrefix("Gang"), "Titel „\(title)“ zeigt den Gang statt des Sortiments")

        // „Alles gefunden“, dann „Rückgängig“.
        app.buttons["Alles gefunden"].tap()
        XCTAssertTrue(app.staticTexts["Stopp 2 von 3"].waitForExistence(timeout: UITestSupport.timeout))
        app.buttons["Rückgängig"].tap()
        XCTAssertTrue(app.staticTexts["Stopp 1 von 3"].waitForExistence(timeout: UITestSupport.timeout))

        // Die ganze Zeile hakt ab; danach „Nicht gefunden“ und „Stopp überspringen“.
        let row = app.buttons["tourItem"].firstMatch
        XCTAssertGreaterThanOrEqual(row.frame.height, 56)
        row.tap()
        XCTAssertTrue(app.staticTexts["Stopp 2 von 3"].waitForExistence(timeout: UITestSupport.timeout))
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " nicht gefunden")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Stopp 3 von 3"].waitForExistence(timeout: UITestSupport.timeout))
        app.buttons["tourMore"].tap()
        app.buttons["Stopp überspringen"].tap()

        XCTAssertTrue(app.staticTexts["Geschafft"].waitForExistence(timeout: UITestSupport.timeout))
        for row in ["Gefunden, 1", "Nicht gefunden, 1", "Übersprungen, 1"] {
            XCTAssertTrue(app.staticTexts[row].exists, "„\(row)“ fehlt")
        }
        // Zeilen ohne Treffer und „Beenden“ fehlen im Abschluss.
        XCTAssertFalse(app.staticTexts["Ohne Standort im Markt, 0"].exists)
        XCTAssertFalse(app.buttons["Beenden"].exists)
        app.buttons["Einkauf abschließen"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: UITestSupport.timeout))
    }

    func testEndingTheTourAsksFirst() {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        UITestSupport.openStoreLayout(in: app)
        UITestSupport.startTourFromList(in: app)

        let end = app.buttons["Beenden"].firstMatch
        XCTAssertTrue(end.waitForExistence(timeout: UITestSupport.timeout))
        end.tap()
        let alert = app.alerts["Einkauf beenden?"]
        XCTAssertTrue(alert.waitForExistence(timeout: UITestSupport.timeout), "Rückfrage fehlt")
        alert.buttons["Beenden"].tap()
        XCTAssertTrue(app.buttons["storeSwitcher"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(app.tabBars.firstMatch.exists)
    }
}

extension UITestSupport {
    /// Startet die Tour in „Einkauf“; die App wechselt zur Karte.
    static func startTourFromList(in app: XCUIApplication) {
        openTab("Einkauf", in: app)
        let start = app.buttons.matching(NSPredicate(format: "label IN %@", ["Tour starten", "Einkauf starten"])).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: timeout), "Start der Tour fehlt")
        start.tap()
        openStoreIfOverviewShown(in: app)
    }

    static func distance(startingWith prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }
}
