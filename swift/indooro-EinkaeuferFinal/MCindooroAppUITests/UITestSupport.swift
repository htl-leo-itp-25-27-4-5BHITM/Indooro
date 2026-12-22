import os
import XCTest

/// Gemeinsamer Helfer der Pilot-UI-Tests (add-ios-pilot-ui-tests).
///
/// Die Tests laufen gegen `scripts/dev/mock_mobile_api.py` mit `MOCK_DATASET=ui-test-store` auf
/// 127.0.0.1:18090 (siehe `scripts/ios/run-ui-tests.sh`). Die App startet mit `-uiTesting`
/// (Modus „Ohne Ortung“, keine Standortabfrage) und leerer Einkaufsliste.
enum UITestSupport {
    static let mockAPIBase = "http://127.0.0.1:18090/api"
    /// Nicht erreichbarer Port fuer den Offline-Start.
    static let unreachableAPIBase = "http://127.0.0.1:9/api"

    static let timeout: TimeInterval = 15

    static let storeName = "UI-Testmarkt"
    static let storeName2 = "UI-Testmarkt 2"
    static let storeCode = "UITEST-001"
    static let storeCode2 = "UITEST-002"

    static let pickerTitle = "Wo kaufst du ein?"
    static let searchPlaceholder = "Was möchtest du kaufen?"
    static let milkShelfLabel = "Gang 2 – Molkereiprodukte"
    /// Alle Regalbeschriftungen des ui-test-store-Layouts (fuer Stoppnamen).
    static let shelfLabels: Set<String> = [
        "Gang 1 – Obst & Gemüse",
        "Gang 2 – Molkereiprodukte",
        "Gang 3 – Brot & Backwaren",
        "Gang 1 – Tiefkühlprodukte",
        "Gang 2 – Konserven & Saucen",
        "Gang 3 – Getränke",
    ]

    /// Startet die App mit dem Test-Launch-Zustand. `apiBase` ueberschreibt die API-Basis.
    /// `studyMode` schaltet im DEBUG-Build die Testleitung (INDOORO_STUDY_MODE=1) ein.
    /// `contentSize` setzt die Dynamic-Type-Stufe nur für diesen Start, z. B. „UICTContentSizeCategoryAccessibilityXXL“.
    /// Ohne `keepStore` beginnt jeder Start wie der erste (Filialauswahl); `chooseStore` waehlt dort den Testmarkt.
    static func launchApp(apiBase: String = mockAPIBase, studyMode: Bool = false, contentSize: String? = nil, introductionCompleted: Bool = true, fullProfile: Bool = false, darkAppearance: Bool = false, keepStore: Bool = false, chooseStore: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-uiTesting",
            // Argument-Domain ueberdeckt den gespeicherten Zustand: leere Liste, keine aktive Tour.
            "-shoppingListStore.v1", "",
            "-shoppingSession.activeListID", "",
            // Die Einführung beim ersten Start (prepare-pilot-ios-build 5.5) würde die Tab-Leiste verdecken.
            "-IndooroIntroductionCompleted", introductionCompleted ? "YES" : "NO",
        ]
        if !keepStore {
            app.launchArguments += ["-lastSelectedStoreID", ""]
        }
        if darkAppearance {
            app.launchArguments.append("-uiTestingDarkAppearance")
        }
        if let contentSize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSize]
        }
        if fullProfile {
            app.launchArguments += ["-IndooroFeatureProfileOverride", "full"]
        }
        app.launchEnvironment["INDOORO_API_BASE_URL"] = apiBase
        if studyMode {
            app.launchEnvironment["INDOORO_STUDY_MODE"] = "1"
        }
        app.launch()
        if !keepStore && chooseStore {
            chooseStoreInPicker(in: app)
        }
        return app
    }

    static func storeCard(in app: XCUIApplication, storeCode: String = storeCode) -> XCUIElement {
        app.buttons.matching(identifier: "storeCard-\(storeCode)").firstMatch
    }

    /// Waehlt in der Filialauswahl den Markt und wartet, bis sie weg ist (ein verschluckter Tap wird wiederholt).
    static func chooseStoreInPicker(in app: XCUIApplication, storeCode: String = storeCode) {
        let card = storeCard(in: app, storeCode: storeCode)
        guard requireExists(card, label: "filialauswahl", failure: "Filiale \(storeCode) fehlt in der Auswahl", in: app, policy: ReadinessPolicy()) else { return }
        for _ in 0..<3 {
            if card.exists && card.isHittable { card.tap() }
            if card.waitForNonExistence(timeout: timeout) { return }
        }
        XCTFail("Filialauswahl bleibt sichtbar")
    }

    /// Prueft vor jedem Test, dass der Mock antwortet und der ui-test-store-Datensatz geladen ist.
    /// Wirft mit einer klaren Meldung, falls nicht (dann laeuft z. B. der Default-Datensatz oder gar nichts).
    static func assertMockAvailable() throws {
        guard let url = URL(string: mockAPIBase + "/mobile/stores") else {
            throw SetupError("Mock-URL ungueltig: \(mockAPIBase)")
        }
        // The host can already reach the mock while the simulator's first probe still
        // times out (run 46277285313). Keep the runner responsive and bound each probe.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForResource = 8
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var lastError: Error = URLError(.timedOut)
        for attempt in 1...3 {
            let completed = XCTestExpectation(description: "Mock-API meldet Testfilialen")
            let result = OSAllocatedUnfairLock<(Data?, URLResponse?, Error?)?>(initialState: nil)
            let task = session.dataTask(with: url) { data, response, error in
                result.withLock { $0 = (data, response, error) }
                completed.fulfill()
            }
            task.resume()
            if XCTWaiter.wait(for: [completed], timeout: 10) == .completed,
               let (data, response, error) = result.withLock({ $0 }) {
                if let error {
                    lastError = error
                } else {
                    let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                    let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                    guard statusCode == 200, body.contains("\"\(storeCode)\"") else {
                        throw SetupError("Der Mock liefert den falschen Datensatz (HTTP \(statusCode), kein Store \(storeCode)). Starte ihn mit MOCK_DATASET=ui-test-store.")
                    }
                    return
                }
            } else {
                task.cancel()
                lastError = URLError(.timedOut)
            }
            print("Mock-API: Versuch \(attempt)/3 fehlgeschlagen: \(lastError.localizedDescription)")
        }
        throw SetupError("Mock nicht erreichbar unter \(mockAPIBase): \(lastError.localizedDescription). Starte ihn mit: MOCK_DATASET=ui-test-store python3 scripts/dev/mock_mobile_api.py")
    }

    /// Erlaubt im Simulator den Kamera-Systemdialog (nur wenn er erscheint).
    static func registerCameraPermissionMonitor(for test: XCTestCase) {
        test.addUIInterruptionMonitor(withDescription: "Kamera-Berechtigung") { alert -> Bool in
            let label = alert.label
            guard label.contains("Kamera") || label.contains("Camera") else { return false }
            for title in ["Erlauben", "Allow", "OK"] where alert.buttons[title].exists {
                alert.buttons[title].tap()
                return true
            }
            return false
        }
    }

    /// Oeffnet die Karte und wartet, bis das Layout steht; zeigt sich die Filialauswahl, wird die Filiale getippt.
    static func openStoreLayout(in app: XCUIApplication, storeCode: String = storeCode, headerName: String = storeName) {
        openTab("Karte", in: app)
        let card = app.buttons.matching(identifier: "storeCard-\(storeCode)").firstMatch
        let map = storeMap(in: app)
        let header = app.staticTexts[headerName]
        // Store loading and cached-layout activation race on a cold simulator.
        // Wait for either usable state, rather than requiring the overview to win.
        // On slow runner bursts a single accessibility query took 9-30 s, so one evaluation used up the
        // old 30 s wait (EP-121); the waiter always looks at least three times and records every look.
        var cardSeconds: [TimeInterval] = []
        var mapSeconds: [TimeInterval] = []
        let policy = ReadinessPolicy()
        let outcome = waitUntilReady(label: "karte-filialkarte", policy: policy) {
            let cardStart = uptime()
            let cardThere = card.exists
            cardSeconds.append(uptime() - cardStart)
            if cardThere { return true }
            let mapStart = uptime()
            let mapReady = map.exists && header.exists
            mapSeconds.append(uptime() - mapStart)
            return mapReady
        }
        // Which part of the evaluation is slow (card query or map query); no store or user data.
        print("READINESS-TEILE karte-filialkarte karte=\(formatted(cardSeconds)) karte-ohne-filialkarte-pruefung=\(formatted(mapSeconds))")
        guard outcome.isReady else {
            attachDiagnostics(named: "karte-ohne-filialkarte", in: app)
            // The dumps of earlier failures contained the card, so look once more after the diagnostics.
            let late = card.exists
            XCTFail("Filialkarte \(storeCode) nicht rechtzeitig sichtbar: \(outcome.summary(policy: policy)); nach der Diagnose \(late ? "vorhanden" : "weiterhin nicht vorhanden").")
            return
        }
        if map.exists && header.exists && !card.exists { return }
        XCTAssertTrue(tapStoreCardUntilMapShown(card, in: app), "Karte mit Layout erscheint nicht")
        let headerOutcome = waitUntilReady(label: "karte-kopfzeile", policy: shortPolicy) {
            app.staticTexts[headerName].exists
        }
        XCTAssertTrue(headerOutcome.isReady, "Kopfzeile \(headerName) fehlt: \(headerOutcome.summary(policy: shortPolicy))")
        let goneOutcome = waitUntilReady(label: "karte-filialkarte-weg", policy: shortPolicy) {
            !card.exists
        }
        XCTAssertTrue(goneOutcome.isReady, "Filialübersicht bleibt sichtbar: \(goneOutcome.summary(policy: shortPolicy))")
    }

    // MARK: Readiness waits (stabilize-ios-store-card-opening-in-ui-tests)

    /// Wartezeit fuer Folgeschritte: mindestens drei Auswertungen, danach 15 s Budget.
    static let shortPolicy = ReadinessPolicy(minimumEvaluations: 3, budget: 15)

    /// Monotone Uhr fuer den Waiter (unabhaengig von der Systemzeit).
    static func uptime() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    /// Wertet `evaluate` mit dem `ReadinessWaiter` aus und gibt genau eine `READINESS`-Zeile ins Log
    /// (bei Erfolg und bei Timeout, ohne Umgebungsvariable).
    static func waitUntilReady(label: String, policy: ReadinessPolicy = ReadinessPolicy(), evaluate: () -> Bool) -> ReadinessOutcome {
        let waiter = ReadinessWaiter(
            policy: policy,
            now: { uptime() },
            sleep: { Thread.sleep(forTimeInterval: $0) }
        )
        let outcome = waiter.wait(for: evaluate)
        print(traceLine(label: label, outcome: outcome))
        return outcome
    }

    /// `READINESS <label> ready|timedOut evaluations=N total=S.s [start=S.s dur=S.s ok=0|1; ...]`
    static func traceLine(label: String, outcome: ReadinessOutcome) -> String {
        outcome.traceLine(label: label)
    }

    /// Wartet auf ein Element; bei Timeout werden Screenshot und Hierarchie angehaengt und der Test schlaegt
    /// mit Anzahl und Dauer der Auswertungen fehl. Liefert false bei Timeout.
    @discardableResult
    static func requireExists(
        _ element: XCUIElement,
        label: String,
        failure: String,
        in app: XCUIApplication,
        policy: ReadinessPolicy = UITestSupport.shortPolicy,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Bool {
        let outcome = waitUntilReady(label: label, policy: policy) { element.exists }
        guard outcome.isReady else {
            attachDiagnostics(named: label, in: app)
            XCTFail("\(failure): \(outcome.summary(policy: policy))", file: file, line: line)
            return false
        }
        return true
    }

    /// Screenshot (bleibt in jedem Fall erhalten) und Hierarchie-Dump des Apps festhalten.
    static func attachDiagnostics(named name: String, in app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        XCTContext.runActivity(named: "Diagnose \(name)") { $0.add(shot) }
        print("DIAG \(name):\n\(app.debugDescription)")
    }

    private static func formatted(_ seconds: [TimeInterval]) -> String {
        seconds.isEmpty ? "-" : seconds.map { String(format: "%.1fs", $0) }.joined(separator: ",")
    }

    /// Tippt die Filialkarte und wartet auf die Karte; ein verschluckter Tap (Karte noch im Aufbau)
    /// wird bis zu dreimal wiederholt, solange die Filialkarte sichtbar bleibt.
    @discardableResult
    static func tapStoreCardUntilMapShown(_ card: XCUIElement, in app: XCUIApplication, attempts: Int = 3) -> Bool {
        let map = storeMap(in: app)
        for _ in 0..<attempts {
            if card.exists && card.isHittable { card.tap() }
            if map.waitForExistence(timeout: timeout) { return true }
        }
        return map.exists
    }

    /// Zeigt die Karte schon das Layout, passiert nichts; zeigt sie die Filialuebersicht, wird die Filialkarte getippt.
    static func openStoreIfOverviewShown(in app: XCUIApplication, storeCode: String = storeCode) {
        let card = app.buttons.matching(identifier: "storeCard-\(storeCode)").firstMatch
        let map = storeMap(in: app)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if map.exists { return }
            if card.exists {
                XCTAssertTrue(tapStoreCardUntilMapShown(card, in: app), "Karte mit Layout erscheint nicht")
                return
            }
            _ = map.waitForExistence(timeout: 0.5)
        }
        XCTFail("Weder Layout noch Filialkarte \(storeCode) sichtbar")
    }

    static func openTab(_ name: String, in app: XCUIApplication) {
        dismissKeyboardIfShown(in: app)
        let tab = app.tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: timeout), "Tab „\(name)“ fehlt")
        tab.tap()
    }

    /// Die Tab-Leiste liegt unter der Tastatur; ein Tap darauf wuerde Tasten treffen.
    static func dismissKeyboardIfShown(in app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return }
        for key in ["Suchen", "Search", "Return", "Fertig", "Done"] where keyboard.buttons[key].exists {
            keyboard.buttons[key].tap()
            break
        }
        _ = keyboard.waitForNonExistence(timeout: timeout)
    }

    static func storeMap(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "storeMap").firstMatch
    }

    static func positionBanner(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "positionBanner").firstMatch
    }

    /// Oeffnet das Positionsmenue der Karte (Chip „Position ungenau“ oder runder Positionsknopf).
    /// Es enthaelt „Ich bin hier“ und „QR-Code scannen“.
    static func openPositionMenu(in app: XCUIApplication) {
        let control = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", ["positionBanner", "positionMenu"]))
            .firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: timeout), "Positionsmenue der Karte fehlt")
        // Ein Tap, waehrend der Kartenhinweis ausblendet, oeffnet das Menue nicht; dann noch einmal tippen.
        for _ in 0..<3 {
            control.tap()
            if app.buttons["QR-Code scannen"].firstMatch.waitForExistence(timeout: 3) { break }
        }
    }

    /// Ersetzt den Inhalt eines Textfelds (leert zuerst per Loeschtaste).
    static func replaceText(in field: XCUIElement, with text: String) {
        // Runs 46192534312 and 46205006057 dropped trailing simulator keystrokes.
        // Verify the value and retry entry; never accept a different query as the ready state.
        for _ in 0..<3 {
            field.tap()
            let current = (field.value as? String) ?? ""
            if !current.isEmpty, current != field.placeholderValue {
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count))
            }
            if !text.isEmpty {
                field.typeText(text)
            }
            let value = (field.value as? String) ?? ""
            if value == text || (text.isEmpty && value == field.placeholderValue) { return }
        }
        XCTAssertEqual(field.value as? String, text, "Text entry must match the requested fixture query")
    }

    /// Sucht in der Planung nach `query` und plant das erste Ergebnis ein.
    static func searchAndPlanFirstResult(_ query: String, in app: XCUIApplication) {
        openTab("Suchen", in: app)
        let field = app.textFields[searchPlaceholder]
        XCTAssertTrue(field.waitForExistence(timeout: timeout), "Suchfeld der Planung fehlt")
        replaceText(in: field, with: query)
        let addButton = app.buttons["Einplanen"].firstMatch
        XCTAssertTrue(addButton.waitForExistence(timeout: timeout), "Keine Suchtreffer für „\(query)“")
        addButton.tap()
    }

    /// Oeffnet den QR-Scanner (DEBUG-Fallback ohne Kamera) und liefert das Feld „Payload einfügen“.
    static func openScannerPayloadField(in app: XCUIApplication) -> XCUIElement {
        openPositionMenu(in: app)
        let scanButton = app.buttons["QR-Code scannen"].firstMatch
        XCTAssertTrue(scanButton.waitForExistence(timeout: timeout), "Schaltfläche „QR-Code scannen“ fehlt")
        scanButton.tap()

        let field = app.descendants(matching: .any).matching(identifier: "debugPayloadField").firstMatch
        // Der Kamera-Systemdialog wird erst bei der naechsten Interaktion behandelt.
        for _ in 0..<3 where !field.waitForExistence(timeout: 3) {
            app.tap()
        }
        XCTAssertTrue(field.exists, "Payload-Feld des Scanners fehlt (Kamera-Fallback nicht sichtbar)")
        return field
    }

    /// Gibt einen Anker-Payload in den Scanner-Fallback ein und übernimmt ihn.
    static func submitScannerPayload(_ payload: String, in app: XCUIApplication) {
        let field = openScannerPayloadField(in: app)
        replaceText(in: field, with: payload)
        let apply = app.buttons["Übernehmen"].firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: timeout), "Schaltfläche „Übernehmen“ fehlt")
        apply.tap()
    }
}

struct SetupError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}
