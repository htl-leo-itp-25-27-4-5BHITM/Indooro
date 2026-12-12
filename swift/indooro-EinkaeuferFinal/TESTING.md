# MCindooroApp Testing Notes

> **2026-12-12:** a header section below that says there is no test target is out of date. Test commands and known local failures: `docs/agents/TESTING.md`.

## Current Xcode test-target status

The Xcode project currently defines only one native target:

```text
MCindooroApp
```

There is no `MCindooroAppTests` XCTest target in:

```text
swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj/project.pbxproj
```

Because the project has no existing test target, API/model tests were not added
directly to the `.pbxproj`. Creating XCTest targets by hand in a populated
Xcode project is fragile and can easily corrupt build phases, scheme settings,
or user state.

## Recommended next step

Create a new XCTest target in Xcode named:

```text
MCindooroAppTests
```

Then add unit tests for:

- `RecipeSummary`
- `RecipeDetail`
- `RecipeProductMappingResponse`
- `UpsellPlanResponse`
- `UpsellSuggestionResponse`
- backward-compatible `ShoppingListItem` decoding with recipe and upsell fields
- pure merge/deduplication behavior for recipe-sourced and upsell-sourced
  shopping-list items

The tests should use local JSON fixtures only and must not perform real network
calls.


## Fixtures, contract tests and CI (add-ios-app-test-target)

- `Fixtures/` holds anonymous live responses captured from LeoCloud with `curl`
  (`stores.json`, `store-layout-current.json`, `products-search-milch.json`, `recipes.json`,
  `recipe-detail.json`, `recipe-product-mapping.json`) and hand-made edge cases
  (malformed product list, rotated shelf without label, shopping list v1, upsell plan).
  Refresh a live fixture with the same `curl` call; never put credentials or personal data into it.
- The pure Foundation models from `indooroApp/Models/` are part of the SwiftPM target, so
  `swift test` also checks the backend contract (decoding of the fixtures) and the shopping list model.
- The unit test bundle `MCindooroAppTests` (host app `MCindooroApp`, synchronized folder
  `MCindooroAppTests/`, shared scheme `MCindooroApp`) covers what does not build in the package
  (`ShoppingListManager`, later `AppEnvironment`). It was created by `scripts/ios/add_unit_test_target.rb`
  (xcodeproj gem, idempotent), not by hand. Run it with
  `xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO`.
  Das lokale Paket `Packages/IndooroKit` nutzt ein Build-Tool-Plugin (swift-openapi-generator); deshalb ist
  `-skipPackagePluginValidation` in allen `xcodebuild`-Aufrufen dieses Projekts Pflicht.
  Das Paket ist nur am App-Target `MCindooroApp` gelinkt, nicht am Test-Bundle: ein statisches Produkt in zwei
  Targets ist ein Linkfehler, und dynamische Frameworks im Test-Bundle lassen den Test-Host beim Start hängen
  ("test runner hung before establishing connection"). Das Skript `scripts/ios/add_indoorokit_package.rb` setzt das.
- `scripts/ios/install-debug-on-device.sh` builds the Debug app for a connected iPhone and installs it
  with `devicectl` (device must be plugged in, unlocked and trusted).
- `.github/workflows/ios.yaml` runs on pull requests to `pilot/first-store` and `main`
  (`swift test`, simulator build, and `xcodebuild test` as soon as `MCindooroAppTests/` contains Swift files).

## Navigation test package (`swift test`)

The platform-independent navigation core lives in the local package
`Packages/IndooroKit` as target `IndooroNavigation` (graph, Kalman filter, beacon
solver, measurement store, estimator, walkable projector, positioning pipeline,
motion tracker, navigation session core, tour planner, navigation config,
record/replay types). Its characterization tests are in
`Packages/IndooroKit/Tests/IndooroNavigationTests` (target `IndooroNavigationTests`,
Swift 5 language mode until task 11.1). The Xcode app target links the product
`IndooroNavigation` (not the unit-test bundle).

`swift/indooro-EinkaeuferFinal/Package.swift` defines the SwiftPM package
`IndooroNavigationCore`. It still compiles the remaining platform-independent
sources from `indooroApp/` (layout cache, anchor payload, accessibility text/palette,
arrival suggestion detector, upsell plan logic, `AppLog`) and adds the test target
`IndooroNavigationCoreTests`. The Xcode app target is not affected; the package
exists so this logic can be tested on macOS without a simulator.

Run from `swift/indooro-EinkaeuferFinal` (and again in `Packages/IndooroKit`):

```bash
swift test
```

Test support lives in `Packages/IndooroKit/Tests/IndooroNavigationTests/`
(`Tests/IndooroNavigationCoreTests/` keeps a copy of the four helper files for the
remaining tests until `IndooroTestSupport` exists, task 3.2):

- `TestLayouts`: loads `Resources/layout-demosupermarkt.json` and injects a
  beacon grid (default one beacon per 8 m x 8 m cell).
- `SyntheticWalk`: walks a polyline with configurable speed, noise, outliers and
  dropouts, tick 0.35 s, seedable (`SplitMix64`).
- `SyntheticRecording`: builds replayable `NavigationRecordLine`s (measurements,
  truth, events) from truth movements on the demo layout.
- The measured baseline numbers (before the fixes) are in `NavigationFixtures/BASELINE.md`.

## Recording and replaying a store walk

DEBUG builds can record raw measurements and replay them offline against the
production pipeline (`PositioningPipeline`, `NavigationSessionCore`, `TourPlanner`).
Release builds contain no recorder.

1. **Record**: in a DEBUG build open Einstellungen -> Debug and switch on
   „Messungen aufzeichnen“. The app writes JSON Lines to
   `Documents/NavigationRecordings/<ISO timestamp>.jsonl` (measurements, layout
   identity, tour events, calibrations). Nothing is sent to a server. A long press
   (0.6 s) on the map writes a `truth` line at that point without moving the
   position; use it to mark where you actually stand. Switch the toggle off to
   flush and close the file. Format `indooro-recording/2`: the first line is a
   `session` line (schema, app version, hardware model, iOS version, optional
   scenario S1-S4 and role calibration/evaluation chosen in the same section
   before starting). Pick a marker (M1-M30) in the section to have it written
   as `marker` into following `truth` lines; „Sync-Marke setzen“ writes
   `sync-<n>` lines. Old recordings without these lines stay readable; replay
   ignores `session` and `sync`.
2. **Share**: the same section offers „Aufzeichnung teilen“ (system share sheet,
   e.g. AirDrop to the Mac). The file name is a timestamp; it contains no device
   identifier. Check it before committing.
3. **Add a fixture**: copy the file to
   `NavigationFixtures/recordings/<name>.jsonl` (real walks) and add a test that
   loads it with `NavigationRecordLine.parse(jsonl:)` and calls
   `NavigationReplay.run(recording:layout:config:)` with the matching layout
   (bundle the layout JSON under `Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/`).
   Replays run against one layout; the `layout` line only documents which one was
   active. Small synthetic fixtures are generated in tests instead (see
   `NavigationReplayTests`).
4. **Run**: `swift test --filter NavigationReplayTests` (in `Packages/IndooroKit`). `ReplayMetrics` reports
   reroutes per minute, active-stop changes without an event, projected jumps,
   mean and 95th-percentile lag to truth (meters), off-route detection delay,
   low-confidence toggles and planning time per event. Two replays of the same
   file must give identical metrics (planning wall time excluded); a metric that
   differs is a determinism bug. Metrics are printed as `REPLAY <name> ...` lines.

### Feldtag: eine Aufnahme in einem Befehl

`docs/pilot-readiness/hardware/TESTRAUM_TAG.md` ist die Checkliste fuer den Testraum. Kurzform:

- Die Debug-Aufnahme enthaelt zusaetzlich `scan`-Zeilen (`major`, `minor`, `rssi`) fuer iBeacons ohne Layout-Treffer; der Replay ignoriert sie.
  Der Recorder zeigt waehrend der Aufnahme `REC · n Marker` auf der Karte, jeder Long-Press vibriert, und die Einstellungen listen alle Aufnahmen
  (nicht nur die letzte). Debug-Builds zeigen `Documents/NavigationRecordings/` in der Dateien-App (`UIFileSharingEnabled`, nur Debug).
- `scripts/field/fetch_layout.py --store <storeCode> --out <datei>` holt das aktive Layout lesend.
- `scripts/field/analyze_walk.sh [aufnahme.jsonl] --layout <datei>` anonymisiert eine Kopie, spielt sie ueber
  `FIELD_REPLAY_RECORDING=<aufnahme> FIELD_EXPORT_LAYOUT=<layout> swift test --filter FieldExportTests/testFieldReplayOfSingleRecording`
  durch dieselbe Pipeline und schreibt den Report (`scripts/field/README.md`).
- `NavigationFixtures/synthetic/` enthaelt die erkennbar synthetische Probe-Aufnahme (`scripts/field/make_synthetic_walk.py`).
  Sie ist keine Messung und gehoert nie in `recordings/`.

The app build is still verified with (konkretes Simulator-Ziel; das generische Ziel mit `-sdk iphonesimulator`
ist nicht unterstützt, siehe „Build-Konfigurationen und Schemes“ unten):

```bash
xcodebuild -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj \
  -scheme MCindooroApp -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation build CODE_SIGNING_ALLOWED=NO
```

## UI-Tests (add-ios-pilot-ui-tests)

Die XCUITests im Target `MCindooroAppUITests` prüfen die Pilot-Abläufe in der App:
Planung, Tour, Regaltext, „Ich bin hier“, Offline-Start, QR-Anker und Store-Wechsel per Scan.

Ausführen (aus dem Repo-Root):

```bash
sh scripts/ios/run-ui-tests.sh
```

Das Skript startet `scripts/dev/mock_mobile_api.py` mit `MOCK_DATASET=ui-test-store` auf
127.0.0.1:18090, wartet, bis der Mock antwortet, führt `xcodebuild test` für das Scheme
`MCindooroApp` aus (Unit- und UI-Tests) und beendet den Mock am Ende. Der Simulator ist der
gerade gebootete iPhone, sonst der erste verfügbare; mit `UI_TEST_DEVICE_UDID` lässt er sich
festlegen. Der Exitcode von `xcodebuild` wird durchgereicht.

- **Mock-Datensatz**: `MOCK_DATASET=ui-test-store` liefert zwei Filialen (`UITEST-001` „UI-Testmarkt“,
  `UITEST-002` „UI-Testmarkt 2“), deren Layouts, 30 Produkte und die Produktsuche aus
  `swift/indooro-EinkaeuferFinal/Fixtures/ui-test-store/`. Ohne die Variable bleibt der alte
  Datensatz mit `MOCK-QR-001`/`MOCK-QR-002` unverändert.
- **Launch-Zustand**: Die App startet mit `-uiTesting` (Modus „Ohne Ortung“, keine
  Standortabfrage, nur DEBUG-Builds) und `INDOORO_API_BASE_URL=http://127.0.0.1:18090/api`.
  Die Einkaufsliste und eine aktive Tour werden über Argument-Domain-Werte geleert, sodass jeder
  Test frisch startet.
- **Helfer**: `MCindooroAppUITests/UITestSupport.swift`. Warten nur über `waitForExistence` und
  `waitForNonExistence`, keine Sleeps. Der Test bricht mit klarer Meldung ab, wenn der Mock fehlt
  oder den falschen Datensatz liefert.
- **Test-Hooks**: `accessibilityIdentifier` nur in `StoreMapPage` (`storeCard-<Code>`,
  `positionBanner`), `MapView` (`storeMap`) und `AnchorScannerView` (`debugPayloadField`).

Abgedeckte Abläufe:

| Datei | Test | Ablauf |
|---|---|---|
| `TourFlowUITests.swift` | `testTourStartsAtEntranceAndRoutesFromLastStopAfterDone` | Drei Produkte planen, Store öffnen, Tour starten, „Route ab Eingang“, „Erledigt“, „Route ab <Regal>“ |
| `ShelfTextUITests.swift` | `testPlannedProductShowsShelfTextInWords` | Regaltext in Worten in Planung und Einkaufen, kein roher layoutCode in der Planung |
| `PositionUITests.swift` | `testIchBinHierSetsPositionWithTapOnMap` | „Ich bin hier“, Tipp auf die Karte, Hinweis und „Position ungenau“ verschwinden |
| `SearchUITests.swift` | `testAmpersandQueryFindsOnlyTheMatchingProduct`, `testTypoShowsNoResultHintWithoutAddButton`, `testPlusQueryWithoutResultsShowsHintAndDoesNotCrash` | Suche mit „&“, Tippfehler und „+“: richtiges Produkt bzw. „Keine Treffer für …“ |
| `StudyExportUITests.swift` | `testSessionWithTwoTasksAndExportPreparation` | Testleitung (DEBUG `INDOORO_STUDY_MODE=1`): Test-ID, zwei Aufgaben, Export vorbereiten, Löschen |
| `OfflineStartUITests.swift` | `testOfflineStartOpensStoreFromOfflineCopy` | Online laden, neu starten ohne API, Store aus der Offline-Kopie |
| `AnchorScanUITests.swift` | `testAnchorPayloadSetsPositionAndClosesScanner`, `testUnknownAnchorShowsHintAndKeepsScannerOpen` | Anker-Payload setzt die Position, unbekannter Anker zeigt den Hinweis |
| `StoreSwitchUITests.swift` | `testScanOfOtherStoreSwitchesStoreAndSetsPositionWithOneScan` | Scan einer anderen Filiale, Wechsel-Abfrage, ein Scan setzt die Position |

Der Scanner läuft im Simulator ohne Kamera. Die Tests nutzen deshalb den DEBUG-Fallback
„Payload einfügen“ mit dem Button „Übernehmen“. Ein Kamera-Systemdialog wird über einen
Interruption-Monitor bestätigt.

Bekannte Grenzen:

- Die Produktsuche mit Sonderzeichen (z. B. „Milch & Käse“) ist nur per Unit-Test abgedeckt
  (`ProductEndpointTests`): `ProductEndpoint` kodiert `& + = # ?` im Suchtext, damit er keine
  Parameter wie `storeCode` einschleusen kann. Ein UI-Test dafür fehlt noch.
- Die Trefferzeile der Produktsuche zeigt den rohen layoutCode („Regal 520/2/1/1“). Die UI-Tests
  prüfen den Regaltext daher in Planung und Einkaufen, nicht in der Trefferliste.
- Die Tests hängen an den deutschen Labels der Oberfläche (z. B. „Erledigt“, „Einplanen“,
  „Tour starten“). Eine Umbenennung bricht die Tests.
- Der Kamera-Pfad mit echtem QR-Code ist nicht abgedeckt; das ist ein Gerätetest.

CI: `.github/workflows/ios.yaml` startet den Mock vor dem Schritt „App unit and UI tests“ und
wiederholt den `xcodebuild test`-Lauf einmal bei einem Simulator-Boot-Fehler.

## Ankunftsvorschlag (add-arrival-suggestion)

Während einer Tour im Modus „Mit Ortung“ erscheint „Bist du bei <Regal>?“, sobald die Position
vertrauenswürdig ist und der Kunde am aktiven Stopp verweilt. Der Vorschlag erledigt nie selbst einen
Stopp: „Ja, erledigt“ läuft über den bestehenden Erledigt-Pfad, „Noch nicht“ sperrt Vorschläge für
diesen Stopp 30 s. Nach „Ja, erledigt“ kommt für denselben Stopp kein neuer Vorschlag, bis der aktive
Stopp wechselt.

Code: `indooroApp/Utilities/ArrivalSuggestionDetector.swift` (pur, Zeit wird injiziert),
`indooroApp/Utilities/NavigationSession.swift` (Verdrahtung, Zähler), `indooroApp/Views/Main/StoreMapPage.swift` (Overlay).

### Defaults

| Parameter | Wert | Konstante | Status |
|---|---|---|---|
| Radius R | max(3 m, gemessener Median-Positionsfehler) | `ArrivalSuggestionConfig.defaultRadiusFloorMeters` (3 m) | Untergrenze vorläufig, kein Messwert vorhanden |
| Verweildauer T | 5 s | `defaultDwellSeconds` | vorläufig |
| Sperre nach „Noch nicht“ | 30 s pro Stopp | `defaultSuppressionSeconds` | Designwert |
| Lückenregel | Lücke zwischen Samples > 3 s setzt die Verweildauer zurück | `ArrivalSuggestionDetector.maxSampleGapSeconds` | Designwert |

Begründung: `docs/pilot-readiness/hardware/RESULT_SUMMARY.md` enthält noch keine Messdaten („Keine
Messdaten – kein Parameter wird geändert“). Deshalb gilt R = 3 m als Untergrenze, bis der Median-Fehler
aus den Reports feststeht. T = 5 s soll verhindern, dass ein bloßes Vorbeigehen am Regal als Ankunft
gilt. Die 30 s Sperre verhindert, dass der Vorschlag nach „Noch nicht“ sofort wieder erscheint. Alle
drei Werte sind vorläufig und nicht gemessen.

### Anpassen, sobald gemessen wurde

1. Median-Positionsfehler an Markern aus den Reports in `RESULT_SUMMARY.md` (Abschnitt 1) übernehmen.
   Keine Änderung ohne Nachweis nach `PARAMETER_ANALYSIS.md`.
2. R: Der Messwert gehört an `ArrivalSuggestionConfig.defaults(measuredMedianErrorMeters:)`. Achtung:
   Der Aufruf in `NavigationSession.arrivalSuggestionConfig` übergibt heute keinen Messwert, es gilt
   nur die 3-m-Untergrenze. Dort muss der gemessene Wert eingebaut werden.
3. T: `ArrivalSuggestionConfig.defaultDwellSeconds` in `ArrivalSuggestionDetector.swift` ändern.
4. Tests anpassen, die feste Radien oder Zeitwerte annehmen (`ArrivalSuggestionDetectorTests`,
   `ArrivalSuggestionSessionTests`); danach `swift test` und `xcodebuild test` laufen lassen.
5. Gemessene Werte und Begründung in `RESULT_SUMMARY.md` (Abschnitt 4) eintragen.

### Feldtuning (nur DEBUG)

`INDOORO_ARRIVAL_RADIUS_M` und `INDOORO_ARRIVAL_DWELL_S` überschreiben R und T in DEBUG-Builds
(Umgebungsvariablen, z. B. im Xcode-Scheme). Ungültige Werte und Werte <= 0 werden ignoriert.
Release-Builds lesen die Variablen nicht. Die Überschreibung dient Tests am Gerät, nicht dem Pilotbetrieb.

### Studienzähler

Die Zähler `arrivalSuggestionShownCount`, `arrivalSuggestionAcceptedCount` und
`arrivalSuggestionRejectedCount` stehen als drei neue Spalten am Ende der Study-CSV (Header jetzt 19
Spalten). Der Importer in `scripts/pilot-eval` liest sie als optional; Dateien mit den bisherigen
16 Spalten bleiben lesbar.

### Tests

- Unit (SwiftPM): `Tests/IndooroNavigationCoreTests/ArrivalSuggestionDetectorTests.swift`, inklusive
  Replay-Test (`swift test --filter ArrivalSuggestionDetectorTests`).
- Unit (App): `MCindooroAppTests/ArrivalSuggestionSessionTests.swift` (Tour-Modus, Ja/Noch nicht,
  Stopp-Wechsel, Erledigt).
- UI: `MCindooroAppUITests/ArrivalSuggestionUITests.swift` prüft nur den negativen Fall: Im Modus
  „Ohne Ortung“ erscheint kein Vorschlag, und „Erledigt“ schließt den Stopp weiterhin ab. Der positive
  Pfad fehlt im UI-Test, weil Mock-Positionen nie als vertrauenswürdig gelten. Er ist durch die
  Unit-Tests abgedeckt.

## Build-Konfigurationen und Schemes (modernize-ios-client-architecture, Phase 2a)

Die Backend-Basis-URL kommt aus `Config/*.xcconfig` über `INDOORO_API_BASE_URL` in die Info.plist
(`IndooroAPIBaseURL = $(INDOORO_API_BASE_URL)`). `AppEnvironment.apiBaseURL` liest sie; in DEBUG-Builds
hat die Umgebungsvariable `INDOORO_API_BASE_URL` weiterhin Vorrang (UI-Tests, Mock auf 127.0.0.1:18090).

| Scheme | Build-Konfiguration | xcconfig | Backend |
|---|---|---|---|
| `MCindooroApp` | `Debug` / `Release` (unverändert) | `Shared.xcconfig` / `Release.xcconfig` | LeoCloud |
| `MCindooroApp (Local)` | `Debug-Local` | `Debug-Local.xcconfig` | `http://localhost:8080/api` |
| `MCindooroApp (LeoCloud)` | `Debug-LeoCloud` | `Debug-LeoCloud.xcconfig` | `https://it220209.cloud.htl-leonding.ac.at/api` |
| `MCindooroApp (Release)` | `Release` | `Release.xcconfig` | LeoCloud (HTTPS) |

- Die Konfigurationen und Schemes legt `scripts/ios/add_build_configurations.rb` an (xcodeproj gem,
  idempotent). Das bestehende Scheme `MCindooroApp` bleibt unverändert.
- App Transport Security: Es gibt keinen globalen ATS-Schalter (`NSAllowsArbitraryLoads` war nie gesetzt).
  Nur `Debug-Local` bekommt die Ausnahme `NSExceptionAllowsInsecureHTTPLoads` für `localhost`, über das Define
  `INDOORO_LOCAL_HTTP` in der Info.plist (`INFOPLIST_PREPROCESS`). Release und LeoCloud haben keine ATS-Ausnahme.
- Das Scheme `MCindooroApp (Release)` führt die Tests in `Debug` aus, weil `@testable import` ohne
  `ENABLE_TESTABILITY` nicht funktioniert.

Simulator-Build aller Schemes mit konkretem Ziel (Beispiel Local):

```bash
xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj \
  -scheme 'MCindooroApp (Local)' -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO
```

Bekannte Grenze: `-sdk iphonesimulator` zusammen mit `-destination 'generic/platform=iOS Simulator'` schlägt
fehl, weil das Build-Tool-Plugin von swift-openapi-generator (Werkzeug `swift-openapi-generator`, das
`_OpenAPIGeneratorCore` linkt) dann für iOS statt für den Mac gebaut wird; `_OpenAPIGeneratorCore`
bricht mit „is only to be used by swift-openapi-generator itself“ ab (`#error` für os(iOS)). Ohne `-sdk`
funktioniert das generische Ziel. Verwende deshalb für Simulator-Builds und Tests immer ein konkretes Ziel
(`platform=iOS Simulator,name=…`); CI (`.github/workflows/ios.yaml`) tut das bereits.

## Manuelle Smoke-Checkliste (vor jedem Pilot-Build)

Die Checkliste deckt die Abläufe ab, die Unit- und UI-Tests nicht erreichen (Kamera, Bluetooth, echte Position).
Sie wird gegen Debug-Local (lokales Backend), gegen LeoCloud und auf einem Gerät mit Beacons durchlaufen
(openspec `modernize-ios-client-architecture` 15.4). Ergebnis mit Datum, Build-Nummer, Konfiguration und Gerät festhalten.

Vorbereitung: Scheme `MCindooroApp (LeoCloud)` oder `MCindooroApp (Local)` starten; Einkaufsliste leer; keine aktive Tour.

1. **Debug-Modus-Tour**: Einstellungen > Debug. Produkte einplanen („Einplanen“), Tour starten („Tour starten“),
   „Route ab Eingang“, einen Stopp mit „Erledigt“ abschließen, danach „Route ab <Regal>“. Keine Abstürze; die
   Route führt zum nächsten Stopp.
2. **Rezept hinzufügen**: Tab Rezepte, ein Rezept öffnen, Zutaten auf die Einkaufsliste setzen. Die Zutaten
   erscheinen mit Menge und Regaltext in Worten, ohne rohe layoutCodes. Doppeltes Hinzufügen erzeugt keine Dubletten.
3. **Liste importieren**: Eine `.indoorolist`-Datei öffnen (Dateien-App oder Share-Sheet, Beispiel:
   `Fixtures/shopping-list-v1.json` als `.indoorolist` kopiert). Die App öffnet den Dialog „Liste importieren“
   (Abschnitt „Importieren“). Nach dem Import sind alle Positionen da; die bestehende Liste bleibt erhalten.
4. **Store-Auswahl**: Filialliste öffnen, eine Filiale wählen (Store-Karte). Die Karte lädt und die Produktsuche
   liefert Treffer dieser Filiale. Filialen ohne Kartenposition erscheinen nur in der Chip-Zeile „Ohne Kartenposition“.
5. **AR-Start** (nur Gerät): Tour mit Ortung starten, AR-Navigation öffnen, Kamera-Berechtigung erteilen, Kamerabild
   und Routenhinweis erscheinen. Zurück zur Karte ohne Absturz.
6. **Upsell-Prompt**: Beim Planen oder Einkaufen erscheint, sofern Vorschläge kommen, das Sheet „Zu <Produkt>
   passt vielleicht noch:“. Der Vorschlag lässt sich übernehmen oder schließen; geschlossen heißt: nichts auf der Liste.
   Das Sheet erscheint nicht mehrfach für denselben Auslöser in einer Sitzung. (Die 429-Behandlung ist Task 13.3 und
   noch offen; bis dahin nicht als Fehler werten, wenn nach einer Serie von Anfragen keine Vorschläge kommen.)
7. **Low-Confidence-Banner**: Modus „Mit Ortung“ mit weniger als drei Beacons. Der Hinweis „Position ungenau.“
   erscheint, die Route-Angabe entfällt. Im Modus „Ohne Ortung“ erscheint kein Ankunftsvorschlag („Bist du bei …?“).
   Auf dem Gerät zusätzlich prüfen, dass der Blue Dot degradiert dargestellt wird (fix-ios-contract-and-spec-drift 11.5).
8. **Offline-Start**: Flugmodus, App neu starten. Der zuletzt geladene Store startet aus der Offline-Kopie.

Ergebnis: Jeder Punkt ist „ok“ oder „Fehler: <Beschreibung>“. Fehler mit Build-Nummer und Konfiguration melden.

## Linux (portable core)

`Packages/IndooroKit` builds and tests a portable target set with the open-source Swift 6.2 toolchain on Ubuntu 24.04
(change `port-navigation-core-to-linux`). On Linux the package manifest declares only this set and no external
package dependency; `INDOORO_CORE_ONLY=1` reproduces it on a Mac.

| Kind | Targets |
| --- | --- |
| Library | `IndooroModels`, `IndooroNavigation`, `IndooroUpsell`, `IndooroReplay` |
| Executable | `IndooroReplayCLI` (product `indooro-replay`) |
| Test support | `IndooroTestSupport` (JSON fixtures), `IndooroNavigationTestKit` (synthetic recordings, layouts, `assertClose`) |
| Tests | `IndooroModelsTests`, `IndooroNavigationTests`, `IndooroReplayTests`, `IndooroUpsellTests` |

The set contains the JSONL parser `NavigationRecordLine.parse(jsonl:)`, `NavigationReplay`, `PositioningPipeline`,
`BeaconPositionSolver` and `IndoorGraph`. Commands (workflow `.github/workflows/swift-linux.yaml`, image `swift:6.2-noble`):

```text
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit
swift --version
swift build --build-tests
swift test
swift test --skip-build --filter IndooroNavigationTests      # twice more: the hash seed differs per process
INDOORO_CORE_ONLY=1 swift test                               # on a Mac: same target set as Linux
```

Without a local toolchain use Docker, for example
`docker run --rm -v "$PWD":/w -w /w/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test`.
A Linux run removes or rewrites `Packages/IndooroKit/Package.resolved` (the pins of the Apple-only dependencies are unused
there): restore it with `git checkout` and do not commit that change.

Rules for portable code: no unconditional `import CoreGraphics`, `os`, `OSLog`, `CryptoKit`, `Combine`, `SwiftUI`,
`UIKit`, `CoreLocation`, `CoreMotion`, `CoreBluetooth`; `import simd` only inside `#if canImport(simd)`. The functions
`simd_length`, `simd_length_squared`, `simd_dot` and `simd_normalize` come from `IndooroModels/SIMDShim.swift` where the `simd`
module is missing. `IndoorGraph.nearestNode` breaks distance ties (within 1e-6 squared distance) by the smaller node id.

Guidance instructions (`GuidanceInstructions.swift`, `GuidanceText.swift` in `IndooroNavigation`, change
`add-guidance-instructions-model`) are covered by `GuidanceRouteTests`, `GuidanceTextTests`,
`GuidanceAnnouncementTests` and `GuidanceLandmarkTests`; run them with `swift test --filter Guidance`. The angle classes
(30, 60, 120, 165 degrees), the distances (2 m, 5 m, 10 m, 3 m, 15 m, 2.5 m) and the German wording are provisional
prototype values: they are not measured and not tested with customers or a German-speaking reviewer.

Guidance banner display (change `add-ios-guidance-banner-ui`): `GuidanceBannerStateTests` and
`GuidanceAnnouncementSchedulerTests` cover the pure banner state and the announcement spacing on Linux
(`swift test --filter 'GuidanceBannerState|GuidanceAnnouncementScheduler'`). The view is verified on three levels and with
no snapshot library and no reference images: (1) these Linux tests, (2) a planned `ImageRenderer` layout smoke test in
`MCindooroAppTests` (size bounds at default and accessibility sizes, light and dark), (3) planned UI tests with
`XCTAttachment` screenshots. Levels 2 and 3 need macOS/Xcode and are not yet written or run. Spacing, size bounds, the
4 s announcement interval and the banner placement are provisional.

### Not yet portable

| Blocker | Where | Why it stays |
| --- | --- | --- |
| `os.Logger` with `privacy:` interpolation | `IndooroPersistence`, `IndooroNetworking/APIClient.swift`, root `AppLog.swift` | needs a logger abstraction; targets are outside the Linux set |
| `URLSession` without `FoundationNetworking` | `IndooroNetworking`, root `AppEnvironment`, `PilotNetworking` | outside the Linux set |
| OpenAPI generator plugin | `IndooroNetworking` | works on Linux in principle, unverified, large dependency graph |
| `Combine` | `indooroApp/Managers/StudySessionStore.swift` | app code of a root target, no Linux consumer |
| CoreLocation, CoreMotion, CoreBluetooth | three `IndooroPositioning` files | already behind `#if os(iOS)` |

`IndooroPositioning` is guarded for `simd` but is not built on Linux: it depends on `IndooroNetworking` and
`IndooroPersistence` through `StoreDetectionService` and `LayoutRepository`. The root package (`IndooroNavigationCore`)
stays macOS-only. The replay tool `indooro-replay` is portable (pure-Swift SHA-256, no CryptoKit).

### Positioning strategies and `indooro-replay`

Positions are produced behind the protocol `PositionEstimating` (`IndooroNavigation`). `trilateration` is the pipeline
the app has always used; `weightedCentroid` is a benchmark reference that the app refuses. Add a strategy: a class that
implements `PositionEstimating`, an entry in `PositioningStrategyRegistryInstance` (`registerProduction`), a golden trace
policy (below) and tests; test-only strategies live in `IndooroNavigationTestKit` and are registered in a test registry
instance only.

Selecting a strategy in the app (first non-empty wins): DEBUG environment variable `INDOORO_POSITIONING_STRATEGY`,
Info.plist key `IndooroPositioningStrategy` (absent means default), default `trilateration`. The command line tool
takes only `--strategy`/`--strategies` (default `trilateration`) and ignores the environment variable. An unknown or reference-only value in the app falls back to
`trilateration` and logs one line; the tool exits with 2 and lists the known ids.

```text
swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay <recording.jsonl> \
  --layout <layout.json> [--strategies trilateration,weightedCentroid] [--out DIR] [--name NAME] [--warmup SECONDS]
```

Exit codes: 0 done, 2 wrong call / unreadable input / unknown strategy, 3 no epoch with truth (files are still written).
Outputs with `--out`: `<name>-comparison.json|csv|txt` and `<name>-<strategy>-ticks.csv` (format of `NavigationReplay.csv`).
Two runs on the same platform write byte-identical files. The removed commands are `swift run compare-positioning` and
the root test target `IndooroPositioningCompareTests`; `scripts/field/compare_positioning.sh` now calls `indooro-replay`.

Schema `indooro-position-comparison/2`:

| Key | Content |
| --- | --- |
| `schema`, `unit` | `indooro-position-comparison/2`, `m` |
| `origin` | `measured`, `simulated`, `external` or `unknown`: only an explicit `origin` in the session line of a `/3` recording counts; `/1`/`/2` recordings and missing declarations are `unknown`; the file name never matters |
| `recording` | `name`, `lines`, `sha256` (pure Swift) |
| `session` | the fields of the session line, or null |
| `layout`, `config` | shop name and grid size; tick interval, warm-up, low-confidence threshold, `motionAided` |
| `strategies` | list of `id`, `label` |
| `epochs` | `t`, `truth`, `estimates` keyed by strategy id: `position`, `raw`, `confidence`, `beacons`, `trusted`, `spreadMeters`, `aisleID`, `aisleProbability` (the last three are null for `trilateration`) |
| `summary` | figures per strategy id (definitions of `tools/beacon-lab/docs/METRICS.md`) |
| `warnings` | limits of the result; SYNTHETIC / not a measurement for `simulated` and `external` |
| `deviceOffsets` | only with `--device-offsets`: `reference`, `origin` of the table, `receiver`, `applied`, `offsetDb` per source; absent without a table (the text summary then says "keine Tabelle verwendet") |

`trusted` is: a point exists and `confidence >= config.confidence.lowThreshold` (the predicate of the former comparison
path; `wasHeld` is not part of it). Fields `spreadMeters`, `aisleID`, `aisleProbability` and the held flag of
`PositionEstimate` stay nil/false for `trilateration`.

### Device offsets (add-device-rssi-offset-calibration)

Per-receiver RSSI offset tables (`indooro-device-rssi-offsets/1`), the paired estimator and the wrapper strategy
`DeviceCalibratedStrategy`. All data is `simulated` or generated in the tests; no measured offset exists
(`docs/pilot-readiness/hardware/DEVICE_RSSI_OFFSETS.md`).

| Test class | Target | Covers |
| --- | --- | --- |
| `DeviceRSSIOffsetTableTests` | `IndooroNavigationTests` | format, every rejection with the field name, rounding, sorted output, lookup, `rebased(to:)`, `acceptedForApp` |
| `DeviceRSSIOffsetEstimatorTests` | `IndooroNavigationTests` | exact offset, outlying keys, overlap limits, sources, truth rule, invalid RSSI, order independence, 20 seeded recoveries within 1.0 dB, provenance (`mixedOrigins`, `unknownOrigin`, `noSession`, `referenceMissing`) |
| `DeviceCalibratedStrategyTests` | `IndooroNavigationTests` | sign, rounding, pass-through of 0 and 127, clamp, source-specific entry, forwarding of all other members (probe: `RecordingProbeStrategy` of `IndooroNavigationTestKit`) |
| `DeviceOffsetTruthAgreementTests` | `IndooroReplayTests` | the estimator's truth locator agrees with `TruthTrack` on holds and within-gap interpolation |
| `DeviceOffsetsReplayTests`, `ReplayDeviceOffsetsCLITests` | `IndooroReplayTests` | reversible shift (same ticks with the table), no change without entry, output states, `indooro-replay --device-offsets` |
| `DeviceOffsetsCommandTests` | `IndooroReplayTests` | `indooro-device-offsets` `fit` (exit 0, 2, 3), `check`, `rebase`, byte-identical second run |
| `DeviceOffsetFixtureTests` | `IndooroReplayTests` | the committed pair, the expected table, no table or recording with origin `measured` |

Fixtures: `NavigationFixtures/device-offsets/` (pair generated by `simlab generate`, README with the command and the seed).
Command lines, from `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`:

```bash
swift test --filter "DeviceRSSIOffset|DeviceCalibratedStrategyTests|DeviceOffset"
swift build --product indooro-device-offsets
.build/debug/indooro-device-offsets fit --reference <receiver> --out table.json <recording.jsonl>...
.build/debug/indooro-replay <recording.jsonl> --layout <layout.json> --device-offsets table.json
```

The golden traces are unchanged by this change (no table, no difference): `swift test --filter GoldenTraceTests`.

### Golden traces

`NavigationFixtures/golden/<case>.golden.jsonl` hold one JSON line per replay tick (Floats as IEEE bit patterns) plus a
metrics line; `GoldenTraceTests` replays the same inputs through `NavigationReplay` and compares. The header names the
platform that recorded the file; comparison is exact on that platform and uses the tolerance classes below elsewhere.
Run: `swift test --filter GoldenTraceTests` in `Packages/IndooroKit`. `UPDATE_GOLDEN=1 swift test --filter GoldenTraceTests`
rewrites the files. Never re-record without a change note (what changed on purpose and why): a diff after a refactor means
behaviour changed. The current files were recorded on Linux from the unchanged pipeline; re-recording on macOS from the
same commit (no behaviour change) is open.

Change note (fix-positioning-pipeline-defects, task 6.3): the golden files and `tools/beacon-lab/samples/synthetic-position-comparison-2.json`
were re-recorded on Linux because the default distance filter changed from `.kalman` to `.timeConstant` (tau 2.0 s). Nothing else
in the recorded fields changed on purpose (the new display state is not part of the golden lines). Inputs are simulated.

Change note (fix-positioning-pipeline-defects, macOS CI fix): `rssi-only` was re-recorded on Linux; `demo-walk-seed-2` and
`tour-stop-done` are unchanged and now also pass on macOS. Cause: the `.timeConstant` filter works in the log domain, and
`pow(10, 10 * log10(11) / 10)` is 10.999999999999996 on Glibc but 11.0 or more on Darwin, while `activeMeasurements` kept a beacon only
if `distance < maxDistanceMeters`: a saturated (11 m) ranging beacon was used on Linux and dropped on Apple at one tick
(demo-walk-seed-2 tick 39, tour-stop-done tick 44). Fix: `BeaconMeasurementStore.boundedDistance` snaps distances within
`distanceBoundEpsilonMeters` (1e-6 m) of the min/max onto the bound, and the selection uses `<= maxDistanceMeters` like the solver, so a
saturated beacon stays in on every platform. The only recorded difference is `rssi-only`, where RSSI-saturated beacons (already exactly 11
before) now count too. Tolerances and tests are unchanged. The benchmark baseline (trilateration-r2) still passes.

### Tolerance policy for cross-platform comparisons

1. Same platform and toolchain: replay and golden comparisons are exact (Float bit patterns or `==`). Determinism tests
   (replay twice) stay exact on every platform.
2. Across platforms: baselines committed from a macOS run are compared with these tolerances: positions 1e-3 m,
   confidence and probabilities 1e-4, derived metrics (means, percentiles, rates) 1e-3 relative, integer counts
   (reroutes, jumps, toggles) exactly. **These are provisional starting values.** Evidence so far: the nine scenarios
   of `docs/pilot-readiness/hardware/reports/0000-synthetic-baseline.md` (a macOS run) print identically on Linux
   at the two-decimal precision of the `REPLAY` line (simulated data, not a measurement). The deviation below that
   precision was not measured: it needs the full-precision macOS values (open task 6.2, `(Lokal: macOS/Xcode)`).
   After that run each tolerance becomes ten times the observed maximum, not below 1e-6.
3. Tests that assert thresholds (`XCTAssertLessThan(p95, 3)`) are unchanged.
4. New baseline and golden tests compare floats only through `assertClose(_:_:accuracy:)` and
   `assertReplayMetricsClose` of `IndooroNavigationTestKit` (`ReplayTolerance` holds the three classes; a failure message
   names the class).

## Property and fuzz tests (add-swift-core-property-and-fuzz-tests)

The portable core has seeded property and fuzz tests next to the example tests. They need no package: the runner is the
test-only target `IndooroPropertyKit` (Foundation only, no XCTest, not a product). It holds `SplitMix64`, `forAll`,
`JSONMutator` (byte flip, truncation, line duplication and swap, `"type"` token swap, control characters, nesting bomb,
long line) and generators (random Unicode, UUID spellings, polylines). `IndooroNavigationTestKit` re-exports it and adds
`RandomLayouts` (seeded store layouts, 6 to 40 cells per side) and `assertProperty`; `IndooroModelsTests` has its own copy of
`assertProperty` because it must not import the TestKit (which depends on Navigation).

```text
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit
swift test --filter PropertyTests                                   # all property tests
swift test --filter 'PropertyTests|FuzzTests'                        # plus the layout fuzz test
INDOORO_PROPERTY_ITERATIONS=2000 swift test --filter KalmanFilterPropertyTests
INDOORO_PROPERTY_SEED=<seed> swift test --filter <TestClass>        # replay exactly one case
```

Rules: the base seed is fixed (`0x1D000001`) and the seed of case `i` is derived from the base seed, the property name and `i`
(own FNV-1a and SplitMix64 step, never `hashValue`), so the same cases run on macOS and Linux. Generators use only
`SplitMix64`; no `Double.random`, no `Set` or dictionary iteration order, no clock. `INDOORO_PROPERTY_ITERATIONS` overrides the
per-property count (default 200; graph properties use 60, parser properties 100); an invalid or non-positive value is ignored with
one line on stderr. A failure reads `<property> case <i> seed <s>: <detail>`; run it again with `INDOORO_PROPERTY_SEED=<s>`.
Early cases are small (`growingSize`), which is the only shrinking.

| Id | Subject | Where |
| --- | --- | --- |
| P1 | `BeaconUUIDNormalizer`: spellings, idempotence, arbitrary text | `IndooroModelsTests/UUIDNormalizerPropertyTests` |
| P2, P3 | `NavigationRecordLine`: round trip with unknown, blank and CRLF lines; mutated input, nesting bomb, 1 MB line | `RecordingParserPropertyTests` |
| P4 | `RecordingMetadata` against an ASCII oracle, label ranges, `appString`, `deviceModelString`, `osString` | `RecordingMetadataPropertyTests` |
| P5 | `LayoutData` decoding of mutated fixtures | `IndooroModelsTests/LayoutDecodingFuzzTests` |
| G1 | `PortableSIMD` algebra | `IndooroModelsTests/PortableSIMDPropertyTests` |
| G2, G3 | `IndoorGraph.project`, `nearestNode` against brute force | `SegmentProjectionPropertyTests` |
| G4, G5, G6 | graph independent of element order, route symmetry and triangle inequality, `unreachableShelves` | `GraphRoutingPropertyTests` |
| G7 | `TourPlanner.order` on obstacle layouts | `TourOrderPropertyTests` |
| F1 | `KalmanFilter` bounds, convergence, `reset`, characterisation of non-finite input | `KalmanFilterPropertyTests` |
| F2 | `PoseFusionService` finiteness, smoothing, non-finite input, jump confirmations | `PoseFusionPropertyTests` |

Added properties are registered under their id in `PropertyRegistry` (`PropertyRegressionTests.swift`; `P1`, `G1`, `P5` are
replayed by `ModelsPropertyRegressionTests`). `IndooroNavigationTests/Resources/property-regressions.json` lists seeds that
every run replays (`property`, `seed`, `status` `fixed` or `known`, `expect` `pass` or `fail`, `reason`); an unknown property
id fails the test. A property that fails on production code is not weakened silently: write the narrowest true statement, add
a characterisation test whose comment says "documents current behaviour, not a requirement", add a `known` entry and list the
defect in the PR. Two defects whose symptom is a trap (`decodeFlexibleIntIfPresent`, `decodeFlexibleString` in
`LayoutData.swift`) cannot be replayed in process; they are described in the comment of `LayoutDecodingFuzzTests`.

To add a property: write `static func xN(environment: PropertyEnvironment = .current) -> PropertyFailure?` around
`forAll("XN", iterations:, environment:) { rng, caseIndex in ... return nil or "detail" }`, call it from a test with
`assertProperty(...)`, register the closure in `PropertyRegistry`. Pick a small iteration count when each case builds a graph.

Boundary: the properties of `BeaconPositionSolver`, `BeaconMeasurementStore` and `PositioningPipeline` belong to
`add-positioning-outlier-and-stale-beacon-handling` (EP-37), `MapMatcher` to EP-32, `EstimateQuality` to EP-34. Those changes may
use `forAll` or plain `SplitMix64` loops. Property tests are Linux and macOS portable; a macOS confirmation run
(`INDOORO_CORE_ONLY=1 swift test`) is still open (`(Lokal: macOS/Xcode)`).

## Positioning pipeline defects (fix-positioning-pipeline-defects)

New test classes, all with simulated inputs (regression values, not field accuracy):

| Class (package `IndooroKit`) | Target | Covers |
| --- | --- | --- |
| `PositionAgeOutTests` | IndooroNavigationTests | display states live / lastKnown / unknown, hold time 6.0 s, estimator reset on the unknown edge, recovery without crawl |
| `ReferenceRSSITests` | IndooroNavigationTests | precedence layout value, measured-power byte, advertised level, default; 1.0 m at the reference RSSI |
| `TimeConstantFilterTests` | IndooroNavigationTests | step response 63.2 %, rate independence, reset, `dt` clamp, determinism |
| `SyntheticFixtureConstantsTests` | IndooroNavigationTests | generator constants differ from the solver defaults; ranging 55-65 lines per beacon and 60 s |
| `NavigationReplayTests.testBlackoutAgesOut...` | IndooroNavigationTests | 20 s blackout: `unknownSeconds` about 12 s (20 s minus 2 s stale age minus 6 s hold), `maxLastKnownSeconds <= 6.0` |
| `BeaconIdentityMatchingTests` | IndooroPositioningTests | exact match, fallback only inside the same UUID, no fallback for layout beacons without UUID, name path closed for unmatched iBeacon frames |
| `IBeaconMeasuredPowerTests` | IndooroPositioningTests | measured-power byte parsing (0xC5 = -59, 24-byte frame rejected, 0x00 / 0x7F flagged invalid) |
| `FilterKindComparisonTests` | IndooroReplayTests | prints the `FILTERAB` table of the Kalman / time-constant A/B (no assertions) |

`IndooroPositioningTests` need CoreLocation-adjacent targets that SwiftPM only builds on Apple platforms (see `Package.swift`,
`coreOnly`). The files `BeaconCatalog`, `BeaconRadio`, `IBeaconAdvertisement`, `PositioningEngine` and their tests contain no
Apple-only API; they were compiled and run on Linux in a throw-away package that symlinks them (not committed). The macOS job
runs them in the normal package.

A/B switches for `NavigationReplayTests` (development only): `INDOORO_FILTER_KIND=kalman|timeConstant`,
`INDOORO_FILTER_TAU=<seconds>`; unset = package default.

Debug line of the live app: when beacons were ranged that match no layout beacon, `BeaconManager` writes the five most frequent
unmatched identities with counts to the debug log (`Nicht zugeordnete iBeacons (Top 5): ...`, written at most every 10 s;
`(Lokal: macOS/Xcode)`, unverified here). The post-session checklist asks that this list is empty or explained.

## Grid Bayes strategy (add-grid-bayes-position-estimator)

`gridBayes` (`IndooroNavigation/GridBayes/`) is a candidate strategy behind a flag. It is registered in
`PositioningStrategyRegistry` but not app-selectable (the DEBUG wiring in the app is open, `(Lokal: macOS/Xcode)`); the
default is `trilateration` (`StabilizedNavigationConfig.positioningStrategy`). Try it headless:

```text
swift run --package-path swift/indooro-EinkaeuferFinal/Packages/IndooroKit indooro-replay <recording.jsonl> \
  --layout <layout.json> --strategy gridBayes --out DIR
```

Its output rows fill `spreadMeters`, `aisleID` and `aisleProbability`; two runs write identical files. All numbers from
synthetic recordings are SIMULATED.

Test classes (target `IndooroNavigationTests` unless noted): `GridBayesNumericsTests`, `GridBayesConfigTests`,
`GridBayesModelTests` (incl. aisle labels against `spatial/vectors/aisles.json`), `GridBayesPredictionTests`,
`GridBayesLikelihoodTests`, `GridBayesOutputTests`, `GridBayesSchedulerTests`, `GridBayesCrossCheckTests`,
`GridBayesDeterminismTests`, `GridBayesPerformanceTests` (information values only), `GridBayesReplayTests`
(`IndooroReplayTests`).

Cross-check vectors (Python prototype `OffsetGridBayesFilter`, SIMULATED), regenerate and verify:

```text
python -I tools/sim-lab/experiments/make_gridbayes_vectors.py \
  --out swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/gridbayes-vectors
cd tools/sim-lab && python -m pytest tests/test_gridbayes_vectors.py   # regeneration equals the committed files (1e-12)
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter GridBayes   # prints the observed maxima (GRIDBAYES ...)
```

Needs numpy 2.5.5 and scipy 1.18.1 (`tools/sim-lab/constraints.txt`). The vector directory is covered by the existing
`.copy("Resources")` of the test target, and Linux loads it through `Bundle.module`. Tolerances: marginal, offset marginal,
aisle mass, confidence 1e-9; mean and spread radius 1e-6 m (observed maxima are about 1e-14); change a tolerance only with a
comment and the observed maximum. A changed prototype fails the Python test until the vectors are regenerated and the Swift
tests are re-run. `GridBayesPerformanceTests` honours `INDOORO_GRIDBAYES_PERF_UPDATES` (default 1000, 100 in debug builds);
run it in release for representative numbers: `swift test -c release -Xswiftc -enable-testing --filter GridBayesPerformance`.
Notes and findings: `docs/engineering/research/grid-bayes-implementation.md`.

## Navigation quality and aisle confidence (use-aisle-confidence-in-navigation)

All inputs simulated or synthetic; the aisle lookup is injected (`NavigationAisleLookup`), the Swift implementation is `SpatialAisles`, conformance-tested in `SpatialAisleVectorTests`.

| Class (package `IndooroKit`) | Target | Covers |
| --- | --- | --- |
| `NavigationQualityTests` | IndooroNavigationTests | documented defaults of `NavigationQualityConfig`, trilateration spread mapping, no quality input = existing path, state machine (hysteresis, hold, manual position, unknown, messages, halo clamp) |
| `AisleTrackerTests` | IndooroNavigationTests | sustained switch at 2.0 s, oscillating posterior, margin, freeze, loss, tie and id 0 |
| `RouteAisleEvidenceTests` | IndooroNavigationTests | aisle evidence for off-route: lateral noise, wrong aisle with posterior (switch 2.0 s, reroute 4.5 s), flag off, trilateration, open area, junction, walking away, bounded lock escape |
| `ReplayQualityMetricsTests` | IndooroNavigationTests | determinism of the new replay metrics, quality CSV, `QUALITY` comparison lines (see `BASELINE.md`) |
| `SnapshotTickAdapterTests` (additions) | IndooroPositioningTests | tick carries trilateration quality (spread 4.6 m from residual 0.8 and geometry 0.5), absent without solver values (runs on Linux) |
| `scripts/field/test_tune_quality_thresholds.py` | `python3 -I -m unittest discover scripts/field` | reliability table, deterministic output, bad input |

Replay output of the default path is unchanged: golden traces and `NavigationReplayTests` thresholds were not touched, so no
re-recording was needed.

## Spatial conformance vectors (Swift)

Two runners check Swift against the shared vectors `spatial/vectors/*.json` (schema `indooro-spatial-vectors/1`, change
`define-spatial-store-model`). The vectors are hand-derived or generated by the Python reference, not measurements.

| Class (package `IndooroKit`, target `IndooroNavigationTests`) | Compares |
| --- | --- |
| `SpatialGridVectorTests` | `expected.grid`, `blockedRows`, `components`, derived from `LayoutGraphSnapshot(revision:layout:)` (the app path) |
| `SpatialAccessVectorTests` | `expected.targets` (`ShelfAccessCells`) |
| `SpatialVectorFilesTests` | the shared locator and decoder `SpatialVectorFiles` |

```bash
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit
swift test --filter 'SpatialGridVectorTests|SpatialAccessVectorTests|SpatialVectorFilesTests'
# other vector directory (default: found by walking up from the test file; set means exclusive, no fallback):
INDOORO_SPATIAL_VECTORS_DIR=/path/to/spatial/vectors swift test --filter SpatialGridVectorTests
```

Each runner prints one line (`SPATIAL grid vectors compared=N skipped=[...] notModelFiles=[...] notDerivableInSwift=[...]`).
Missing vectors, fewer than 40 model cases or too few compared cases are failures, never skips. The vectors are read by
path, not copied as SwiftPM resources (one source for four languages); a test bundle moved away from the checkout fails.

Known divergences are the table `SpatialGridVectorTests.knownDivergences` (case id, field, reason, section of
`spatial/DIVERGENCES.md`). A listed case is still evaluated and must differ: when it matches, the test fails with
"stale divergence entry ... remove the entry" (for example after EP-06 stops `poi` from blocking). To add an entry, the
difference must be documented in `spatial/DIVERGENCES.md` or recorded in the pull request ("undocumented, see PR #n").
`SpatialAccessVectorTests` keeps its own table. Vectors are never edited from the Swift side: a rule change changes the
vectors and all implementations in its own change.

Not covered by passing these runners: `expected.entrances`, `expected.aisles`, `aisleAt` (Swift has no entrance-cell or
aisle derivation), `reachability.json` and `route-order.json` (other schemas, other runners), cases with a layout
`boundary` (no outline rule in the iOS graph).

The vector `invalid-size-ignored-and-missing-size` is conformant in both runners (elements without `x`/`y` are dropped at decode time, non-positive sizes are ignored by `IndoorGraphBuilder.hasUsableGeometry`); `blocking-types-6x3` (`poi`) stays the only listed divergence.

## Offline store package (add-ios-offline-store-package-client)

`IndooroOfflinePackageTests` (Linux and macOS, `swift test --filter IndooroOfflinePackageTests`) cover the portable core
of the per-store offline package: `OfflineSHA256` against the NIST vectors (empty, `abc`, the 448-bit message, one million
`a`, lengths 55 to 65), manifest validation, the verified set store with its staging swap and eviction, the sync engine
with a scripted fake transport (version drift, 404, 503, interrupted writes leave the stored set byte-identical), the
offline catalogue search, the schedule, the layout source choice and the "Stand vom" text. A source scan fails when a file
of the target imports `CryptoKit`, `Security`, `os`, `UIKit` or `SwiftUI`. Offline behaviour check on a device (open a
store online, wait for the sync, enable flight mode, restart: "Offline-Paket vom ...", search and routing work) is a manual
task (`tasks.md` 6.2); the Apple adapter and app wiring are tagged `(Lokal: macOS/Xcode)`.

## Offers and optional offer stops (EP-80)

Linux (`swift test` in `Packages/IndooroKit`): `StoreOfferDecodingTests` (tolerant decoding of `GET /mobile/stores/{id}/offers`),
`OfferStopRulesTests` (stop decision, `OfferValidity`, `OfferCachePolicy`, `OffersSchedule`, German `OfferTexts`) and
`OfferItemCodingTests` (offer item fields, old stored lists, transfer). Not run on Linux and unverified until a macOS run:
`StoreOffersEndpointTests` (Apple-only target). The offer UI (section "Aktionen in diesem Markt", card, button
"Als Stopp hinzufügen", coordinator, trigger points) is not implemented yet; its checks are tasks 4.x of the change.
