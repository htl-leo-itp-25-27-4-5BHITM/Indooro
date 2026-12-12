# ios-client-architecture Specification

## Purpose
Defines the structural and platform contract of the canonical Indooro iOS customer app: source tree and build baseline, feature-profile tab shell (four tabs in the shipped `pilot` profile, five in `full`), store ownership and cross-tab actions, runtime permissions, document type registration, bundled layout fallback, and bounded in-app debug logging.
## Requirements
### Requirement: Canonical iOS source tree is explicit
The project SHALL treat `swift/indooro-EinkaeuferFinal/indooroApp` with the Xcode project `swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj`, scheme `MCindooroApp`, and bundle identifier `at.ac.htl.leonding.indooroswift2` as the only canonical iOS customer app. The trees `swift/indooro-/indooroApp` and `swift/indooroApp/indooroApp` SHALL be treated as legacy references that receive no new features.

#### Scenario: A change targets the iOS app
- **GIVEN** a proposal modifies iOS customer behavior
- **WHEN** its tasks name Swift files or build commands
- **THEN** they reference `swift/indooro-EinkaeuferFinal` and the `MCindooroApp` scheme

#### Scenario: A legacy tree differs from the canonical tree
- **GIVEN** `swift/indooro-` contains a fix that the canonical tree lacks
- **WHEN** the behavior is evaluated against OpenSpec
- **THEN** only the canonical tree counts as implemented behavior

### Requirement: iOS build baseline is declared
The canonical iOS app SHALL build as a SwiftUI application with deployment target iOS 18.5, targeted device families iPhone and iPad, automatic signing, and Xcode file-system-synchronized groups. The app SHALL declare portrait and landscape orientations on iPhone and all four orientations on iPad.

#### Scenario: Simulator build is executed
- **GIVEN** Xcode with an iOS 18.5 or later simulator SDK is installed
- **WHEN** `xcodebuild -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' build` runs
- **THEN** the build produces the `MCindooroApp` application, resolving the remote packages `swift-openapi-runtime` and `swift-openapi-generator` through the local package `Packages/IndooroKit` (the command needs `-skipPackagePluginValidation` for the generator plugin)

#### Scenario: A newer API is adopted
- **GIVEN** the deployment target is iOS 18.5
- **WHEN** a change uses an API introduced after iOS 18.5
- **THEN** the change guards the call with availability checks or raises the deployment target through an OpenSpec delta

### Requirement: App shell uses a five-tab navigation
WHEN the app launches, the iOS app SHALL present a `TabView` whose content depends on the feature profile (`IndooroFeatureProfile` in `Info.plist`, parsed by `AppEnvironment`; `AppEnvironment.allowsExtendedFeatures` is true only for `full`). Profile `full` SHALL show the tabs „Start“ (`house.fill`), „Planung“ (`plus.circle.fill`), „Rezepte“ (`fork.knife`), „Einkaufen“ (`checklist.checked`), and „Karte“ (`map.fill`) in this order. Profile `pilot` SHALL show the same tabs without „Rezepte“ (four tabs: „Start“, „Planung“, „Einkaufen“, „Karte“). The shipped build uses profile `pilot` (`Info.plist` sets `IndooroFeatureProfile` to `pilot`, no build-configuration override). The app SHALL select „Start“ initially, SHALL apply the tint color RGB(0.12, 0.46, 0.39), and SHALL use the light color scheme (`UITestSupport.colorScheme`; dark only through the Debug-only `-uiTestingDarkAppearance` test argument).

#### Scenario: App starts in the shipped pilot profile
- **GIVEN** the app is launched with profile `pilot` and without an incoming document
- **WHEN** the first frame is rendered
- **THEN** the „Start“ tab is selected and four tabs are visible in the tab bar, without „Rezepte“

#### Scenario: App starts in the full profile
- **GIVEN** the app is launched with profile `full` and without an incoming document
- **WHEN** the first frame is rendered
- **THEN** the „Start“ tab is selected and all five tabs are visible in the tab bar

#### Scenario: Dashboard shortcut is used
- **GIVEN** the „Start“ tab is visible
- **WHEN** the customer taps the planning, shopping, or map card (or, in profile `full`, the recipe card)
- **THEN** the corresponding tab becomes selected without resetting the state of the other tabs

### Requirement: Start dashboard summarizes the shopping context
The „Start“ tab SHALL show the Indooro brand header, the headline „Finde alles. Schnell und einfach.“, the selected shopping list with its open and completed counts, an active-tour card WHILE a shopping session is active, entry cards for the store map and, in profile `full` only, for recipes, and a tutorial sheet titled „So nutzt du Indooro am einfachsten“ that is dismissed with „Fertig“.

#### Scenario: Shopping tour is active
- **GIVEN** a shopping session has a current stop
- **WHEN** the „Start“ tab is shown
- **THEN** the „Aktive Einkaufstour“ card shows the list name, current stop title, remaining stops, remaining products, and unresolved products

#### Scenario: No shopping tour is active
- **GIVEN** no shopping session is active
- **WHEN** the „Start“ tab is shown
- **THEN** the active-tour card is not shown and the planning entry remains available

### Requirement: Feature stores are owned by the root view
The iOS app SHALL create exactly one instance each of `BeaconManager`, `ShoppingListManager`, `ShoppingSessionManager`, `RecipeStore`, and `UpsellModel` (formerly `UpsellSuggestionStore`), plus two independent `ProductSearchStore` instances (one for the map tab, one for the planning tab), as state objects of the root `ContentView`, and SHALL pass them explicitly to the tab views that need them.

#### Scenario: Map search and planning search run in parallel
- **GIVEN** the customer has results in the planning tab
- **WHEN** the customer searches on the map tab
- **THEN** the planning results remain unchanged because the two tabs use separate search stores

#### Scenario: Layout changes while a tour is active
- **GIVEN** a shopping session is active
- **WHEN** `BeaconManager.layoutRevision` or `ShoppingListManager.revision` changes
- **THEN** the root view re-synchronizes the shopping session snapshot (position changes reach the session through `NavigationSession.attach`, not through the root view)

### Requirement: Cross-tab navigation actions are centralized
The root view SHALL implement the actions „focus product on map“, „add product to list“, „add upsell suggestion“, „start shopping session“, and „stop shopping session“. WHEN a product is focused on the map, the iOS app SHALL stop an active shopping session, set the target product, select the „Karte“ tab, and clear the map search. WHEN a shopping session starts, the iOS app SHALL select the list, reset the upsell session, clear the target product, request opening the last store layout, select the „Karte“ tab, and clear both product searches.

> **Status 2026-12-12 — PROFILE full ONLY:** the action „add upsell suggestion“ and the upsell session reset have an effect only in profile `full`; `UpsellModel` returns early when `AppEnvironment.allowsExtendedFeatures` is false (shipped profile `pilot`). Tracked: none.

#### Scenario: Product is shown on map from planning
- **GIVEN** a shopping session is active
- **WHEN** the customer chooses „Auf Karte zeigen“ for a product
- **THEN** the session stops, the map tab opens, and the route targets that product

#### Scenario: Tour is started from the shopping tab
- **GIVEN** a list has at least one open item
- **WHEN** the customer taps „Tour starten“
- **THEN** the map tab opens with the tour panel and the first stop as route target

### Requirement: Runtime permissions are declared with German usage descriptions
The iOS app SHALL declare `NSBluetoothAlwaysUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSCameraUsageDescription`, and `NSMotionUsageDescription` with German explanations of beacon search, iBeacon measurement, AR navigation, and motion-based positioning. The app SHALL request only When-In-Use location authorization.

#### Scenario: Location authorization is not determined
- **GIVEN** the app starts for the first time
- **WHEN** `BeaconManager` initializes
- **THEN** the app requests no location authorization (positioning is „Ohne Ortung“ at start)

#### Scenario: Customer switches to „Mit Ortung“
- **GIVEN** location authorization is not determined
- **WHEN** the customer selects „Mit Ortung“ in the settings sheet
- **THEN** the app requests When-In-Use authorization and does not request Always authorization

#### Scenario: Location authorization is denied
- **GIVEN** location authorization is denied or restricted and positioning is „Mit Ortung“
- **WHEN** positioning starts
- **THEN** the app publishes „Bitte Standortfreigabe erlauben, damit iBeacon-Ranging funktioniert.“ and stops heading updates

#### Scenario: Location services are disabled
- **GIVEN** system location services are disabled
- **WHEN** positioning starts
- **THEN** the app publishes „Ortungsdienste sind deaktiviert. iBeacon-Ranging braucht Standortfreigabe.“

### Requirement: Indooro shopping-list document type is registered
The iOS app SHALL export the uniform type `at.ac.htl.leonding.indooro.shopping-list` conforming to `public.json` with file extension `indoorolist` and MIME type `application/vnd.indooro.shopping-list+json`, SHALL register as owner and editor of that type, SHALL support opening documents in place, and WHEN a file URL is opened THEN the app SHALL decode it as a transfer package and select the „Einkaufen“ tab.

#### Scenario: Customer opens a shared list from Files or AirDrop
- **GIVEN** a valid `.indoorolist` file
- **WHEN** iOS hands the URL to the app
- **THEN** the „Einkaufen“ tab shows the import preview for that package

#### Scenario: Customer opens an invalid file
- **GIVEN** a `.indoorolist` file that cannot be decoded
- **WHEN** iOS hands the URL to the app
- **THEN** the „Einkaufen“ tab shows the alert „Aktion fehlgeschlagen“ with the localized transfer error

### Requirement: Bundled layout guarantees a first map
The iOS app SHALL bundle `Resources/layout.json` and SHALL apply it synchronously during `BeaconManager` initialization before any network request completes, so the indoor map always has a layout to render.

#### Scenario: App starts offline
- **GIVEN** the device has no network connection
- **WHEN** the app starts
- **THEN** the indoor map renders the bundled layout and the layout description starts with „Bundle-Layout“

#### Scenario: Bundle layout is missing
- **GIVEN** the bundle does not contain `layout.json`
- **WHEN** the bundle fallback is requested
- **THEN** the layout description is „Kein Bundle-Layout verfuegbar“ and the loading indicator stops

### Requirement: In-app debug log is bounded
The positioning manager SHALL keep an in-memory debug log of at most 80 lines with `HH:mm:ss.SSS` timestamps, SHALL rate-limit repeated keyed messages by a per-key minimum interval, SHALL append log lines on the main thread only, and SHALL allow clearing the log.

#### Scenario: Log exceeds limit
- **GIVEN** the debug log contains 80 lines
- **WHEN** another message is appended
- **THEN** the oldest line is removed

#### Scenario: Repeated advertisement message
- **GIVEN** a keyed message was logged less than its minimum interval ago
- **WHEN** the same key is logged again
- **THEN** the new message is dropped

### Requirement: App logic is covered by an XCTest target and CI
The iOS project SHALL contain the unit test target `MCindooroAppTests` hosted by `MCindooroApp`, with tests for backend response decoding from JSON fixtures, shopping list persistence and merging, feature profile and environment parsing, search URL building and study export formatting. A CI workflow SHALL run `swift test` for the navigation package and the app unit tests on a macOS runner for every pull request to `pilot/first-store`, `main` and `eng/integration`, and a failing test SHALL fail the workflow. A second workflow (`swift-linux.yaml`) SHALL run `swift build --build-tests` and `swift test` for the portable targets of `Packages/IndooroKit` (`IndooroModels`, `IndooroNavigation`, `IndooroUpsell`) on `ubuntu-24.04` in the official Swift container, so navigation and positioning logic is testable without a Mac.

#### Scenario: Decoding regression
- **GIVEN** a change renames a field in `MobileLayoutResponse`
- **WHEN** a pull request is opened
- **THEN** the fixture-based decoding test fails and the CI workflow reports failure

#### Scenario: Windows contributor
- **GIVEN** a team member without a Mac opens a pull request that touches shared JSON fixtures
- **WHEN** CI runs
- **THEN** the Swift tests run on the macOS runner and their result is visible in the pull request

#### Scenario: Navigation logic change without a Mac
- **GIVEN** a contributor on Linux changes `IndooroNavigation/PositioningPipeline.swift`
- **WHEN** the configured workflows run for the pull request
- **THEN** the Linux job runs the portable package tests and reports the result, and the macOS job additionally runs the full suites

### Requirement: Pilot flows are covered by UI tests in fixture mode
The iOS project SHALL contain the UI test target `MCindooroAppUITests`. Launched with `-uiTesting`, the app SHALL run without BLE ranging and permission prompts and SHALL read its data from the fixture mock server `scripts/dev/mock_mobile_api.py` (dataset `ui-test-store`, `127.0.0.1:18090`, started by `scripts/ios/run-ui-tests.sh`); the tests probe the mock before each test (`UITestSupport.assertMockAvailable`). UI tests SHALL cover product search with special characters, shelf location text, tour start from the entrance, completing a stop, setting the position with „Ich bin hier“, and offline start, and SHALL run in CI for pull requests to `pilot/first-store`, `main` and `eng/integration`.

#### Scenario: Tour regression
- **GIVEN** a pull request breaks the route fallback after „Erledigt“
- **WHEN** CI runs the UI tests
- **THEN** the tour test fails and the workflow reports failure

### Requirement: iOS layout and copy consistency
The iOS app SHALL render every screen without clipped or overlapping content on the smallest and largest supported iPhone, with Dynamic Type up to accessibility sizes where text is shown, in light mode (the shipped app forces the light color scheme; dark mode is exercised only through the Debug-only `-uiTestingDarkAppearance` test argument), and SHALL use consistent German copy and button styles.

#### Scenario: Smallest supported iPhone
- **WHEN** a user opens any main screen on the smallest supported iPhone simulator
- **THEN** no text is truncated without a way to read it and no control overlaps another

### Requirement: Main iOS screens are audited for accessibility
The canonical app at `swift/indooro-EinkaeuferFinal/` SHALL use `MCindooroAppUITests/AccessibilityAuditUITests` to call XCUITest `performAccessibilityAudit` on the main screens (Start, store map, product search, shopping list, settings, onboarding) with `-uiTesting`, deterministic fixtures and no dependency on live network, BLE or permission prompts. The audits SHALL run in the dedicated workflow `.github/workflows/ios-a11y-audit.yaml` nightly and on demand (`workflow_dispatch`), not in pull-request CI, because a macOS audit cycle takes about 35 minutes and iOS 26 audit findings vary between runs. Reported audit issues SHALL fail the audit run and publish an `.xcresult` artifact and a step summary identifying the screen and issue. Findings SHALL NOT be suppressed to make the audit pass; an exclusion is allowed only for a demonstrated false positive, matched to the exact element, with a comment giving the reason.

> **Status 2026-12-12 — PARTLY MET:** the workflow `.github/workflows/ios-a11y-audit.yaml` exists and runs nightly, but it has failed since 2026-12-05 on contrast and clipped text of the store-map zone labels (`MapZoneLabelLayout`); it gates no merge. Tracked: none.

#### Scenario: Nightly audit finds an issue
- **GIVEN** the nightly audit workflow runs against `main`
- **WHEN** `performAccessibilityAudit` reports an issue on a main screen
- **THEN** the audit run fails and uploads the `.xcresult` and log for triage, while pull-request CI stays unaffected

#### Scenario: Pull request CI skips the audits
- **GIVEN** a pull request that changes the iOS app
- **WHEN** the `swift-tests` job runs the app unit and UI tests
- **THEN** it skips `AccessibilityAuditUITests` and still runs all other UI tests

#### Scenario: On-demand audit of a branch
- **GIVEN** a developer fixed accessibility findings on a branch
- **WHEN** they dispatch `ios-a11y-audit.yaml` with that branch as `ref`
- **THEN** the audits run against that branch and report the remaining findings

### Requirement: UI test readiness waits cope with slow simulator runs
The shared UI test helper `UITestSupport.openStoreLayout` and the waits that follow it in `AccessibilityUITests.testMapSummaryAndTourPanelAtAccessibilityXXL` SHALL use a readiness waiter (`ReadinessWaiter`, Foundation only) that evaluates the awaited condition at least `minimumEvaluations` times (default 3) before it may report a timeout, stops no later than a hard cap, and returns a trace of every evaluation (start time, duration, result). A timeout SHALL be reported only when the minimum number of evaluations has run and the budget (default 30 s) is used up, or when the hard cap (default 150 s) is reached. The failure message of the helper SHALL state the number of evaluations, their durations and the result of one re-check after the diagnostics, and SHALL NOT name the mock as the probable cause, because the mock is probed separately by `UITestSupport.assertMockAvailable()` before each test.

#### Scenario: One slow evaluation does not end the wait
- **GIVEN** a waiter with the default policy and a condition whose first evaluation takes 29 s and returns false
- **WHEN** the condition returns true on the second evaluation
- **THEN** the waiter returns `ready` with a trace of two evaluations

#### Scenario: A condition that never holds ends by budget after the minimum
- **GIVEN** a waiter with the default policy and a condition that always returns false and takes 1 s per evaluation
- **WHEN** the waiter runs
- **THEN** it returns `timedOut` with reason `budgetAfterMinimum` after the first evaluation that ends at or after 30 s, and the trace has at least 3 evaluations

#### Scenario: Slow evaluations end by the hard cap
- **GIVEN** a waiter with the default policy and a condition that always returns false and takes 60 s per evaluation
- **WHEN** the waiter runs
- **THEN** it returns `timedOut` with reason `hardCap` after 3 evaluations (180 s elapsed at the third check, cap 150 s reached after the third), and never starts a fourth

#### Scenario: Waiter terminates when the clock does not advance
- **GIVEN** a waiter whose clock always returns the same value and a condition that always returns false
- **WHEN** the waiter runs
- **THEN** it returns `timedOut` with reason `hardCap` after at most 200 evaluations

#### Scenario: Failure text carries the trace
- **GIVEN** a `timedOut` outcome with three evaluations of 29.1 s, 33.0 s and 31.5 s
- **WHEN** the helper builds its failure message
- **THEN** the message contains `3 Auswertungen`, the three durations and the hard cap, and does not contain `Mock läuft`

#### Scenario: A late card is reported as late
- **GIVEN** the store card appears after the waiter timed out but before the diagnostics finished
- **WHEN** the helper re-checks the card once after capturing the diagnostics
- **THEN** the test still fails, and the message says that the card was present after the diagnostics

#### Scenario: Readiness trace is visible in CI
- **GIVEN** the `swift-tests` job of `.github/workflows/ios.yaml` on a pull request that does not change app code
- **WHEN** the UI tests open a store through `UITestSupport.openStoreLayout`
- **THEN** the job log contains one `READINESS karte-filialkarte` trace line per call, with the number and durations of the evaluations, whether the wait succeeded or timed out

