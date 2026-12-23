# ios-client-architecture delta

## RENAMED Requirements

- FROM: `### Requirement: App shell uses a five-tab navigation`
- TO: `### Requirement: App shell tabs follow the feature profile`
- FROM: `### Requirement: Feature stores are owned by the root view`
- TO: `### Requirement: Feature stores are owned by AppModel`

## MODIFIED Requirements

### Requirement: App shell tabs follow the feature profile
WHEN the app launches, the iOS app SHALL present a `TabView` (`ContentView`) with the tabs „Einkauf“ (`bag`), „Suchen“ (`magnifyingglass`), „Rezepte“ (`fork.knife`, only WHEN `AppEnvironment.allowsExtendedFeatures` is true, that is profile `full`) and „Karte“ (`map`) in this order: three tabs in the shipped profile `pilot`, four in profile `full`. The app SHALL select „Einkauf“ initially, SHALL hide the tab bar on the „Karte“ tab WHILE a shopping tour is active, SHALL tint the app with the brand text color (`Theme.Colors.brandText`), and SHALL use the light color scheme (`UITestSupport.colorScheme`; dark only through the Debug-only `-uiTestingDarkAppearance` test argument).

#### Scenario: App starts in the shipped pilot profile
- **GIVEN** the app is launched with profile `pilot` and without an incoming document
- **WHEN** the first screen of the tabs is rendered
- **THEN** „Einkauf“ is selected and the tab bar shows „Einkauf“, „Suchen“ and „Karte“

#### Scenario: App starts in the full profile
- **GIVEN** the app is launched with profile `full`
- **WHEN** the tab bar is rendered
- **THEN** it shows „Einkauf“, „Suchen“, „Rezepte“ and „Karte“

#### Scenario: Map during a tour
- **GIVEN** a shopping tour is active
- **WHEN** the „Karte“ tab is selected
- **THEN** the tab bar is hidden and the tour sheet offers the way back to „Liste“ and „Produkt suchen“

### Requirement: Feature stores are owned by AppModel
The iOS app SHALL create exactly one `AppModel`, which SHALL create exactly one instance each of `StoreContext`, `BeaconManager`, `NavigationSession`, `ShoppingListManager`, `ShoppingSessionManager`, `RecipeStore`, `StudySessionStore` and `UpsellModel`, plus two independent `ProductSearchStore` instances (one for the „Suchen“ tab, one for the map search), and SHALL wire them to each other. Views SHALL read the stores and call intents of `AppModel`; no view SHALL wire two stores together. Navigation state (selected tab, shown product, store picker) SHALL live in `AppRouter`, and store, floor plan, layout revision and navigation graph SHALL live in `StoreContext`.

#### Scenario: Map search and tab search run in parallel
- **GIVEN** the customer has results in the „Suchen“ tab
- **WHEN** the customer searches on the map
- **THEN** the results of the „Suchen“ tab remain unchanged because the two use separate search stores

#### Scenario: Floor plan changes while a tour is active
- **GIVEN** a shopping tour is active
- **WHEN** `StoreContext` applies another floor plan or `ShoppingListManager.revision` changes
- **THEN** `AppModel` re-synchronizes the tour (position changes reach the tour only through `NavigationSession`)

### Requirement: Cross-tab navigation actions are centralized
`AppModel` SHALL implement the actions „show product on map“, „add product to list“, „add upsell suggestion“, „start tour“, and „stop tour“. WHEN a product is shown on the map, the iOS app SHALL stop an active tour, set the target product, select the „Karte“ tab, and clear the map search; the results of the „Suchen“ tab SHALL remain. WHEN a tour starts, the iOS app SHALL select the list, reset the upsell session, clear the target product, request opening the store map, select the „Karte“ tab, and clear both product searches; IF no store is active THEN it SHALL open the only released store when exactly one exists and otherwise show the store picker.

> **Status 2026-12-12 — PROFILE full ONLY:** the action „add upsell suggestion“ and the upsell session reset have an effect only in profile `full`; `UpsellModel` returns early when `AppEnvironment.allowsExtendedFeatures` is false (shipped profile `pilot`). Tracked: none.

#### Scenario: Product is shown on map from planning
- **GIVEN** a shopping session is active
- **WHEN** the customer taps a search result
- **THEN** the session stops, the map tab opens, and the route targets that product

#### Scenario: Tour is started from the shopping tab
- **GIVEN** a list has at least one open item
- **WHEN** the customer taps „Einkauf starten“
- **THEN** the map tab opens with the tour sheet and the first stop as route target

### Requirement: Indooro shopping-list document type is registered
The iOS app SHALL export the uniform type `at.ac.htl.leonding.indooro.shopping-list` conforming to `public.json` with file extension `indoorolist` and MIME type `application/vnd.indooro.shopping-list+json`, SHALL register as owner and editor of that type, SHALL support opening documents in place, and WHEN a file URL is opened THEN the app SHALL decode it as a transfer package and select the „Einkauf“ tab.

#### Scenario: Customer opens a shared list from Files or AirDrop
- **GIVEN** a valid `.indoorolist` file
- **WHEN** iOS hands the URL to the app
- **THEN** the „Einkauf“ tab shows the import preview for that package

#### Scenario: Customer opens an invalid file
- **GIVEN** a `.indoorolist` file that cannot be decoded
- **WHEN** iOS hands the URL to the app
- **THEN** the „Einkauf“ tab shows the alert „Aktion fehlgeschlagen“ with the localized transfer error

### Requirement: Bundled layout guarantees a first map
The iOS app SHALL bundle `Resources/layout.json` and SHALL apply it synchronously when `StoreContext` is created, before any network request completes, so the indoor map always has a layout to render.

> **Status 2026-12-22 — PARTLY MET:** on a first start without network and without a stored store, the store picker covers the app and cannot be closed (`AppModel.cancelStorePicker` needs an active store), so the customer does not see the bundled map. Tracked: KI-27.

#### Scenario: App starts offline
- **GIVEN** the device has no network connection and no stored store
- **WHEN** the app starts
- **THEN** `StoreContext` holds the bundled floor plan with source `bundle` while the store picker is shown

#### Scenario: Bundle layout is missing
- **GIVEN** the bundle does not contain a readable `layout.json`
- **WHEN** the bundled floor plan is requested
- **THEN** no floor plan is applied and the failure is written to the network log

### Requirement: Pilot flows are covered by UI tests in fixture mode
The iOS project SHALL contain the UI test target `MCindooroAppUITests`. Launched with `-uiTesting`, the app SHALL run without BLE ranging and permission prompts and SHALL read its data from the fixture mock server `scripts/dev/mock_mobile_api.py` (dataset `ui-test-store`, `127.0.0.1:18090`, started by `scripts/ios/run-ui-tests.sh`); the tests probe the mock before each test (`UITestSupport.assertMockAvailable`). UI tests SHALL cover product search with special characters, shelf location text, tour start from the entrance, completing a stop, setting the position with „Ich bin hier“, and offline start, and SHALL run in CI for pull requests to `pilot/first-store`, `main` and `eng/integration`.

> **Status 2026-12-22 — UNVERIFIED:** the tests under `MCindooroAppUITests` were changed towards the three-tab flow, but the change has not recorded a complete run (tasks 3.4 and 4.1). Tracked: rebuild-ios-shopper-experience.

#### Scenario: Tour regression
- **GIVEN** a pull request breaks the route fallback after „Alles gefunden“
- **WHEN** CI runs the UI tests
- **THEN** the tour test fails and the workflow reports failure

### Requirement: Main iOS screens are audited for accessibility
The canonical app at `swift/indooro-EinkaeuferFinal/` SHALL use `MCindooroAppUITests/AccessibilityAuditUITests` to call XCUITest `performAccessibilityAudit` on the main screens (store picker, store map, product search, shopping list, settings, onboarding) with `-uiTesting`, deterministic fixtures and no dependency on live network, BLE or permission prompts. The audits SHALL run in the dedicated workflow `.github/workflows/ios-a11y-audit.yaml` nightly and on demand (`workflow_dispatch`), not in pull-request CI, because a macOS audit cycle takes about 35 minutes and iOS 26 audit findings vary between runs. Reported audit issues SHALL fail the audit run and publish an `.xcresult` artifact and a step summary identifying the screen and issue. Findings SHALL NOT be suppressed to make the audit pass; an exclusion is allowed only for a demonstrated false positive, matched to the exact element, with a comment giving the reason.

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

## REMOVED Requirements

### Requirement: Start dashboard summarizes the shopping context

**Reason**: The „Start“ tab was deliberately removed; `HomeDashboardView` no longer exists.

**Migration**: „Einkauf“ is the first tab and shows the list with its open items and stops; the running tour is on the „Karte“ tab; the help is „Hilfe“ in the „Mehr“ menu of the list.
