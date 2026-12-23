import XCTest

/// „Ich bin hier“: Position per Tippen auf die Karte setzen (add-ios-pilot-ui-tests 3.3).
final class PositionUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    /// Ein einziger Tap, während der Kartenhinweis steht oder ausblendet, muss das Menü öffnen.
    func testPositionMenuOpensOnTheFirstTapWhileTheHintFades() {
        let app = UITestSupport.launchApp()
        UITestSupport.openStoreLayout(in: app)
        let banner = UITestSupport.positionBanner(in: app)
        XCTAssertTrue(banner.waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(app.staticTexts["Standort unbekannt"].exists || banner.label.hasPrefix("Standort unbekannt"))
        // The hint shows for 3 s and then fades for 0.3 s; tap into the fade.
        _ = app.staticTexts["Tippen setzt Ziel"].waitForNonExistence(timeout: 2.5)
        banner.tap()
        XCTAssertTrue(app.buttons["Ich bin hier"].waitForExistence(timeout: 3), "Menü öffnet nicht beim ersten Tap")
        XCTAssertTrue(app.buttons["QR-Code scannen"].exists)
    }

    func testIchBinHierSetsPositionWithTapOnMap() {
        let app = UITestSupport.launchApp()
        UITestSupport.openStoreLayout(in: app)

        // Ohne Ortung ist die Position zunächst ungenau.
        XCTAssertTrue(
            UITestSupport.positionBanner(in: app).waitForExistence(timeout: UITestSupport.timeout),
            "Hinweis „Position ungenau“ fehlt vor dem Setzen"
        )

        // „Ich bin hier“ steht im Positionsmenue hinter dem Chip „Position ungenau“.
        UITestSupport.openPositionMenu(in: app)
        let iAmHere = app.buttons["Ich bin hier"]
        XCTAssertTrue(iAmHere.waitForExistence(timeout: UITestSupport.timeout), "„Ich bin hier“ fehlt")
        iAmHere.tap()

        let hint = app.staticTexts["Tippe auf deinen Standort"]
        XCTAssertTrue(hint.waitForExistence(timeout: UITestSupport.timeout), "Tipp-Hinweis erscheint nicht")

        XCTAssertTrue(UITestSupport.storeMap(in: app).waitForExistence(timeout: UITestSupport.timeout), "Karte fehlt")
        // Die Karte fuellt den ganzen Bildschirm; getippt wird in die Mitte des Grundrisses (mapSummary).
        let map = app.descendants(matching: .any).matching(identifier: "mapSummary").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: UITestSupport.timeout), "Grundriss fehlt")
        // Auf langsamen Runnern (CI, iOS 26.5) kann die ScrollView der Karte noch animieren; ein Tipp
        // stoppt dann nur die Bewegung und kommt nicht an. Daher bis zu dreimal tippen, bis der Hinweis weg ist.
        var tapAttempts = 0
        repeat {
            tapAttempts += 1
            map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } while !hint.waitForNonExistence(timeout: 5) && tapAttempts < 3

        // Die Position ist gesetzt: Tipp-Hinweis und „Position ungenau“ verschwinden.
        XCTAssertTrue(hint.waitForNonExistence(timeout: UITestSupport.timeout), "Tipp-Hinweis bleibt sichtbar")
        XCTAssertTrue(
            UITestSupport.positionBanner(in: app).waitForNonExistence(timeout: UITestSupport.timeout),
            "„Position ungenau“ bleibt nach dem Setzen sichtbar"
        )
    }
}
