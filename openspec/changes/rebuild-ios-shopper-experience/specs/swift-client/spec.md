# swift-client delta

## MODIFIED Requirements

### Requirement: Swift client behavior is split across named capabilities
The canonical iOS client (`swift/indooro-EinkaeuferFinal`) SHALL be specified by this capability for cross-cutting platform rules and by the feature capabilities `ios-client-architecture`, `ios-backend-integration`, `ios-product-planning`, `ios-store-map-experience`, `ios-recipe-experience`, `mobile-store-detection`, `mobile-positioning-navigation`, `mobile-shopping-lists`, and `mobile-ar-navigation`. A change that alters iOS behavior SHALL name the feature capability it modifies and SHALL only modify `swift-client` when a cross-cutting platform rule changes.

#### Scenario: A change adds a planning feature
- **GIVEN** a proposal adds a filter to the „Suchen“ tab
- **WHEN** its spec deltas are written
- **THEN** the delta targets `ios-product-planning` and does not duplicate the rule in `swift-client`

#### Scenario: A change introduces a new platform framework
- **GIVEN** a proposal adds WidgetKit to the app
- **WHEN** its spec deltas are written
- **THEN** the delta modifies the platform feature inventory in `swift-client`

### Requirement: Pilot feature profile limits visible features
The Swift client SHALL read a feature profile from the Info.plist key `IndooroFeatureProfile` with the values `pilot` and `full`. In profile `pilot` the client SHALL hide the Rezepte tab, SHALL NOT send any upsell request, SHALL NOT show upsell prompts, SHALL hide the AR entry, and SHALL NOT switch the active store automatically after beacon-based store detection. Profile `full` SHALL keep the existing behavior. DEBUG builds MAY override the profile in the settings sheet.

#### Scenario: Pilot profile hides recipes and upsell
- **GIVEN** `IndooroFeatureProfile` is `pilot`
- **WHEN** the app starts and the customer completes a shopping stop
- **THEN** the tab bar shows Einkauf, Suchen and Karte, and no request to `/api/mobile/upsell/*` is sent

#### Scenario: Detected store does not override the selection
- **GIVEN** profile `pilot` and the customer has opened store A
- **WHEN** beacons of store B are detected
- **THEN** store A stays active and at most a suggestion to open store B is shown

### Requirement: First launch shows a one-screen introduction
On first launch the Swift client SHALL show one introduction screen that explains in at most three short points how to search a product, how to read the shelf location, and that positioning is optional, with a single button „Los geht's“. It SHALL appear when the store picker closes, or at once when the picker does not open at launch, and SHALL be reachable again from „Hilfe“ in the list menu „Mehr“ and from „So funktioniert Indooro“ in the settings.

#### Scenario: Introduction once
- **GIVEN** a fresh install
- **WHEN** the customer taps „Los geht's“ and restarts the app
- **THEN** the introduction is not shown again automatically
