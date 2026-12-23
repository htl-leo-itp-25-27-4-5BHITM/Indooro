import XCTest

/// First launch shows the store picker; choosing opens the app, and a change of store can be closed again.
final class LaunchSmokeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testFirstLaunchShowsStorePickerAndChangeCanBeClosed() {
        let app = UITestSupport.launchApp(chooseStore: false)
        XCTAssertTrue(app.staticTexts[UITestSupport.pickerTitle].waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertFalse(app.buttons["Schließen"].exists, "Ohne Markt gibt es nichts zu schließen")

        UITestSupport.chooseStoreInPicker(in: app)
        XCTAssertTrue(app.tabBars.buttons["Einkauf"].waitForExistence(timeout: UITestSupport.timeout))

        app.buttons["storeSwitcher"].firstMatch.tap()
        let close = app.buttons["Schließen"]
        XCTAssertTrue(close.waitForExistence(timeout: UITestSupport.timeout), "Wechsel lässt sich nicht schließen")
        close.tap()
        XCTAssertTrue(app.staticTexts[UITestSupport.pickerTitle].waitForNonExistence(timeout: UITestSupport.timeout))
    }
}
