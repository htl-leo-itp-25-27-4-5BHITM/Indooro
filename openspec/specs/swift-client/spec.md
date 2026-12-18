# swift-client Specification

## Purpose
Defines the cross-cutting platform contract of the canonical iOS client: how iOS behavior is split across the `ios-*` and `mobile-*` capabilities, the supported platforms, the native framework inventory, on-device data ownership, the absence of server sync and push notifications, anonymous HTTPS transport, and the Swift 6 strict-concurrency baseline.
## Requirements
### Requirement: Swift client behavior is split across named capabilities
The canonical iOS client (`swift/indooro-EinkaeuferFinal`) SHALL be specified by this capability for cross-cutting platform rules and by the feature capabilities `ios-client-architecture`, `ios-backend-integration`, `ios-product-planning`, `ios-store-map-experience`, `ios-recipe-experience`, `mobile-store-detection`, `mobile-positioning-navigation`, `mobile-shopping-lists`, and `mobile-ar-navigation`. A change that alters iOS behavior SHALL name the feature capability it modifies and SHALL only modify `swift-client` when a cross-cutting platform rule changes.

#### Scenario: A change adds a planning feature
- **GIVEN** a proposal adds a filter to the „Planung“ tab
- **WHEN** its spec deltas are written
- **THEN** the delta targets `ios-product-planning` and does not duplicate the rule in `swift-client`

#### Scenario: A change introduces a new platform framework
- **GIVEN** a proposal adds WidgetKit to the app
- **WHEN** its spec deltas are written
- **THEN** the delta modifies the platform feature inventory in `swift-client`

### Requirement: Swift client targets iOS and iPadOS only
The Swift client SHALL be built as a single iOS application target for iPhone and iPad. The repository SHALL NOT contain a macOS, watchOS, visionOS, or Mac Catalyst target unless a change adds one explicitly.

#### Scenario: Supported destinations are listed
- **GIVEN** the Xcode project `MCindooroApp.xcodeproj`
- **WHEN** the build settings are inspected
- **THEN** `TARGETED_DEVICE_FAMILY` is `1,2` and no macOS destination is configured

#### Scenario: A macOS build is requested
- **GIVEN** a stakeholder asks for a macOS version
- **WHEN** the request is evaluated
- **THEN** it requires a new OpenSpec change because no macOS target exists

### Requirement: Swift client platform feature inventory is explicit
The Swift client SHALL use only the following Apple frameworks for product functionality: SwiftUI, UIKit (bridging), Combine (runtime for `@Published`), Foundation, CoreGraphics, simd, CoreBluetooth, CoreLocation (iBeacon ranging and heading), CoreMotion, MapKit, ARKit, RealityKit, and UniformTypeIdentifiers. The only third-party Swift packages SHALL be `swift-openapi-runtime` (linked through `IndooroNetworking`) and `swift-openapi-generator` (build plugin, generates types from `api/openapi/indooro-mobile.yaml`), both declared in `Packages/IndooroKit/Package.swift`. The client SHALL NOT use push notifications, background modes, background tasks, widgets, App Intents, iCloud, Keychain items, or further third-party Swift packages unless a change adds them to this inventory.

#### Scenario: Info.plist is inspected
- **GIVEN** `swift/indooro-EinkaeuferFinal/indooroApp/Info.plist`
- **WHEN** background and notification keys are searched
- **THEN** neither `UIBackgroundModes` nor an `aps-environment` entitlement is present

#### Scenario: A developer adds a Swift package
- **GIVEN** a change adds a package reference to the Xcode project
- **WHEN** the change is reviewed
- **THEN** the change also updates this inventory and states the package's purpose and license

### Requirement: Customer data stays on the device
The Swift client SHALL keep shopping lists, the active shopping session, the selected route mode, and layout selection preferences only on the device, SHALL share lists only through user-initiated `.indoorolist` documents, and SHALL NOT upload shopping lists, positions, or identifiers that link a person to a shopping session. Identifiers that the client sends with upsell requests (the local shopping list UUID, which is stable per list, and the optional session identifier, which the client currently always sends as null) SHALL be random local UUIDs, and the backend SHALL persist them only as SHA-256 hashes.

#### Scenario: A shopping list is created offline
- **GIVEN** the device has no network connection
- **WHEN** the customer creates a list and adds items
- **THEN** the list is stored locally and remains available after an app restart

#### Scenario: A list is shared
- **GIVEN** a shopping list with three items
- **WHEN** the customer shares the list
- **THEN** the app writes a `.indoorolist` file and passes it to the system share sheet without calling the backend

### Requirement: Swift client has no server synchronization or push channel
The Swift client SHALL NOT synchronize shopping lists or sessions with a server and SHALL NOT receive push notifications. Data freshness for stores, layouts, recipes, products, and upsell plans SHALL come from explicit requests made while the corresponding screen or session is active.

#### Scenario: Recipes change on the server
- **GIVEN** an admin publishes a new recipe
- **WHEN** the customer opens or refreshes the „Rezepte“ tab
- **THEN** the new recipe appears; no push message is involved

#### Scenario: Two devices use the same list
- **GIVEN** a list was imported on a second device from a `.indoorolist` file
- **WHEN** the list is edited on the first device
- **THEN** the second device keeps its own copy unchanged

### Requirement: Swift client uses anonymous HTTPS transport
The Swift client SHALL call the backend only through HTTPS on the configured host, SHALL NOT send user credentials, cookies, or bearer tokens, and SHALL NOT store secrets on the device. Customer-facing features SHALL work without an account.

#### Scenario: A mobile route is called
- **GIVEN** the client requests `GET /api/mobile/stores`
- **WHEN** the request is sent
- **THEN** it carries no `Authorization` header and no session cookie

#### Scenario: A secret is proposed for the client
- **GIVEN** a change needs an API key in the app
- **WHEN** the change is reviewed
- **THEN** the key is moved to the backend instead, because the client must not store secrets

### Requirement: Concurrency debt must not grow
The app target `MCindooroApp` SHALL build with Swift language mode 6, `SWIFT_STRICT_CONCURRENCY=complete` and `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`, and SHALL report no concurrency diagnostics. A change SHALL NOT add a concurrency diagnostic or lower the language mode of the app target, and new observable UI state types SHALL be isolated to the main actor. The test targets `MCindooroAppTests` and `MCindooroAppUITests` still use Swift language mode 5 in part of their configurations.

#### Scenario: Strict build is executed
- **GIVEN** Xcode 26 or later
- **WHEN** `xcodebuild -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO -skipPackagePluginValidation` runs
- **THEN** the build succeeds without concurrency diagnostics

#### Scenario: A new store type is added
- **GIVEN** a change adds a new observable store for UI state
- **WHEN** the type is declared
- **THEN** it is annotated with `@MainActor` or uses the Observation framework on the main actor

### Requirement: Pilot feature profile limits visible features
The Swift client SHALL read a feature profile from the Info.plist key `IndooroFeatureProfile` with the values `pilot` and `full`. In profile `pilot` the client SHALL hide the Rezepte tab and all dashboard shortcuts to it, SHALL NOT send any upsell request, SHALL NOT show upsell prompts, SHALL hide the AR entry, and SHALL NOT switch the active store automatically after beacon-based store detection. Profile `full` SHALL keep the existing behavior. DEBUG builds MAY override the profile in the settings sheet.

#### Scenario: Pilot profile hides recipes and upsell
- **GIVEN** `IndooroFeatureProfile` is `pilot`
- **WHEN** the app starts and the customer completes a shopping stop
- **THEN** the tab bar shows Start, Planung, Einkaufen and Karte, and no request to `/api/mobile/upsell/*` is sent

#### Scenario: Detected store does not override the selection
- **GIVEN** profile `pilot` and the customer has opened store A
- **WHEN** beacons of store B are detected
- **THEN** store A stays active and at most a suggestion to open store B is shown

### Requirement: API base URL and timeouts are configured centrally
The Swift client SHALL obtain the API base URL from one `AppEnvironment` value that reads the Info.plist key `IndooroAPIBaseURL` and falls back to the LeoCloud URL, and SHALL set the request timeout per endpoint type in `IndooroNetworking` (10 s product, 15 s store, 20 s layout, 25 s upsell plan; none above 25 s). Apart from the build configuration (`Config/*.xcconfig`) and `IndooroNetworking.APIEnvironment`, no other source file SHALL contain the API host literal.

#### Scenario: Single source for the base URL
- **WHEN** the source tree is searched for `it220209.cloud.htl-leonding.ac.at`
- **THEN** the only hits are `AppEnvironment` defaults, `APIEnvironment`, `Config/*.xcconfig` and documentation

### Requirement: Permissions are requested in context
The Swift client SHALL NOT request location or Bluetooth permission at app launch. It SHALL request them WHEN the customer switches positioning to „Mit Ortung“. WHILE positioning is „Mit Ortung“ and location permission is denied, the indoor map SHALL show a banner „Standortzugriff fehlt“ with a button that opens the iOS settings of the app. WHILE Bluetooth is powered off or unauthorized, the indoor map SHALL show „Bluetooth ist aus – Ortung nicht möglich“. In „Ohne Ortung“ no permission banner SHALL be shown.

#### Scenario: First launch without prompts
- **GIVEN** a fresh install
- **WHEN** the app starts and shows the introduction
- **THEN** no system permission dialog appears

#### Scenario: Bluetooth off
- **GIVEN** positioning is „Mit Ortung“ and Bluetooth is off
- **WHEN** the indoor map is shown
- **THEN** the banner „Bluetooth ist aus – Ortung nicht möglich“ is visible and the app keeps working without position

### Requirement: Customer-facing labels are German and free of developer terms
Release builds SHALL label the positioning modes „Mit Ortung“ and „Ohne Ortung“ and SHALL NOT show the terms „Debug“, „Tracking“, „Beacon“, „Tap“, „LeoCloud“ or raw layout codes in customer-facing views. Developer controls (map tap mode, debug log, recorder, layout source) SHALL be visible only in DEBUG builds.

#### Scenario: Release settings sheet
- **GIVEN** a Release build
- **WHEN** the settings sheet is opened
- **THEN** it shows the positioning choice „Mit Ortung“/„Ohne Ortung“ and map options, and no section titled „Debug“

### Requirement: First launch shows a one-screen introduction
On first launch the Swift client SHALL show one introduction screen that explains in at most three short points how to search a product, how to read the shelf location, and that positioning is optional, with a single button „Los geht's“. The screen SHALL be reachable again from the Start tab help button.

#### Scenario: Introduction once
- **GIVEN** a fresh install
- **WHEN** the customer taps „Los geht's“ and restarts the app
- **THEN** the introduction is not shown again automatically

