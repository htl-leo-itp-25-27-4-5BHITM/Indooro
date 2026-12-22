# iOS app — agent guide

Verified against commit 57ba5533 (2026-12-12); the shopper flow (stores, tabs, search, list, map, tour) against 0c309146 (2026-12-22) by code reading. If code moved, fix this page in the same PR.

## 1 What it is
- Native SwiftUI shopper app `swift/indooro-EinkaeuferFinal` (bundle `at.ac.htl.leonding.indooroswift2`, iOS 18.5, iPhone + iPad). Built only with Xcode (`MCindooroApp.xcodeproj`); no SwiftPM target builds the app.
- Talks to the Quarkus mobile API (anonymous, no auth header). Shopping lists and positions stay on the device.
- Shipped feature profile is `pilot` (hard-coded in `swift/indooro-EinkaeuferFinal/indooroApp/Info.plist`, key `IndooroFeatureProfile`). Specs often describe `full` as if it were the product. Positioning math: see `docs/agents/ios-positioning.md`.
- NOT: `swift/indooro-` and `swift/indooroApp` (LEGACY trees, unused, do not edit).

## 2 Layout
Root: `swift/indooro-EinkaeuferFinal` (all paths below relative to it unless they start with `scripts/`, `api/`, `openspec/`).

| Path | Role |
|---|---|
| `swift/indooro-EinkaeuferFinal/indooroApp/App` | `indooroAppApp.swift` (`@main`), `AppModel.swift` (creates and connects all stores), `AppRouter.swift`, `AppDependencies.swift`, `AppEnvironment.swift` (+`AppEnvironment+API.swift`) |
| `swift/indooro-EinkaeuferFinal/indooroApp/Managers` | state: `StoreContext` (store list, active store, floor plan, graph), `BeaconManager` (radio, position, about 1470 lines), `SimulatedWalk` (DEBUG), `ShoppingListManager.swift` (two classes), `ProductSearchStore`, `RecipeStore`, `UpsellModel`, `StudySessionStore`, `ShadowPositioning`, `ShoppingPersistence` |
| `swift/indooro-EinkaeuferFinal/indooroApp/Utilities` | `NavigationSession`, `NavigationRecorder` (DEBUG), `LegacyGETEndpoint`, `PilotNetworking`, `ShoppingTransferService`, `AnchorPayload`, `ArrivalSuggestionDetector`, `AccessibilityText.swift`, `AccessibilityPalette.swift` |
| `swift/indooro-EinkaeuferFinal/indooroApp/Views/Main` | `ContentView`, `StorePickerView`, `StoreMapPage` (map tab shell), `MapView`, `SettingsSheet`, `RecipeFeatureViews`, `ShoppingTransferViews` |
| `swift/indooro-EinkaeuferFinal/indooroApp/Views/Shopping`, `swift/indooro-EinkaeuferFinal/indooroApp/Views/Search` | tab „Einkauf“ (`ShoppingPage`, `ShoppingItemRow`, `ShoppingListMenu`, `UpsellPromptSheet`) and tab „Suchen“ (`SearchPage`, `SearchResultRow`, `SearchCategory`: categories from the shelves of the active floor plan) |
| `swift/indooro-EinkaeuferFinal/indooroApp/Views/Map` | parts of the map page: `MapChrome` (store pill, position chip), `MapSearchPanel`, `TargetSheet` (searched product), `MapSheet`, `AnchorScanning`, `StoreFloorView`, `MapTexts` (`LayoutElement.productArea`, `RouteDistanceText`) |
| `swift/indooro-EinkaeuferFinal/indooroApp/Views/Tour` | `TourSheet`: running tour and finished state on the map tab |
| `swift/indooro-EinkaeuferFinal/indooroApp/Views/Components` | `StoreSwitcher`, `TabScreen` (page header and plain rows), `MapZoneLabels`, `ShelfView`, `GuidanceBannerView` (NOT WIRED), `PermissionBanner`, `PilotIntroduction`, `ProductSearchRow`, `ProductSearchFeedback` |
| `swift/indooro-EinkaeuferFinal/indooroApp/AR` | AR route preview (about 1.8k lines, hidden in pilot, no tests) |
| `swift/indooro-EinkaeuferFinal/indooroApp/DesignSystem/IndooroTokens.swift` | GENERATED from `design-tokens/build.mjs`; never edit by hand |
| `swift/indooro-EinkaeuferFinal/indooroApp/Localizable.xcstrings` | all UI strings, source language `de` |
| `swift/indooro-EinkaeuferFinal/indooroApp/UITestSupport.swift` | app-side test hooks (forced colour scheme) |
| `Config` | `Shared.xcconfig`, `Release.xcconfig`, `Debug-Local.xcconfig`, `Debug-LeoCloud.xcconfig` (set `INDOORO_API_BASE_URL`) |
| `MCindooroAppTests`, `MCindooroAppUITests` | unit (hosted) and UI tests |
| `swift/indooro-EinkaeuferFinal/Tests/IndooroNavigationCoreTests`, `swift/indooro-EinkaeuferFinal/Tests/IndooroPilotSupportTests` | `swift test` tests of app files via root `Package.swift` |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` | local SwiftPM package (below) |
| `Fixtures`, `NavigationFixtures` | API snapshots; replay/golden fixtures |
| `TESTING.md` | test notes (its top section "no MCindooroAppTests target" is wrong; target exists) |

Xcode: targets app, `MCindooroAppTests`, `MCindooroAppUITests`. Shared schemes `MCindooroApp`, `MCindooroApp (Local)`, `(LeoCloud)`, `(Release)`. App target: Swift 6, strict concurrency complete, default actor isolation MainActor; UI-test target Swift 5. Release/LeoCloud/Shared base URL is the LeoCloud host; Local is http://localhost:8080/api (ATS exception only there).

### IndooroKit modules (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources`)
| Module | Role | Portable (Linux) | Linked into app |
|---|---|---|---|
| `IndooroModels` | layout, store, product, recipe, shopping, upsell, offer models; `ShoppingListRefresh*`, `OfferStopRules` | yes | yes |
| `IndooroNetworking` | `APIClient` actor, `Endpoint`, `RetryPolicy`, `APIError`, typed endpoints, generated OpenAPI types | no (Apple) | yes |
| `IndooroPersistence` | `ShoppingListRepository`, `LayoutCacheStore` | no (Apple) | yes |
| `IndooroUpsell` | `UpsellPlanLogic` (pure) | yes | yes |
| `IndooroNavigation` | graph, A*, pipeline, strategies, session core, replay | yes | yes |
| `IndooroPositioning` | CoreLocation radio, `BeaconCatalog`, shadow `PositioningEngine` | no (Apple) | yes |
| `IndooroOfflinePackage` | manifest, SHA-256, store, sync service, catalogue search | yes | NO (not in app frameworks, zero imports) |
| `IndooroReplay`, `IndooroReplayCLI`, `IndooroDeviceOffsetsCLI` | headless replay and offset tools | yes | no (CLI/tests) |
| `IndooroNavigationTestKit`, `IndooroPropertyKit`, `IndooroTestSupport`, `IndooroUITestReadiness`, `IndooroPositioningTestSupport` | test support only | mostly yes | no |

Root `Package.swift` ("IndooroNavigationCore") compiles a few app files (`AppEnvironment.swift`, `PilotNetworking.swift`, `StudyModels.swift`, `StudySessionStore.swift`, `AppLog`, `AnchorPayload`, `AccessibilityText.swift`, `AccessibilityPalette.swift`, `ArrivalSuggestionDetector`, `TargetGuidance`) so they run under `swift test`. A new file in that list must stay free of UIKit/SwiftUI.

## 3 Entry points
- `swift/indooro-EinkaeuferFinal/indooroApp/App/indooroAppApp.swift` creates one `AppModel` and shows `ContentView(model:)`. `AppModel` creates every store once with one API client and holds all wiring between them; `ContentView` only composes tabs, sheets and alerts.
- One owner per fact: store, floor plan, graph -> `StoreContext`; position with source, tracking mode -> `BeaconManager.position`; plan, route, later legs -> `NavigationSession`; lists -> `ShoppingListManager`; tour list, route mode, undo -> `ShoppingSessionManager`; tab, store picker, shown product -> `AppRouter`.
- Tabs: `AppSection` (`shopping` = „Einkauf“, `search` = „Suchen“, `recipes`, `map`) in `AppRouter.swift`; `TabView` in `ContentView`. Add a tab: new `AppSection` case + tab in `ContentView`.
- Actions that touch more than one store are intents of `AppModel` (`selectStore`, `show(product:)`, `startRoute(to:)`, `startTour(listID:)`, `completeCurrentStop`, `undoLastStopCompletion`, `toggleItem`, ...). Views get it with `@Environment(AppModel.self)`. Tour progress and result: `ShoppingRouteSnapshot.tourProgress`, `tourSummary`.
- `AppDependencies` (live, preview, test factories) is the one injection point of `AppModel`.
- File open: `onOpenURL` in `ContentView` -> `AppModel.receiveShoppingTransfer` (`.indoorolist` only; no URL scheme).

### Feature profile (`AppEnvironment`)
`FeatureProfile` = `pilot` | `full`; `allowsExtendedFeatures` is true only for `full`. DEBUG override: UserDefaults key `IndooroFeatureProfileOverride` (UI tests pass `-IndooroFeatureProfileOverride full`). Gates (grep `allowsExtendedFeatures`):

| Gate | Effect in `pilot` |
|---|---|
| `ContentView` | no Rezepte tab; no upsell sheet (`activePrompt` nil) |
| `UpsellModel` (7 guards) | no plan request, no prompt, no events |
| `SettingsSheet` | AR entry hidden |
| `BeaconManager.useDetectedStore` | beacon store detection only sets `suggestedStore` (alert "Filiale erkannt"); no layout auto-load |

## 4 Feature map
Status per template. Tests are names in `MCindooroAppTests`, `MCindooroAppUITests` or Kit packages. UI tests run against the Python mock, not the real backend.

| Feature | Status | Key files and symbols | Spec capability | Tests |
|---|---|---|---|---|
| Shell, 3 tabs (pilot) / 4 (full) | UNVERIFIED (main specs still say 5; deltas in `rebuild-ios-shopper-experience`) | `ContentView`, `AppRouter` | `ios-client-architecture` | `AppRouterTests`, `LaunchSmokeUITests` |
| API client, typed endpoints | WORKS | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/APIClient.swift`, `RetryPolicy.swift` (GET retry only) | `ios-backend-integration` | `APIClientRetryTests`, `EndpointRequestTests` (Kit) |
| Store picker (first launch, change, restore) | UNVERIFIED (UI tests not recorded as run) | `StorePickerView`, `StoreSwitcher`, `AppModel.openStorePicker`, `AppRouter.isStorePickerPresented`, `StoreContext` | `ios-store-map-experience` | `StorePickerTests`, `StoreContextTests`, `LaunchSmokeUITests`, `OfflineStartUITests` |
| Beacon store detection | PARTIAL (pilot: alert only) | `BeaconManager.useDetectedStore` | `mobile-store-detection` | `StoreContextTests` (suggestion only) |
| Product search (3+ chars) | WORKS (logic) | `ProductSearchStore` (stale-response `requestID`), `SearchPage` | `ios-product-planning` | `ProductSearchStoreTests`, `SearchCategoryTests`, `SearchUITests`, `ShoppingListUITests` |
| Shopping lists CRUD, persistence | WORKS | `ShoppingListManager`, `ShoppingListRepository` | `mobile-shopping-lists` | `ShoppingListManagerTests`, `ShoppingListRepositoryTests` |
| Shopping tour | UNVERIFIED | `ShoppingSessionManager` (in `ShoppingListManager.swift`), `TourSheet` | `mobile-shopping-lists` | `AppModelTests`, `TourFlowUITests` |
| List share/import `.indoorolist` | WORKS (model); file open UNVERIFIED (device) | `ShoppingTransferService`, `ShoppingTransferViews` | `mobile-shopping-lists` | `TransferPackageTests` |
| Recipes | UNVERIFIED, hidden in pilot | `RecipeStore`, `RecipeFeatureViews` | `ios-recipe-experience` | `RecipeStoreTests` |
| Upsell | UNVERIFIED, off in pilot | `UpsellModel`, `UpsellPlanLogic`, `UpsellPromptSheet` | `mobile-upsell-suggestions` | `UpsellModelTests` |
| Offline layout copy | WORKS (vs mock) | `StoreContext`, `LayoutCacheStore` | `ios-store-map-experience` | `OfflineStartUITests`, `LayoutCacheStoreTests` |
| Map, route line, zone labels | UNVERIFIED (render); label layout WORKS | `MapView`, `ShelfView`, `MapZoneLabels.swift` (`MapZoneLabelLayout`) | `ios-store-map-experience` | `MapZoneLabelLayoutTests` |
| Whole-store camera "Ganzen Markt zeigen" | UNVERIFIED, no test | `MapView` (`overviewRequest`), `StoreMapPage` | `ios-store-map-experience` | none |
| QR anchor, "Ich bin hier" | WORKS (parse, vs mock) | `AnchorScannerView`, `AnchorPayload` | `qr-anchor-positioning` | `AnchorPayloadTests`, `AnchorScanUITests`, `PositionUITests` |
| Arrival suggestion | WORKS (logic) | `ArrivalSuggestionDetector`, `NavigationSession` | `ios-store-map-experience` | `ArrivalSuggestionDetectorTests`, `ArrivalSuggestionUITests` |
| Study mode | WORKS (export) | `StudySessionStore`, `StudySessionView`, `StudyModels` | `pilot-study-mode` | `StudyExportTests`, `StudyExportUITests` |
| AR route preview | UNVERIFIED, hidden in pilot | the AR directory of the app target (`swift/indooro-EinkaeuferFinal/indooroApp/AR`), entry in `SettingsSheet` | `mobile-ar-navigation` | none |
| Accessibility | PARTIAL | `AccessibilityText`, `AccessibilityPalette` | `ui-quality` | `AccessibilityUITests`; 19 audits nightly only |
| Design tokens | PARTIAL (375 token uses, 124 colour literals) | `IndooroTokens.swift` | `ui-quality` | `IndooroTokensTests` |

### Merged library code NOT called by the app
Grep of `swift/indooro-EinkaeuferFinal/indooroApp/` finds no caller. Status NOT WIRED for all.

| Library code | Where | Active change that would wire it |
|---|---|---|
| Guidance banner | `swift/indooro-EinkaeuferFinal/indooroApp/Views/Components/GuidanceBannerView.swift` (only its own `#Preview`); state in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/GuidanceBannerState.swift` | `add-ios-guidance-banner-ui` (tasks 3.x open) |
| Offers and offer stop in route | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/StoreOffersEndpoint.swift`, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroModels/OfferStopRules.swift`, `StoreOffer.swift` | `add-ios-offer-stop-in-route` |
| Offline package client | `IndooroOfflinePackage` (not linked; no `APIClient` transport adapter) | `add-ios-offline-store-package-client`; detection part `add-ios-offline-store-detection-from-stored-packages` |
| List refresh by ids | `ProductsByIdsEndpoint` (`ProductEndpoints.swift`), `ShoppingListRefresh*` | `add-shopper-list-refresh-by-ids` |
| Store entry tracker | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/StoreEntry/` | `add-store-entrance-detection` |
| Device RSSI offsets | `DeviceRSSIOffsets.swift`, `DeviceCalibratedStrategy.swift` (replay/CLI only) | `add-device-rssi-offset-calibration` |
| Positioning quality / halo | `NavigationSession.positionQuality`, `haloRadiusMeters` published, no view reads them | `add-positioning-quality-indicator` |
| Shopping list server sync | no code | `add-ios-shopping-list-sync-client` (PLANNED) |

## 5 How to …
**Add a screen or sheet**
1. New SwiftUI view in `swift/indooro-EinkaeuferFinal/indooroApp/Views/Main` (or the folder of its tab: `Shopping`, `Search`, `Map`, `Tour`). Shared parts go to `Components`; colours, fonts and spacing come from `Theme`.
2. Present it from `ContentView` (root sheet/alert) or from `StoreMapPage` (map-local). State that must survive tab switches goes into `AppRouter` or a store of `AppModel`.
3. Add `accessibilityIdentifier`/labels (UI tests and audits use them); use `IndooroTokens` colours.
4. Strings in `Localizable.xcstrings`. Add a UI test (below).

**Call a new backend endpoint**
- Old way (product by id in `StudySessionView`): build the URL, wrap in `LegacyGETEndpoint(url:)`, call the shared `APIClient` (`AppEnvironment.apiClient`), decode into a hand-written `Decodable`. LEGACY; do not extend for new code.
- Intended typed way: (1) route in `api/openapi/indooro-mobile.yaml` (symlinked as `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/openapi.yaml`); (2) `struct XEndpoint: Endpoint` with `Response` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking` (pattern: `RecipeEndpoints.swift`, `ProductEndpoints.swift`); (3) response model in `IndooroModels`; (4) a store/manager calls `apiClient.send(XEndpoint(...))`, injected via init with a fake `APIClientProtocol` in tests (pattern `StoreContext` with `FakeAPIClient`); (5) tests in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNetworkingTests` plus a contract decoding test (`GeneratedContractDecodingTests`). Generated types (`Components.Schemas`) are used in tests and `UpsellPlanEndpoint.Response` only.

**Add a field to a decoded model**
1. Backend DTO and `api/openapi/indooro-mobile.yaml` first. 2. Hand-written model in `IndooroModels` (optional property or `decodeIfPresent`; old cached layouts and fixtures lack it). 3. Update `swift/indooro-EinkaeuferFinal/Fixtures/` snapshot and `IndooroTestSupport` fixture if tests decode them. 4. Run `GeneratedContractDecodingTests` and `ContractDecodingTests`. The decoder is `JSONCoding.makeDecoder` (package) and `JSONDecoder.indooro` (app); a parity test ties them.

**Gate something by feature profile**
Use `AppEnvironment.allowsExtendedFeatures` at the entry point and in the model so requests also stop (pattern: `UpsellModel` guards). Test both profiles: unit via `AppEnvironment.parseProfile`; UI via `UITestSupport.launchApp(fullProfile: true)`.

**Add a UI test**
New class in `MCindooroAppUITests`, launch with `UITestSupport.launchApp(...)` (passes `-uiTesting`: mode "Ohne Ortung", no location prompt, empty list, mock base URL 127.0.0.1:18090). Data comes from `scripts/dev/mock_mobile_api.py` dataset `ui-test-store`; if you need other data, extend the mock and the `UITestSupport` constants. Run one class: UI_TEST_ONLY=MCindooroAppUITests/<Class> with `scripts/ios/run-ui-tests.sh`.

**Add a localized string**
Use a literal in SwiftUI (`Text("…")`) and add the key to `swift/indooro-EinkaeuferFinal/indooroApp/Localizable.xcstrings` with a `de` value (Xcode adds missing keys on build; commit the file). Non-SwiftUI code: `String(localized:)`. UI tests match German text, so changing a string breaks tests that use it (`UITestSupport` constants).

**Change map rendering (MapView, StoreMapPage, zone labels)**
- Zone label placement: `MapZoneLabels.swift` (`MapZoneLabelLayout`, pure) + `MapZoneLabelLayoutTests`. Contrast/clipping are checked by the nightly audit (red, see traps).
- Camera and overview: `MapView` (`overviewRequest`), `StoreMapPage` and `Views/Map` (indoor map only; store choice is `StorePickerView`). The camera has no test; add one when you touch it.
- Route line / markers: `MapView`, `UserLocationMarker`, `TargetMapMarker`; data comes from `NavigationSession` (`navigationRoute`, `remainingRoute`).
- Verify in the simulator and with `AccessibilityAuditUITests`.

## 6 Patterns that must be followed
- Stale-response guard on async loads (request id/generation): `ProductSearchStore`, `StoreContext` (`generation`).
- Network access through `APIClient` with injected `APIClientProtocol` for tests; unit tests use `TransportStubURLProtocol` or a fake client, never a real backend.
- State classes are `ObservableObject` (only `AppModel`, `AppRouter`, `UpsellModel` are `@Observable`; a view that shows a value of an `ObservableObject` must take it as `@ObservedObject`, reading it through `AppModel` does not redraw); follow the neighbouring file.
- Persistence: lists via `ShoppingListRepository` (schema v2, debounced write, `flush()` on scene inactive); layout cache via `LayoutCacheStore`; never write files directly from views.
- Keep UI free of backend field names; map in models.

## 7 Traps
- At start a map tap sets a route target, although "Ohne Ortung" is meant to disable that (`tapSetsTarget`, KI-28).
- Positioning is OFF at start: `BeaconManager.trackingMode = .debugNoBeacons` ("Ohne Ortung"). No blue dot, no beacon store detection until the user picks "Mit Ortung" in `SettingsSheet`.
- Pilot profile hides recipes, upsell, AR and store auto-load. A feature "working" in `full` is invisible to pilot users. Check `Info.plist` before claiming it ships.
- `xcodebuild` needs `-skipPackagePluginValidation` (OpenAPI generator plugin).
- Light mode is forced (`preferredColorScheme(UITestSupport.colorScheme)` in `ContentView`); dark only via DEBUG flag. Dark token aliases are unused in production.
- Static mutable UI state on `StoreMapPage` (`tapHintShown`) survives view lifetime and tests.
- `APIEnvironment.makeSessionConfiguration` (Accept-Language headers) is not used by the app.
- Nightly workflow "iOS Accessibility Audit" (`.github/workflows/ios-a11y-audit.yaml`) is red since 2026-12-05 on zone labels (contrast, clipped text); it gates nothing, audits are not in PR CI.
- No test for the whole-store camera (#626).
- The radio part of `BeaconManager` has no unit tests (position and suggestion rules do: `ShopperPositionTests`, `StoreContextTests`); keep edits small, route logic into Kit modules.
- The mode "Simulation" (`SimulatedWalk`, DEBUG only) is no positioning test. It excludes recordings and study tasks.
- `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` fails locally on Xcode 27.2 (40 fixture-path failures in `TestFixtures.swift`); CI is green.
- Never edit `IndooroTokens.swift`; edit `design-tokens/tokens.json` and run `design-tokens/build.mjs`.
- `docs/specs/TSD.md` and `docs/specs/ARCHITECTURE_BLUEPRINT.md` are stale for iOS (Swift packages, `@Observable` target state not reached).
- Upsell sends a stable local list UUID (`shoppingListId`), `sessionId` always nil.

## 8 Tests
```
# Kit package, macOS (needs Xcode; see local failure above)
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test
# portable subset (same as Linux CI)
cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift test
# root package: app helper files and contract tests
cd swift/indooro-EinkaeuferFinal && swift test
# unit tests only
xcodebuild test -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation \
  CODE_SIGNING_ALLOWED=NO -only-testing:MCindooroAppTests
# unit + UI tests (starts the Python mock on 127.0.0.1:18090 itself)
sh scripts/ios/run-ui-tests.sh
```
- UI tests need a simulator, Python 3 and a free port 18090 (the script refuses a running mock). Runtime: minutes.
- CI: `.github/workflows/ios.yaml` (PR), `ios-a11y-audit.yaml` (nightly), `swift-linux.yaml` (portable set).
- Counts (approximate): about 145 unit tests, about 41 UI test funcs, 18 of them audits.

## 9 Read next
- `docs/agents/ios-positioning.md` (BeaconManager positioning glue, strategies, routing).
- Specs: `openspec/specs/ios-client-architecture/spec.md`, `openspec/specs/ios-backend-integration/spec.md`, `openspec/specs/ios-store-map-experience/spec.md`, `openspec/specs/mobile-shopping-lists/spec.md`, `openspec/specs/ui-quality/spec.md`, `openspec/specs/swift-client/spec.md`.
- `swift/indooro-EinkaeuferFinal/TESTING.md`, `design-tokens/README.md`.
