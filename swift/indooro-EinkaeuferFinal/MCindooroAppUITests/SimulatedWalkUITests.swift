import XCTest

/// Mode „Simulation“ (DEBUG builds): a tour can be shown without beacons and says so on the map.
final class SimulatedWalkUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testSimulatedWalkReachesTheStopAndOffersToCompleteIt() {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        UITestSupport.searchAndPlanFirstResult("Brot", in: app)
        UITestSupport.openStoreLayout(in: app)
        UITestSupport.openTab("Einkaufen", in: app)
        let startTour = app.buttons["Tour starten"]
        XCTAssertTrue(startTour.waitForExistence(timeout: UITestSupport.timeout), "„Tour starten“ fehlt")
        startTour.tap()

        let settings = app.buttons["Einstellungen"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: UITestSupport.timeout), "Einstellungen fehlen auf der Karte")
        settings.tap()
        let simulation = app.buttons["Simulation"].firstMatch
        XCTAssertTrue(simulation.waitForExistence(timeout: UITestSupport.timeout), "Modus „Simulation“ fehlt")
        simulation.tap()
        app.navigationBars["Einstellungen"].buttons.firstMatch.tap()

        let label = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Simulierter Standort")).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: UITestSupport.timeout), "Die Simulation ist nicht gekennzeichnet")

        let yes = app.buttons["arrivalSuggestionYes"].firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 60), "Kein Ankunftsvorschlag am simulierten Stopp")
        yes.tap()
        XCTAssertTrue(yes.waitForNonExistence(timeout: UITestSupport.timeout), "Vorschlag bleibt nach „Ja, erledigt“")
        XCTAssertTrue(yes.waitForExistence(timeout: 60), "Der Weg geht nach dem ersten Stopp nicht weiter")
    }
}
