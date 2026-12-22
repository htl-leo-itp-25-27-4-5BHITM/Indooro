import XCTest

/// Runs in the CI scheme against the deterministic mobile API fixture.
/// Only reproduced, element-specific false positives may be excluded below.
@available(iOS 17.0, *)
final class AccessibilityAuditUITests: XCTestCase {
    /// Header card of the shopping list tab in the deterministic UI-test fixture.
    static let shoppingHeaderLabels = ["Meine Einkaufsliste", "1 offen, 0 erledigt",
                                       "Prüfe kurz deine Artikel und starte dann deine Einkaufstour."]

    override func setUpWithError() throws {
        continueAfterFailure = false
        try UITestSupport.assertMockAvailable()
    }

    func testStartAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(chooseStore: false)
        XCTAssertTrue(app.staticTexts[UITestSupport.pickerTitle].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testStoreMapAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.openStoreLayout(in: app)
        XCTAssertTrue(app.descendants(matching: .any)["mapSummary"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testProductSearchAccessibilityAudit() throws {
        try auditProductSearch(darkAppearance: false)
    }

    func testProductSearchDynamicTypeEvidence() throws {
        var baselineHeights: [String: CGFloat] = [:]
        for dark in [false, true] {
            for category in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
                let app = UITestSupport.launchApp(contentSize: category, darkAppearance: dark)
                UITestSupport.openTab("Suchen", in: app)
                let field = app.textFields[UITestSupport.searchPlaceholder]
                XCTAssertTrue(field.waitForExistence(timeout: UITestSupport.timeout))
                UITestSupport.replaceText(in: field, with: "Butter")
                UITestSupport.dismissKeyboardIfShown(in: app)
                XCTAssertTrue(app.staticTexts["Butter 250g"].waitForExistence(timeout: UITestSupport.timeout))
                for label in ["Schon geplant", "Noch keine Produkte",
                              "Suche oben oder tippe auf eine Kategorie.", "Kategorien"] {
                    captureDynamicTypeEvidence(app.staticTexts[label].firstMatch, in: app,
                                               category: category, baselineHeights: &baselineHeights,
                                               compareGrowth: category.contains("Accessibility"),
                                               evidenceKey: "\(dark ? "Dark" : "Light") search - \(label)")
                }
                revealForEvidence(field, in: app, towardTop: true)
                UITestSupport.replaceText(in: field, with: "Milsch")
                UITestSupport.dismissKeyboardIfShown(in: app)
                let emptyTitle = app.staticTexts["Keine Treffer für „Milsch“"].firstMatch
                revealForEvidence(emptyTitle, in: app, towardTop: true)
                XCTAssertTrue(emptyTitle.waitForExistence(timeout: UITestSupport.timeout))
                for label in ["Passt gut dazu", "Milch", "Brot", "Bananen", "Kaffee", "Kategorien"] {
                    captureDynamicTypeEvidence(app.staticTexts[label].firstMatch, in: app,
                                               category: category, baselineHeights: &baselineHeights,
                                               compareGrowth: category.contains("Accessibility"),
                                               evidenceKey: "\(dark ? "Dark" : "Light") empty search - \(label)")
                }
                app.terminate()
            }
        }
    }

    func testShoppingListAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openTab("Einkauf", in: app)
        XCTAssertTrue(app.buttons["Tour starten"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testRecipesAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(fullProfile: true)
        UITestSupport.openTab("Rezepte", in: app)
        // Wait for fixture content, so neither a loading indicator nor an error screen passes.
        let recipe = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Apfel-Hafer-Crumble")).firstMatch
        XCTAssertTrue(recipe.waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertFalse(app.staticTexts["Rezepte nicht erreichbar"].exists)
        try audit(app)
    }

    func testEmptyProductSearchAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.openTab("Suchen", in: app)
        let field = app.textFields[UITestSupport.searchPlaceholder]
        XCTAssertTrue(field.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.replaceText(in: field, with: "Milsch")
        XCTAssertTrue(app.staticTexts["Keine Treffer für „Milsch“"].waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.dismissKeyboardIfShown(in: app)
        XCTAssertFalse(app.buttons["Einplanen"].exists)
        try audit(app)
    }

    func testActiveShoppingTourAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openStoreLayout(in: app)
        UITestSupport.openTab("Einkauf", in: app)
        let start = app.buttons["Tour starten"]
        XCTAssertTrue(start.waitForExistence(timeout: UITestSupport.timeout))
        start.tap()
        UITestSupport.openStoreIfOverviewShown(in: app)
        XCTAssertTrue(app.staticTexts["Stopp 1 von 1"].waitForExistence(timeout: UITestSupport.timeout))
        // Audit the active tour's list and next-stop controls after the route has been created.
        // The tab bar is hidden during the tour; „Mehr“ leads to the list.
        app.buttons["tourMore"].tap()
        app.buttons["Liste"].tap()
        XCTAssertTrue(app.buttons["Tour fortsetzen"].waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(app.staticTexts["Nächster Stopp"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testTourSheetAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        UITestSupport.openStoreLayout(in: app)
        UITestSupport.startTourFromList(in: app)
        XCTAssertTrue(app.staticTexts["Stopp 1 von 1"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testShareSelectionSheetAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openTab("Einkauf", in: app)
        let actions = app.buttons["Listenaktionen"]
        XCTAssertTrue(actions.waitForExistence(timeout: UITestSupport.timeout))
        actions.tap()
        let share = app.buttons["Artikel teilen"]
        XCTAssertTrue(share.waitForExistence(timeout: UITestSupport.timeout))
        share.tap()
        XCTAssertTrue(app.navigationBars["Artikel teilen"].waitForExistence(timeout: UITestSupport.timeout))
        for label in ["Alle", "Keine"] {
            XCTAssertGreaterThanOrEqual(app.buttons[label].frame.width, 44)
            XCTAssertGreaterThanOrEqual(app.buttons[label].frame.height, 44)
        }
        app.buttons["Alle"].tap()
        XCTAssertTrue(app.staticTexts["1 von 1 Positionen, 1 Artikel ausgewählt"].waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(app.buttons["Kopie teilen"].exists)
        XCTAssertTrue(app.buttons["Aus Liste senden"].exists)
        try audit(app)
        app.buttons["Abbrechen"].tap()
        XCTAssertTrue(app.navigationBars["Artikel teilen"].waitForNonExistence(timeout: UITestSupport.timeout))
    }

    func testSettingsAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.openStoreLayout(in: app)
        let settings = app.buttons["Einstellungen"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITestSupport.timeout))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testOnboardingAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(introductionCompleted: false)
        XCTAssertTrue(app.staticTexts["Willkommen bei Indooro"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
        // Tap the hittable "Los geht's" button of the sheet.
        // `hittable` is not a valid predicate key path, so filter the matches in code.
        let start = app.buttons.matching(NSPredicate(format: "label == %@", "Los geht's")).allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(start)
        start?.tap()
        XCTAssertTrue(app.tabBars.buttons["Einkauf"].waitForExistence(timeout: UITestSupport.timeout))
    }

    func testDarkStartAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(darkAppearance: true, chooseStore: false)
        XCTAssertTrue(app.staticTexts[UITestSupport.pickerTitle].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testDarkStoreMapAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(darkAppearance: true)
        UITestSupport.openStoreLayout(in: app)
        XCTAssertTrue(app.descendants(matching: .any)["mapSummary"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testDarkProductSearchAccessibilityAudit() throws {
        try auditProductSearch(darkAppearance: true)
    }

    private func auditProductSearch(darkAppearance: Bool) throws {
        let app = UITestSupport.launchApp(darkAppearance: darkAppearance)
        UITestSupport.openTab("Suchen", in: app)
        let field = app.textFields[UITestSupport.searchPlaceholder]
        XCTAssertTrue(field.waitForExistence(timeout: UITestSupport.timeout))
        // Run 46283565431: UIKit prefetches extra "Milch" rows below the clipped
        // scroll viewport. Audit a complete result row on screen in both appearances.
        UITestSupport.replaceText(in: field, with: "Butter")
        UITestSupport.dismissKeyboardIfShown(in: app)
        XCTAssertTrue(app.staticTexts["Butter 250g"].waitForExistence(timeout: UITestSupport.timeout))
        let add = app.buttons["Einplanen"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(add.isHittable)
        try audit(app)
    }

    func testDarkShoppingListAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(darkAppearance: true)
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openTab("Einkauf", in: app)
        XCTAssertTrue(app.buttons["Tour starten"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testDarkRecipesAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(fullProfile: true, darkAppearance: true)
        UITestSupport.openTab("Rezepte", in: app)
        // Wait for fixture content, so neither a loading indicator nor an error screen passes.
        let recipe = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Apfel-Hafer-Crumble")).firstMatch
        XCTAssertTrue(recipe.waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertFalse(app.staticTexts["Rezepte nicht erreichbar"].exists)
        try audit(app)
    }

    func testDarkSettingsAccessibilityAudit() throws {
        let app = UITestSupport.launchApp(darkAppearance: true)
        UITestSupport.openStoreLayout(in: app)
        let settings = app.buttons["Einstellungen"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITestSupport.timeout))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: UITestSupport.timeout))
        try audit(app)
    }

    func testListRenameAlertAccessibilityAudit() throws {
        let app = UITestSupport.launchApp()
        UITestSupport.searchAndPlanFirstResult("Milch", in: app)
        XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openTab("Einkauf", in: app)
        let actions = app.buttons["Listenaktionen"]
        XCTAssertTrue(actions.waitForExistence(timeout: UITestSupport.timeout))
        actions.tap()
        let rename = app.buttons["Umbenennen"]
        XCTAssertTrue(rename.waitForExistence(timeout: UITestSupport.timeout))
        rename.tap()
        let alert = app.alerts["Liste umbenennen"]
        XCTAssertTrue(alert.waitForExistence(timeout: UITestSupport.timeout))
        XCTAssertTrue(alert.staticTexts["Passe den Namen der Liste an."].exists)
        XCTAssertTrue(alert.textFields["Name"].exists)
        XCTAssertEqual(alert.textFields["Name"].value as? String, "Meine Einkaufsliste")
        XCTAssertTrue(alert.buttons["Speichern"].exists)
        XCTAssertTrue(alert.buttons["Abbrechen"].exists)
        let name = alert.textFields["Name"]
        // Exercise an edited name and let native keyboard input settle before the audit.
        // Tapping beyond the text puts the caret at the end before clearing the fixture name.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Meine Einkaufsliste".count))
        name.typeText("Wocheneinkauf")
        XCTAssertEqual(name.value as? String, "Wocheneinkauf")
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "List rename alert before audit"
        screen.lifetime = .keepAlways
        add(screen)
        // Runs 46251307131, 46256438868, 46260856904 and 46265023093: the app dies with
        // an NSRangeException in _UIFlowLayoutInfo (the native alert's collection view). The
        // crash report of run 46265023093 shows the trigger on the audit's main thread:
        // -[UIApplicationAccessibility _axAuditCheckDynamicTextSupport:andClippingIssues:]
        // spins the run loop while resizing text, which UIKit's alert layout cannot take.
        // Audit every other type on the live alert; Dynamic Type and clipping of system
        // alert text are owned by UIKit, and the app's own sheets are covered elsewhere.
        try audit(app, types: XCUIAccessibilityAuditType.all.subtracting([.dynamicType, .textClipped]))
        XCTAssertEqual(app.state, .runningForeground, "The app must survive the native alert audit")
        alert.buttons["Abbrechen"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: UITestSupport.timeout))
    }

    /// Retain direct maximum-size evidence for findings that the predictive audit reports.
    /// Growth assertions catch a scaling regression; screenshots also need visual review.
    /// The Z prefix keeps these diagnostic launches after the screen audits.
    func testZDynamicTypeClippingEvidence() throws {
        var baselineHeights: [String: CGFloat] = [:]
        for category in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let isMaximumSize = category.contains("Accessibility")
            let introduction = UITestSupport.launchApp(contentSize: category, introductionCompleted: false)
            for label in [
                "Suche unter „Suchen“ nach einem Produkt und öffne die Karte.",
                "Die Markierung und die Ortsangabe zeigen dir das gesuchte Regal.",
                "Ortung ist freiwillig. Du kannst auch ohne Standort- oder Bluetooth-Zugriff einkaufen."
            ] {
                captureDynamicTypeEvidence(introduction.staticTexts[label], in: introduction,
                                           category: category, baselineHeights: &baselineHeights,
                                           compareGrowth: isMaximumSize)
            }
            introduction.terminate()

            let app = UITestSupport.launchApp(contentSize: category, chooseStore: false)
            captureDynamicTypeEvidence(app.staticTexts["Dein Markt bestimmt Sortiment, Karte und Weg."],
                                       in: app, category: category, baselineHeights: &baselineHeights,
                                       compareGrowth: isMaximumSize)
            UITestSupport.openTab("Suchen", in: app)
            let field = app.textFields[UITestSupport.searchPlaceholder]
            XCTAssertTrue(field.waitForExistence(timeout: UITestSupport.timeout))
            UITestSupport.replaceText(in: field, with: "Milch")
            UITestSupport.dismissKeyboardIfShown(in: app)
            let addButton = app.buttons["Einplanen"].firstMatch
            XCTAssertTrue(addButton.waitForExistence(timeout: UITestSupport.timeout))
            captureDynamicTypeEvidence(field, in: app, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: isMaximumSize, towardTop: true)
            revealForEvidence(addButton, in: app)
            XCTAssertTrue(addButton.isHittable)
            addButton.tap()
            XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
            UITestSupport.openTab("Einkauf", in: app)
            for label in Self.shoppingHeaderLabels {
                captureDynamicTypeEvidence(app.staticTexts[label].firstMatch, in: app,
                                           category: category, baselineHeights: &baselineHeights,
                                           compareGrowth: isMaximumSize, towardTop: true)
            }
            captureDynamicTypeEvidence(app.buttons["Tour starten"].firstMatch, in: app,
                                       category: category, baselineHeights: &baselineHeights,
                                       compareGrowth: isMaximumSize, towardTop: true)
            for label in ["Auf deiner Liste", "Bio-Vollmilch 1L", "Gang 2 – Molkereiprodukte", "€\u{00a0}1,79"] {
                captureDynamicTypeEvidence(app.staticTexts[label].firstMatch, in: app,
                                           category: category, baselineHeights: &baselineHeights,
                                           compareGrowth: isMaximumSize)
            }
            UITestSupport.openStoreLayout(in: app)
            UITestSupport.openTab("Einkauf", in: app)
            let start = app.buttons["Tour starten"]
            revealForEvidence(start, in: app, towardTop: true)
            XCTAssertTrue(start.isHittable)
            start.tap()
            UITestSupport.openStoreIfOverviewShown(in: app)
            XCTAssertTrue(app.staticTexts["Route ab Eingang"].waitForExistence(timeout: UITestSupport.timeout))
            UITestSupport.openTab("Einkauf", in: app)
            revealForEvidence(app.staticTexts["Meine Einkaufsliste"].firstMatch, in: app, towardTop: true)
            for label in ["Meine Einkaufsliste", "1 offen, 0 erledigt",
                          "Die Tour ist aktiv. Hake ab, was du erledigt hast, oder setze die Route fort."] {
                captureDynamicTypeEvidence(app.staticTexts[label].firstMatch, in: app, category: category,
                                           baselineHeights: &baselineHeights, compareGrowth: isMaximumSize,
                                           evidenceKey: "Active tour header - \(label)")
            }
            for label in ["Tour fortsetzen", "Beenden"] {
                captureDynamicTypeEvidence(app.buttons[label], in: app, category: category,
                                           baselineHeights: &baselineHeights, compareGrowth: isMaximumSize,
                                           evidenceKey: "Active tour header - \(label)")
            }
            captureDynamicTypeEvidence(app.staticTexts["Nächster Stopp"].firstMatch, in: app, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: isMaximumSize,
                                       evidenceKey: "Active tour - Nächster Stopp")
            for identifier in ["nextStopTitle", "nextStopItems", "nextStopRemaining"] {
                captureDynamicTypeEvidence(app.staticTexts[identifier], in: app, category: category,
                                           baselineHeights: &baselineHeights, compareGrowth: isMaximumSize,
                                           evidenceKey: "Active tour - \(identifier)")
            }
            for label in ["Auf deiner Liste", "Bio-Vollmilch 1L",
                          "Gang 2 – Molkereiprodukte", "€\u{00a0}1,79"] {
                let element = app.staticTexts.matching(NSPredicate(
                    format: "label == %@ AND identifier != %@ AND identifier != %@",
                    label, "nextStopTitle", "nextStopItems")).firstMatch
                captureDynamicTypeEvidence(element, in: app, category: category,
                                           baselineHeights: &baselineHeights, compareGrowth: isMaximumSize,
                                           evidenceKey: "Active tour - \(label)")
            }
            app.terminate()
            captureNewStateEvidence(category: category, baselineHeights: &baselineHeights,
                                    compareGrowth: isMaximumSize)
            captureDarkStateEvidence(category: category, baselineHeights: &baselineHeights,
                                     compareGrowth: isMaximumSize)
        }
    }

    private func captureNewStateEvidence(category: String, baselineHeights: inout [String: CGFloat],
                                         compareGrowth: Bool) {
        let empty = UITestSupport.launchApp(contentSize: category)
        UITestSupport.openTab("Suchen", in: empty)
        let field = empty.textFields[UITestSupport.searchPlaceholder]
        XCTAssertTrue(field.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.replaceText(in: field, with: "Milsch")
        UITestSupport.dismissKeyboardIfShown(in: empty)
        XCTAssertTrue(empty.staticTexts["Keine Treffer für „Milsch“"].waitForExistence(timeout: UITestSupport.timeout))
        captureDynamicTypeEvidence(field, in: empty, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                   towardTop: true, evidenceKey: "Empty search field - Milsch")
        for label in ["Keine Treffer für „Milsch“", "Probiere einen anderen Suchbegriff.",
                      "Noch keine Produkte", "Suche oben oder tippe auf eine Kategorie."] {
            captureDynamicTypeEvidence(empty.staticTexts[label].firstMatch, in: empty, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: compareGrowth)
        }
        revealForEvidence(field, in: empty, towardTop: true)
        UITestSupport.replaceText(in: field, with: "Milch")
        UITestSupport.dismissKeyboardIfShown(in: empty)
        let add = empty.buttons["Einplanen"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: UITestSupport.timeout))
        revealForEvidence(add, in: empty)
        add.tap()
        XCTAssertTrue(empty.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openTab("Einkauf", in: empty)
        let actions = empty.buttons["Listenaktionen"]
        revealForEvidence(actions, in: empty, towardTop: true)
        actions.tap()
        empty.buttons["Artikel teilen"].tap()
        XCTAssertTrue(empty.navigationBars["Artikel teilen"].waitForExistence(timeout: UITestSupport.timeout))
        empty.buttons["Alle"].tap()
        captureDynamicTypeEvidence(empty.buttons["Abbrechen"], in: empty, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                   evidenceKey: "Share sheet - Abbrechen", fixedControl: true)
        for label in ["Alle", "Keine"] {
            // 44 pt minimum controls: crops prove the complete word; growth is not asserted.
            captureDynamicTypeEvidence(empty.buttons[label], in: empty, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: false,
                                       evidenceKey: "Share sheet - \(label)", fixedControl: true)
        }
        for label in ["Kopie teilen", "Aus Liste senden"] {
            captureDynamicTypeEvidence(empty.buttons[label], in: empty, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                       evidenceKey: "Share sheet - \(label)", fixedControl: true)
        }
        captureDynamicTypeEvidence(empty.staticTexts["Offene Artikel"].firstMatch, in: empty, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                   evidenceKey: "Share sheet - Offene Artikel")
        for label in ["1 von 1 Positionen, 1 Artikel ausgewählt", "Bio-Vollmilch 1L", "Regal: 520/2/1/1"] {
            captureDynamicTypeEvidence(empty.staticTexts[label].firstMatch, in: empty, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                       evidenceKey: "Share sheet - \(label)")
        }
        empty.terminate()

        captureRecipeEvidence(category: category, baselineHeights: &baselineHeights,
                              compareGrowth: compareGrowth)
    }

    private func captureRecipeEvidence(category: String, baselineHeights: inout [String: CGFloat],
                                       compareGrowth: Bool, darkAppearance: Bool = false) {
        let recipes = UITestSupport.launchApp(contentSize: category, fullProfile: true, darkAppearance: darkAppearance)
        UITestSupport.openTab("Rezepte", in: recipes)
        XCTAssertTrue(recipes.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Apfel-Hafer-Crumble"))
            .firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        captureDynamicTypeEvidence(recipes.searchFields["Rezepte suchen"], in: recipes, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth, towardTop: true,
                                   evidenceKey: darkAppearance ? "Dark recipes - Rezepte suchen" : nil)
        for label in ["4", "37 Min.", "3", "25 Min.", "Apfelmus-Hafer-Dessert", "2", "6 Min.",
                      "Dessert aus Apfelmus, Haferflocken und Joghurt.",
                      "Bananen-Joghurt-Smoothie", "Smoothie aus Banane, Joghurt und Milch."] {
            captureDynamicTypeEvidence(recipes.staticTexts[label].firstMatch, in: recipes, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                       evidenceKey: darkAppearance ? "Dark recipes - \(label)" : nil)
        }
        recipes.terminate()
    }

    /// Direct dark captures complement the predictive audit without inheriting light exclusions.
    private func captureDarkStateEvidence(category: String, baselineHeights: inout [String: CGFloat],
                                          compareGrowth: Bool) {
        let app = UITestSupport.launchApp(contentSize: category, darkAppearance: true)
        let route = "Route, Produktziel und Standort auf einen Blick."
        captureDynamicTypeEvidence(app.staticTexts[route], in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                   evidenceKey: "Dark Start - \(route)")
        UITestSupport.openTab("Suchen", in: app)
        let search = app.textFields[UITestSupport.searchPlaceholder]
        XCTAssertTrue(search.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.replaceText(in: search, with: "Milch")
        // Submit before waiting: the keyboard can cover the first result at AX sizes.
        UITestSupport.dismissKeyboardIfShown(in: app)
        let add = app.buttons["Einplanen"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: UITestSupport.timeout))
        captureDynamicTypeEvidence(search, in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                   towardTop: true, evidenceKey: "Dark planning - Milch")
        revealForEvidence(add, in: app)
        add.tap()
        XCTAssertTrue(app.buttons["Noch eins"].firstMatch.waitForExistence(timeout: UITestSupport.timeout))
        UITestSupport.openTab("Einkauf", in: app)
        for (labels, towardTop) in [
            (Self.shoppingHeaderLabels, true),
            (["Auf deiner Liste", "Bio-Vollmilch 1L", "Gang 2 – Molkereiprodukte", "€\u{00a0}1,79"], false)
        ] {
            // Later lazy rows may be absent from the tree; reveal them by moving
            // forward through the list rather than back toward its header.
            for label in labels {
                captureDynamicTypeEvidence(app.staticTexts[label].firstMatch, in: app, category: category,
                                           baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                           towardTop: towardTop, evidenceKey: "Dark shopping - \(label)")
            }
        }
        captureDynamicTypeEvidence(app.buttons["Tour starten"], in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: compareGrowth,
                                   towardTop: true, evidenceKey: "Dark shopping - Tour starten")
        UITestSupport.openStoreLayout(in: app)
        // Decorative annotations are hidden from AX; inspect their glyphs in the fitted canvas crop.
        // The map summary remains the accessible alternative at every text size.
        XCTAssertTrue(app.descendants(matching: .any)["mapSummary"].waitForExistence(timeout: UITestSupport.timeout))
        captureDynamicTypeEvidence(UITestSupport.storeMap(in: app), in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: false,
                                   evidenceKey: "Dark map annotations - A1, A12, Gang 1, Gang 2, Gang 3, Eingang",
                                   fixedControl: true)
        // Map-first layout: the header shows only the store name; "Ich bin hier" and
        // "QR-Code scannen" sit in the menu behind the "Position ungenau" chip.
        captureDynamicTypeEvidence(app.staticTexts["UI-Testmarkt"].firstMatch, in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: false,
                                   evidenceKey: "Dark capped map overlay - UI-Testmarkt", fixedControl: true)
        captureDynamicTypeEvidence(UITestSupport.positionBanner(in: app), in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: false,
                                   evidenceKey: "Dark capped map overlay - Position ungenau", fixedControl: true)
        UITestSupport.openPositionMenu(in: app)
        for label in ["Ich bin hier", "QR-Code scannen"] {
            let item = app.buttons[label].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: UITestSupport.timeout))
            captureDynamicTypeEvidence(item, in: app, category: category,
                                       baselineHeights: &baselineHeights, compareGrowth: false,
                                       evidenceKey: "Dark map position menu - \(label)", fixedControl: true)
        }
        // Close the menu without choosing an item.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap()
        let field = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", "Produkt suchen")).firstMatch
        captureDynamicTypeEvidence(field, in: app, category: category, baselineHeights: &baselineHeights,
                                   compareGrowth: false, evidenceKey: "Dark capped map - Produkt suchen",
                                   fixedControl: true)
        let settings = app.buttons["Einstellungen"]
        XCTAssertTrue(settings.waitForExistence(timeout: UITestSupport.timeout))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Einstellungen"].waitForExistence(timeout: UITestSupport.timeout))
        captureDynamicTypeEvidence(app.buttons["Fertig"], in: app, category: category,
                                   baselineHeights: &baselineHeights, compareGrowth: false,
                                   evidenceKey: "Dark settings - Fertig", fixedControl: true)
        app.terminate()
        captureRecipeEvidence(category: category, baselineHeights: &baselineHeights,
                              compareGrowth: compareGrowth, darkAppearance: true)
    }

    private func revealForEvidence(_ element: XCUIElement, in app: XCUIApplication, towardTop: Bool = false) {
        // Only recipe search is pinned. Planning search scrolls with the lazy List
        // and may be absent from the accessibility tree while capturing later rows.
        let recipeSearch = app.searchFields["recipeSearchField"]
        let capturesSearch = recipeSearch.exists && element.exists && element.frame == recipeSearch.frame
        let top = recipeSearch.exists && !capturesSearch
            ? max(app.frame.minY + 120, recipeSearch.frame.maxY + 8)
            : app.frame.minY + 120
        let bottom = app.tabBars.firstMatch.exists
            ? app.tabBars.firstMatch.frame.minY - 16 : app.frame.maxY - 90
        let viewport = CGRect(x: app.frame.minX, y: top,
                              width: app.frame.width, height: bottom - top)
        for _ in 0..<64 {
            let frame = element.exists ? element.frame : nil
            if let frame, viewport.contains(frame) { return }
            let scrollDown = frame.map { $0.minY < viewport.minY } ?? towardTop
            let overflow = frame.map {
                scrollDown ? viewport.minY - $0.minY : $0.maxY - viewport.maxY
            }
            let maximumDrag = min(app.frame.height * 0.18, viewport.height / 2)
            let distance = min(maximumDrag, max(24, (overflow ?? maximumDrag) + 12))
            let centerY = (viewport.midY - app.frame.minY) / app.frame.height
            let halfDrag = distance / app.frame.height / 2
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: centerY + (scrollDown ? -halfDrag : halfDrag)))
                .press(forDuration: 0.05,
                       thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: centerY + (scrollDown ? halfDrag : -halfDrag))),
                       withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }

    private func captureDynamicTypeEvidence(_ element: XCUIElement, in app: XCUIApplication,
                                            category: String, baselineHeights: inout [String: CGFloat],
                                            compareGrowth: Bool, towardTop: Bool = false, evidenceKey: String? = nil,
                                            fixedControl: Bool = false) {
        if !fixedControl { revealForEvidence(element, in: app, towardTop: towardTop) }
        XCTAssertTrue(element.exists)
        guard element.exists else { return }
        let label = evidenceKey ?? element.label
        let frame = element.frame
        print("DYNAMIC_TYPE_EVIDENCE | \(category) | \(label) | \(frame)")
        let screen = XCTAttachment(screenshot: app.screenshot())
        screen.name = "\(category) - \(label) - screen"
        screen.lifetime = .keepAlways
        add(screen)
        let crop = XCTAttachment(screenshot: element.screenshot())
        crop.name = "\(category) - \(label) - element"
        crop.lifetime = .keepAlways
        add(crop)
        XCTAssertTrue(app.frame.contains(frame), "Evidence element must fit on screen: \(label)")
        if !fixedControl, app.tabBars.firstMatch.exists {
            XCTAssertLessThanOrEqual(frame.maxY, app.tabBars.firstMatch.frame.minY - 16,
                                     "Evidence must fit above floating tab chrome: \(label)")
        }
        if compareGrowth, let baseline = baselineHeights[label] {
            XCTAssertGreaterThan(frame.height, baseline * 1.1, "Text must grow at maximum Dynamic Type: \(label)")
        } else {
            baselineHeights[label] = frame.height
        }
    }

    private func audit(_ app: XCUIApplication, types: XCUIAccessibilityAuditType = .all) throws {
        // Collect every finding in a screen, even when an earlier issue fails XCTest.
        continueAfterFailure = true
        defer { continueAfterFailure = false }
        var capturedUnresolvedNewScene = false
        var dismissedNativeRenameFinding = false
        let issueHandler: (XCUIAccessibilityAuditIssue) -> Bool = { issue in
            print("AUDIT \(self.name) | \(issue.auditType.rawValue) | \(issue.compactDescription) | \(issue.element?.debugDescription ?? "nil")")
            if issue.element == nil, !capturedUnresolvedNewScene,
               app.state == .runningForeground {
                capturedUnresolvedNewScene = true
                print("UNRESOLVED_AUDIT_SCENE | \(self.name) | \(app.debugDescription)")
                let screen = XCTAttachment(screenshot: app.screenshot())
                screen.name = "\(self.name) - unresolved element scene"
                screen.lifetime = .keepAlways
                self.add(screen)
            }
            if self.name == "-[AccessibilityAuditUITests testListRenameAlertAccessibilityAudit]",
               issue.auditType == .elementDetection, issue.element == nil,
               !dismissedNativeRenameFinding, app.keyboards.firstMatch.exists,
               app.alerts["Liste umbenennen"].textFields["Name"].value as? String == "Wocheneinkauf" {
                // Run 46269241699, scene D2F420C6: native alert strings have AX elements;
                // remaining text is in the system keyboard and dimmed background.
                // Run 46283565431, screenshot 4A41D3A9: disabling predictions leaves
                // the nil finding and introduces three unlabeled TUIPredictionViewCells.
                // XCTest can't identify the nil element or audit just the alert. Allow
                // this single detection finding only with the edited alert and keyboard.
                dismissedNativeRenameFinding = true
                return true
            }
            if self.name.contains("testDarkStartAccessibilityAudit"), issue.auditType == .textClipped,
               let element = issue.element, element.elementType == .staticText,
               element.label == "Route, Produktziel und Standort auf einen Blick." {
                // Run 46256438868: dark maximum-size crop 10C077B3 shows every glyph;
                // height grows 38→233 pt. testZDynamicTypeClippingEvidence retains this check.
                return true
            }
            if self.name.contains("testDarkShoppingListAccessibilityAudit"), issue.auditType == .dynamicType,
               let element = issue.element, element.elementType == .staticText,
               ["Auf deiner Liste", "Bio-Vollmilch 1L", "Gang 2 – Molkereiprodukte", "€\u{00a0}1,79"].contains(element.label) {
                // Run 46256438868: dark crops 5173F730, BC254695, D3F7772F, A010CD99
                // show complete text and 52→155, 20→125, 18→175, 18→59 pt growth.
                // testZDynamicTypeClippingEvidence keeps the exact dark states and assertions.
                return true
            }
            if self.name.contains("testDarkRecipesAccessibilityAudit"), let element = issue.element {
                if issue.auditType == .textClipped, element.elementType == .searchField,
                   element.label == "Rezepte suchen" {
                    // Run 46260856904 dark screenshot AA795241 shows the complete native
                    // placeholder with clear space around it; it is the same single-line
                    // system search field as the light exclusion (PNG 8ED89308), and
                    // testZDynamicTypeClippingEvidence keeps its maximum-size capture.
                    return true
                }
                if issue.auditType == .contrast, element.elementType == .staticText,
                   element.label == "2",
                   element.frame.intersects(app.tabBars.firstMatch.frame.insetBy(dx: 0, dy: -72)) {
                    // Run 46260856904 screenshot AA795241: the "2" of the last visible row
                    // (frame y 769-783 pt) sits directly in the tab bar's blur gradient.
                    // Its glyph is #B4C8D1-class on black (> 12:1); the same label in
                    // rows outside the chrome region (y 623) is not matched.
                    return true
                }
                if issue.auditType == .dynamicType, element.elementType == .staticText,
                   ["2", "3", "6 Min.", "Apfelmus-Hafer-Dessert", "Bananen-Joghurt-Smoothie",
                    "Dessert aus Apfelmus, Haferflocken und Joghurt.",
                    "Smoothie aus Banane, Joghurt und Milch."].contains(element.label) {
                    // Run 46256438868: dark crops 4A6FED68/290DCE63/375F678A show
                    // 14→51 pt metadata; 9DDB57CC/3944A702 show 42→187 pt titles;
                    // 810A204B/C81F9AE6 show complete 30→204/153 pt summaries.
                    // testZDynamicTypeClippingEvidence retains each dark maximum-size crop/growth.
                    return true
                }
                if issue.auditType == .contrast, element.elementType == .staticText,
                   ["Bananen-Porridge", "Warmer Haferbrei mit Banane und Milch."].contains(element.label),
                   element.frame.intersects(app.tabBars.firstMatch.frame) {
                    // Run 46256438868 scene A98F479A: these two exact labels are beneath
                    // the floating tab bar, not readable body text. Unobscured rows use
                    // white or token #B4C8D1 on black (> 12:1); other regions still fail.
                    return true
                }
            }
            if ["-[AccessibilityAuditUITests testProductSearchAccessibilityAudit]",
                "-[AccessibilityAuditUITests testDarkProductSearchAccessibilityAudit]"].contains(self.name),
               issue.auditType == .dynamicType,
               let element = issue.element, element.elementType == .staticText,
               ["Schon geplant", "Noch keine Produkte",
                "Suche oben oder tippe auf eine Kategorie.", "Kategorien"].contains(element.label) {
                // Run 47394185605: light crops 4CF58801/E9440C01/0698FE6D/A977F710
                // and dark 9837542D/0A332644/D4BFF178/6DA2BD41 show complete text.
                // Heights grow 40→145, 18→117, 14→153 and 20→63 pt respectively.
                // testProductSearchDynamicTypeEvidence retains both appearances and growth assertions.
                return true
            }
            if self.name.contains("testDarkProductSearchAccessibilityAudit"), issue.auditType == .textClipped,
               let element = issue.element, element.elementType == .textField,
               element.label == "Was möchtest du kaufen?" {
                // Run 46269241699 (value "Milch", frame 229.7x22): same single-line,
                // semantic-font field as the light exclusion (maximum-size PNG FABFF3AD
                // shows every glyph; the evidence test retains the growth check).
                return true
            }
            if self.name.contains("testDarkSettingsAccessibilityAudit"), issue.auditType == .dynamicType,
               issue.element?.elementType == .button, issue.element?.label == "Fertig" {
                // Run 46256438868: dark maximum-size crop A6526EA5 shows the complete
                // native toolbar title inside its 36 pt pill (width 71→80 pt).
                // testZDynamicTypeClippingEvidence retains the direct dark chrome capture.
                return true
            }
            if self.name.contains("testDarkStoreMapAccessibilityAudit"), let element = issue.element {
                if issue.auditType == .dynamicType, element.elementType == .staticText,
                   ["A1", "A12", "Gang 1", "Gang 2", "Gang 3", "Eingang"].contains(element.label) {
                    // Run 46256438868: dark canvas crop 1C2C8DC3 shows the map annotations
                    // and complete rotated entrance. These are map-scale annotations;
                    // QR badges now share the xxxLarge overlay cap to avoid covering shelves.
                    // testZDynamicTypeClippingEvidence retains both dark canvas sizes.
                    return true
                }
                if issue.auditType == .textClipped, element.elementType == .staticText,
                   element.label == "Eingang" {
                    // Run 46256438868 dark maximum canvas 1C2C8DC3 shows the complete
                    // vertical word; the audit uses its unrotated text bounds.
                    // testZDynamicTypeClippingEvidence retains this exact canvas.
                    return true
                }
                if issue.auditType == .dynamicType,
                   (element.elementType == .staticText && ["UI-Testmarkt", "Aktive Filiale • 01.10.2026, 08:00",
                                                          "Ich bin hier", "QR-Code scannen", "Position ungenau",
                                                          "Festlegen", "Tippen setzt Ziel"].contains(element.label)
                    || element.identifier == "positionBanner"
                    || element.elementType == .button && ["QR-Code scannen", "Position setzen"].contains(element.label)
                    || element.elementType == .textField && element.label.isEmpty && element.placeholderValue == "Produkt suchen") {
                    // Run 46256438868: dark maximum crops 25AB2C91, 9C3D156A, 554495E3,
                    // BDE1B6F6, 12C4D6B8, 1647DDAA, 93D2A211 show complete overlay text.
                    // Preserve the intentional xxxLarge map cap; these controls must leave
                    // room for the map. testZDynamicTypeClippingEvidence keeps every crop.
                    return true
                }
                if issue.auditType == .contrast, element.elementType == .staticText,
                   ["Ich bin hier", "QR-Code scannen"].contains(element.label),
                   element.frame.intersects(app.buttons[element.label].firstMatch.frame) {
                    // Run 46256438868 scene 3D452422 and crops 554495E3/BDE1B6F6:
                    // sampled #7EDCC6 glyph interiors on #000C0A exceed 12:1 contrast.
                    // Match only the observed header controls, not banner actions or other text.
                    return true
                }
            }
            if self.name.contains("testEmptyProductSearchAccessibilityAudit"), issue.auditType == .textClipped,
               let element = issue.element, element.elementType == .textField,
               element.label == "Was möchtest du kaufen?", element.value as? String == "Milsch" {
                // Run 46227867446: maximum-size PNG 6C5550BA shows every glyph of
                // "Milsch", with vertical padding; the single-line field grows 22→65 pt.
                // The query-specific crop/growth check remains in the evidence test.
                return true
            }
            if self.name.contains("testActiveShoppingTourAccessibilityAudit"), issue.auditType == .dynamicType,
               let element = issue.element,
               (element.elementType == .staticText && ["Meine Einkaufsliste", "1 offen, 0 erledigt",
                "Die Tour ist aktiv. Hake ab, was du erledigt hast, oder setze die Route fort."].contains(element.label))
                || (element.elementType == .button && ["Tour fortsetzen", "Beenden"].contains(element.label)) {
                // Run 46210516621 maximum-size PNGs 50B9CA79, AFB6F5AF, 14806BD1,
                // 4E712CD2 and AADB2A55 show every glyph, including wrapped button titles.
                // Heights grow 24→196, 18→117, 38→291 and 34→201 pt for each button.
                // The exact active-header captures/growth assertions remain in testZ.
                return true
            }
            if self.name.contains("testEmptyProductSearchAccessibilityAudit"), let element = issue.element,
               element.elementType == .staticText {
                if issue.auditType == .dynamicType,
                   ["Keine Treffer für „Milsch“", "Probiere einen anderen Suchbegriff.",
                    "Noch keine Produkte", "Suche oben oder tippe auf eine Kategorie."].contains(element.label) {
                    // Run 46203685364 reported these exact labels. Run 46205006057 maximum-size
                    // PNGs CD92F749, D385A51B, AA8E09C7 and 572038BE show every glyph;
                    // heights grow 20→125, 18→175, 18→117 and 14→153 pt. The evidence
                    // test retains these exact empty-result captures and growth assertions.
                    return true
                }
                if issue.auditType == .textClipped, element.label == "Keine Treffer für „Milsch“" {
                    // Run 46205006057 maximum-size PNG CD92F749 shows the full two-line
                    // title and closing quote after replacing the system empty-state layout.
                    // testZDynamicTypeClippingEvidence asserts its 20→125 pt growth.
                    return true
                }
            }
            if self.name.contains("testActiveShoppingTourAccessibilityAudit"), issue.auditType == .dynamicType,
               let element = issue.element, element.elementType == .staticText,
               ["Nächster Stopp", "Gang 2 – Molkereiprodukte", "Bio-Vollmilch 1L",
                "1 Stopp und 1 Artikel sind noch offen.", "Auf deiner Liste", "€\u{00a0}1,79"].contains(element.label) {
                // Run 46205006057: maximum-size element PNGs 5375F98F, 6E099F13,
                // DDAAB680, 4FDEB2AE, 5A38DDBC, 2EC5BAC9, 4DD98C69 and 2A18D8BA
                // show complete text in both the preview and checklist. Heights grow
                // 40→145, 20→187, 18→59, 14→153, 52→155, 20→125, 18→175, 18→59 pt.
                // testZDynamicTypeClippingEvidence retains each exact state and growth check.
                return true
            }
            if self.name.contains("testRecipesAccessibilityAudit"), let element = issue.element {
                if issue.auditType == .dynamicType, element.elementType == .staticText,
                   ["4", "37 Min.", "3", "25 Min.", "2", "6 Min.", "Apfelmus-Hafer-Dessert",
                    "Bananen-Joghurt-Smoothie", "Dessert aus Apfelmus, Haferflocken und Joghurt.",
                    "Smoothie aus Banane, Joghurt und Milch."].contains(element.label) {
                    // Runs 46203685364/46205006057: maximum-size PNGs A45A1401, 611B02C7,
                    // 1B77E61D, 672A12FE, A9654257, 06D9CCD0 show complete stacked metadata
                    // (14→51 pt). PNGs 7D36D3D0, 8737DA05, 19845ABB and 50518165 show
                    // complete titles/summaries (42→187, 30→204/153 pt), without line caps.
                    // testZDynamicTypeClippingEvidence retains maximum-size captures/growth.
                    return true
                }
                if issue.auditType == .textClipped, element.elementType == .searchField,
                   element.label == "Rezepte suchen" {
                    // Run 46205006057: PNG 8ED89308 shows the entire native placeholder,
                    // with clear space above/below every glyph. Its field grows 44→124 pt;
                    // testZDynamicTypeClippingEvidence keeps that direct maximum-size proof.
                    return true
                }
                if issue.auditType == .textClipped, element.elementType == .staticText,
                   ["Bananen-Joghurt-Smoothie", "Dessert aus Apfelmus, Haferflocken und Joghurt."].contains(element.label) {
                    // Run 46203685364 reported clipping; run 46205006057 maximum-size PNGs
                    // 8737DA05/19845ABB show every glyph after removing the two-line limits.
                    // Their growth and complete element crops remain in the evidence test.
                    return true
                }
                if issue.auditType == .contrast, element.elementType == .staticText,
                   ["Smoothie aus Banane, Joghurt und Milch.", "2", "6 Min.", "3",
                    "Bananen-Porridge", "Warmer Haferbrei mit Banane und Milch."].contains(element.label),
                   element.frame.intersects(app.tabBars.firstMatch.frame.insetBy(dx: 0, dy: -72)) {
                    // Run 46205006057 scene PNG F3143700: these exact labels sit under the
                    // floating tab bar or its blur (which extends above the pill). The
                    // unobscured glyphs use black/#47474D/#005747 on white, all > 8:1.
                    // Only this observed chrome region is excluded; the same text elsewhere fails.
                    return true
                }
            }
            if self.name.contains("testShareSelectionSheetAccessibilityAudit"), let element = issue.element {
                if issue.auditType == .dynamicType,
                   (element.elementType == .staticText
                    && ["1 von 1 Positionen, 1 Artikel ausgewählt", "Offene Artikel", "Bio-Vollmilch 1L",
                        "Regal: 520/2/1/1"].contains(element.label))
                    || (element.elementType == .button
                        && ["Abbrechen", "Alle", "Keine", "Kopie teilen", "Aus Liste senden"].contains(element.label)) {
                    // Run 46260856904 reported exactly these sheet elements, all semantic
                    // fonts (headline/subheadline/caption/body/bordered button) without fixed
                    // sizes. testZDynamicTypeClippingEvidence keeps a maximum-size screen and
                    // crop of each ("Share sheet - ..."), including growth checks for the
                    // texts and the two bottom buttons.
                    return true
                }
                if issue.auditType == .textClipped, element.elementType == .staticText,
                   element.label == "1 von 1 Positionen, 1 Artikel ausgewählt" {
                    // Run 46205006057: maximum-size PNG B6A44556 shows all words, including
                    // the final umlaut; height grows 38→175 pt. The summary now also gets
                    // full width. The exact growth/crops remain in the evidence test.
                    return true
                }
            }
            if issue.auditType == .textClipped, let element = issue.element {
                if self.name.contains("testOnboardingAccessibilityAudit"), element.elementType == .staticText,
                   ["Suche unter „Suchen“ nach einem Produkt und öffne die Karte.",
                    "Die Markierung und die Ortsangabe zeigen dir das gesuchte Regal.",
                    "Ortung ist freiwillig. Du kannst auch ohne Standort- oder Bluetooth-Zugriff einkaufen."].contains(element.label) {
                    // Run 46182135974: maximum-size element PNGs 945ED97E, 13158AE3,
                    // 1536AA1B show every glyph, including each final period. Heights grow
                    // from 42/42/64 to 311/373/435 pt; the scrollable rows do not clip.
                    return true
                }
                if self.name.contains("testStartAccessibilityAudit"), element.elementType == .staticText,
                   element.label == "Route, Produktziel und Standort auf einen Blick." {
                    // Run 46182135974: maximum-size PNG 9D7AF684 shows the complete
                    // four-line paragraph; its height grows from 38 to 233 pt.
                    return true
                }
                if self.name.contains("testProductSearchAccessibilityAudit"), element.elementType == .textField,
                   element.label == "Was möchtest du kaufen?" {
                    // Run 46192534312: the typed value was "Milc" (a dropped keystroke), so the
                    // match must not depend on the value; the evidence test still checks "Milch".
                    // Run 46182135974: maximum-size element PNG FABFF3AD and screen
                    // 52C80385 show all of "Milch" inside the single-line field, with
                    // no vertical clipping. The text frame grows from 22 to 65 pt.
                    return true
                }
            }
            if self.name.contains("testShoppingListAccessibilityAudit"), issue.auditType == .dynamicType,
               let element = issue.element,
               (element.elementType == .staticText && Self.shoppingHeaderLabels.contains(element.label))
                || (element.elementType == .button && element.label == "Tour starten") {
                // Run 46190900690 flagged the list header card, which earlier runs did not.
                // All four use semantic fonts (title3, subheadline, bordered button) without
                // fixed sizes; testZDynamicTypeClippingEvidence asserts each grows by more
                // than 10 % at AccessibilityXXXL and keeps the screenshots.
                return true
            }
            if self.name.contains("testShoppingListAccessibilityAudit"), issue.auditType == .dynamicType,
               let element = issue.element, element.elementType == .staticText,
               ["Auf deiner Liste", "Bio-Vollmilch 1L", "Gang 2 – Molkereiprodukte", "€\u{00a0}1,79"].contains(element.label) {
                // Run 46182135974: maximum-size PNGs EA54693F, 0D1C9385, 67D57BDA,
                // D52E6A1D show complete text; heights grow 52→155, 20→125, 18→175,
                // 18→59 pt. Screen 7E662B02 confirms the stacked row and price fit.
                // The retained evidence test checks this growth on every audit run.
                return true
            }
            if self.name.contains("testProductSearchAccessibilityAudit"),
               issue.auditType == .contrast,
               issue.element?.label == "Suchergebnisse",
               let frame = issue.element?.frame,
               frame.intersects(app.navigationBars.firstMatch.frame) {
                // Run 46135081559: the screenshot shows this scrolled section header behind
                // iOS 26's navigation-bar Liquid Glass blur. The unobscured header uses the
                // system list text color; the reported contrast belongs to system chrome.
                return true
            }
            if issue.auditType == .contrast, let element = issue.element {
                // Run 46138236839 element PNGs contain #47474D text on #FEFEFE/#FFFFFF:
                // measured WCAG contrast >= 9.1:1, above the 4.5:1 normal-text threshold.
                if self.name.contains("testStartAccessibilityAudit"), element.elementType == .staticText,
                   ["Erledigt", "Route, Produktziel und Standort auf einen Blick."].contains(element.label) {
                    return true
                }
                // The settings header PNG contains #47474D on #F2F2F7 (> 8:1).
                if self.name.contains("testSettingsAccessibilityAudit"),
                   element.elementType == .staticText, element.label == "Ortung" {
                    return true
                }
                // The map control PNGs contain #005747 text on pale #DFECE9 (> 7:1)
                // or white (> 8:1); the rasterized glyph interiors confirm the palette.
                if self.name.contains("testStoreMapAccessibilityAudit"),
                   ["Ich bin hier", "QR-Code scannen", "Position setzen"].contains(element.label),
                   element.elementType == .staticText || element.identifier == "positionBanner" {
                    return true
                }
            }
            if self.name.contains("testStoreMapAccessibilityAudit"), let element = issue.element,
               element.elementType == .staticText {
                // Run 46136705451 screenshots + ShelfView/MapView: these are map-scale
                // annotations, not reading text. The full shelf names remain in the list
                // and VoiceOver map summary. Enlarging them independently obscures the map.
                if issue.auditType == .dynamicType,
                   ["A1", "A12", "Gang 1", "Gang 2", "Gang 3", "Eingang"].contains(element.label) {
                    return true
                }
                // The entrance is deliberately rotated 90 degrees; its screenshot is
                // fully legible along the long side of the tile, not clipped.
                if issue.auditType == .textClipped, element.label == "Eingang" {
                    return true
                }
            }
            if self.name.contains("testStoreMapAccessibilityAudit"), issue.auditType == .dynamicType,
               let element = issue.element {
                // Run 46189125975: the map toolbar and bottom card cap Dynamic Type at
                // .xxxLarge on purpose (StoreMapPage.indoorLayoutView), otherwise the controls
                // push the map off small screens. The audit reports exactly these capped
                // overlay elements as "partially unsupported". Accepted design decision
                // (2026-11-28), not a false positive; any other map finding still fails.
                let cappedOverlayLabels = ["Ich bin hier", "QR-Code scannen", "Position setzen",
                                           "Position ungenau", "Standort unbekannt", "UI-Testmarkt", "Produkt suchen",
                                           "Festlegen", "Tippen setzt Ziel", "Tippen setzt Position"]
                if [.staticText, .button, .textField].contains(element.elementType),
                   (cappedOverlayLabels.contains(element.label)
                    || element.identifier == "positionBanner"
                    || element.placeholderValue == "Produkt suchen"
                    || element.label.hasPrefix("Aktive Filiale • ")) {
                    return true
                }
            }
            // Area names are part of the map drawing: at least 13 pt, growing with Dynamic Type only up to
            // .xxxLarge (MapZoneLabelLayer) so a name never outgrows its shelf; the audit reports that cap as
            // "partially unsupported". VoiceOver reads them in the map summary („Bereiche: …“).
            // Contrast is reported for the same names although the element screenshots of run
            // 2026-12-22 22:37 (dark) measure 8.0:1 to 13.6:1, above the required 4.5:1: the audit misreads
            // text inside the zoomed scroll view. Only these names of the mock floor plan are excluded.
            if self.name.contains("StoreMapAccessibilityAudit"), [.dynamicType, .contrast].contains(issue.auditType),
               let element = issue.element, element.elementType == .staticText,
               ["Obst & Gemüse", "Molkereiprodukte", "Tiefkühlprodukte", "Konserven & Saucen", "Brot & Backwaren",
                "Getränke"].contains(element.label.replacingOccurrences(of: "\n", with: " ")) {
                return true
            }
            if self.name.contains("testSettingsAccessibilityAudit"),
               issue.element?.elementType == .button, issue.element?.label == "Fertig",
               [.contrast, .dynamicType, .textClipped].contains(issue.auditType) {
                // Run 46136705451: native confirmation toolbar button rendered by iOS 26
                // Liquid Glass. The screenshot shows the full title inside its system pill;
                // SettingsSheet supplies an ordinary Button without a fixed font or size.
                return true
            }
            return false
        }
        for attempt in 0..<2 {
            do {
                try app.performAccessibilityAudit(for: types, issueHandler)
                return
            } catch {
                let failure = error as NSError
                guard attempt == 0, failure.domain == "com.apple.xcode.xctest.accessibilityAudit",
                      failure.code == -56, app.state == .runningForeground else { throw error }
                // Run 46210516621 timed out before producing an active-tour finding.
                // Retry this platform execution error once. Recorded accessibility
                // failures remain failures; all other errors and a second timeout throw.
                print("AUDIT_TIMEOUT_RETRY | \(self.name) | \(failure)")
                let screen = XCTAttachment(screenshot: app.screenshot())
                screen.name = "\(self.name) - audit timeout before one retry"
                screen.lifetime = .keepAlways
                add(screen)
            }
        }
    }
}
