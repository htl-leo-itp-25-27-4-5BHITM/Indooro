# ios-store-map-experience delta

## RENAMED Requirements

- FROM: `### Requirement: Map tab switches between store overview and indoor map`
- TO: `### Requirement: A store picker chooses the store and the Karte tab shows the indoor map`
- FROM: `### Requirement: Map tab preloads upsell plans on tour changes`
- TO: `### Requirement: Upsell plans are preloaded on tour changes`

## MODIFIED Requirements

### Requirement: A store picker chooses the store and the Karte tab shows the indoor map
The store overview SHALL be a store picker that covers the whole app; the „Karte“ tab SHALL show only the indoor map. `AppRouter.isStorePickerPresented` SHALL be the only state that decides whether the picker shows, and only `AppModel` SHALL change it. At launch the picker SHALL be the first screen WHEN no store is stored; WHEN a stored store is restored, the app SHALL show a loading state instead of the picker and SHALL present the picker only if the restore fails without an offline copy. The picker SHALL also show WHEN the shopper changes the store from a screen header, and WHEN the map tab appears or a tour starts without an active store. Opening the picker from a screen header SHALL remove a shown single product, also when the picker is then closed without a choice. While a store is active, the picker SHALL offer to close without a choice. It SHALL list the stores without a map, offer a search from six stores on, and show loading, load failure with a retry, and the empty list. The app SHALL close the picker WHEN a chosen store finished loading, WHEN a pending „open last store layout“ request exists and a store is active, and WHEN beacon detection activated a store. In the shipped profile `pilot`, beacon detection only suggests a store and the layout becomes active after the shopper confirms (see `mobile-store-detection`).

#### Scenario: First launch
- **GIVEN** no store is stored
- **WHEN** the app starts
- **THEN** the store picker is the first screen and cannot be closed

#### Scenario: Stored store is restored
- **GIVEN** the shopper chose a store earlier
- **WHEN** the app starts
- **THEN** a loading state is shown until the floor plan is active, and the picker does not appear

#### Scenario: Offline with a cached store
- **GIVEN** a cached copy of the stored store and no connection
- **WHEN** the app starts
- **THEN** the app continues with the copy and the screen header shows its notice

#### Scenario: Change is cancelled
- **GIVEN** a store is active
- **WHEN** the shopper opens the picker and closes it
- **THEN** the active store stays as it was

### Requirement: Manual store selection loads the store layout
WHEN the customer taps a store in the picker, the iOS app SHALL load `GET /mobile/stores/{storeId}/layout/current` and mark that store as loading. A tap on the store that is already loading SHALL NOT start a second request; a tap on another store SHALL replace the running selection, and a late answer for the replaced store SHALL be ignored. WHEN the load succeeds, the app SHALL make the store active, clear the search, dismiss the keyboard and close the picker, SHALL remove a single product target of the previous store, and SHALL authorize upsell plan preloading with reason `manual_store_tap` (effective in profile `full` only). WHEN it fails, the picker SHALL stay open with the reason at that store and offer a retry.

#### Scenario: Store tap succeeds
- **GIVEN** the picker shows „EUROSPAR Leonding/Hart“
- **WHEN** the customer taps it and the layout loads
- **THEN** the picker closes and the map shows that store's layout with its name in the header

#### Scenario: Tap on another store during loading
- **GIVEN** store A is loading
- **WHEN** the customer taps store B and the answer for store A arrives last
- **THEN** store B is active with the floor plan of store B

### Requirement: Indoor view header and search
The „Karte“ tab SHALL show the floor plan full screen with floating controls. The header SHALL show the active store name (or „Markt wählen“) as a control that opens the store picker, with the layout notice below the name WHILE the plan is a server substitute („Ersatzplan (kein aktueller Marktplan)“) or an offline copy („Offline-Kopie vom <Datum>“), a button „Einstellungen“ and a button „Produkt suchen“. WHILE a tour with open stops is active, the store control SHALL be replaced by „Beenden“, which asks „Einkauf beenden?“ with the message „Abgehakte Artikel bleiben abgehakt.“, and „Produkt suchen“ SHALL be hidden. „Produkt suchen“ SHALL open a search panel; WHEN its trimmed text has more than two characters the app SHALL search products with `size=50` scoped to the active store and otherwise clear the results. A result row SHALL show the product on the map when tapped and SHALL offer to add it to the list. The panel SHALL show „Produkte werden gesucht …“, „Suche fehlgeschlagen“ with the error and „Erneut versuchen“, or the empty state „Keine Produkte gefunden“.

#### Scenario: Customer searches on the map
- **GIVEN** the map is visible without a tour
- **WHEN** the customer opens „Produkt suchen“ and types „butter“
- **THEN** a product search for „butter“ is sent and the results lie over the map

#### Scenario: Customer changes the store
- **GIVEN** a target product is set
- **WHEN** the customer taps the store name
- **THEN** the target product is cleared and the store picker opens

#### Scenario: Search while offline
- **GIVEN** the device is offline
- **WHEN** the customer types „butter“
- **THEN** the panel shows „Suche fehlgeschlagen“ and „Erneut versuchen“

#### Scenario: Default layout delivered for a store
- **GIVEN** the store has no active layout and the server returns `fallback: true`
- **WHEN** the map is shown
- **THEN** the store name carries the notice „Ersatzplan (kein aktueller Marktplan)“

### Requirement: Indoor map renders the layout to scale
The indoor map SHALL start with the whole floor visible in the area not covered by the header, the bottom sheet and the tab bar (see „Whole store visible at start“). It SHALL lay the floor out once per screen width, inside a zoomable scroll view whose minimum zoom is the whole-store zoom; a height change of the header or sheet SHALL only move the camera. The camera SHALL never zoom in further than twice the whole-store size by itself (`MapView.maximumStartZoom`). WHILE a tour stop is open the camera SHALL show the whole floor if it then has at least 8 points per metre (`MapCamera.minimumPointsPerMeter`), otherwise the current leg (origin, route, stop and its shelf) with a margin. The camera SHALL fit again when the subject or the free area changes, unless the shopper panned or zoomed since the subject changed. „Ganzen Markt zeigen“ SHALL be offered only WHILE the whole floor is not in view and SHALL show the complete floor. The accessibility element „Marktkarte“ SHALL end where the bottom sheet begins. Markers, labels and line widths SHALL keep their on-screen size while zooming. The drawing order from bottom to top SHALL be: floor, shelves and zones, dashed legs to the later tour stops, route to the current goal, zone labels, start flag „Start: Eingang“ (WHILE no position is known and the route does not start at a finished stop; it does not cover a stop marker or the pin), numbered stop markers (the active one larger and on top), target marker, position marker.

#### Scenario: Wide layout on a narrow phone
- **GIVEN** a 30 m × 12 m layout on a 390-point wide screen
- **WHEN** the map renders without a target or tour
- **THEN** the complete layout width is visible without horizontal scrolling at the start zoom

#### Scenario: Second stop of a tour
- **GIVEN** no position is known and the first stop was completed
- **WHEN** the map renders the leg to the second stop
- **THEN** the whole floor is visible above the sheet and no start flag is drawn

#### Scenario: Very large text on a small phone
- **GIVEN** the free area gives the whole floor less than 8 points per metre
- **WHEN** a tour stop is open
- **THEN** the camera shows the current leg

#### Scenario: Customer pinches
- **GIVEN** the map is at zoom 1.0
- **WHEN** the customer pinches beyond the maximum
- **THEN** the zoom stays at the maximum (2.5 of the laid-out floor, or the whole-store zoom if larger)

#### Scenario: Customer pinches out
- **GIVEN** the map shows the whole store
- **WHEN** the customer pinches further out
- **THEN** the zoom stays at the whole-store zoom

### Requirement: Layout elements are drawn with zone styling
The indoor map SHALL draw every non-beacon layout element at its `x`, `y`, `width`, and `height` in meters, rotated by `rotation` degrees, colored by a zone palette derived from the element label or category. Individual shelves SHALL NOT carry their own title; titles are drawn as zone labels (see „One readable label per zone“). Beacons, QR anchors and grid lines SHALL only be drawn WHILE positioning is „Ohne Ortung“ and the diagnostic launch argument `-mapDiagnostics YES` is set; coordinate axes are not drawn. The shelf of the current stop or target SHALL be highlighted.

#### Scenario: Rotated shelf
- **GIVEN** a shelf with `rotation: 90`
- **WHEN** the map renders
- **THEN** the shelf is drawn rotated by 90 degrees around its center

#### Scenario: Normal customer mode
- **GIVEN** tracking mode is „Mit Ortung“ in a release build
- **WHEN** the map renders
- **THEN** beacons, anchors and grid lines are hidden

### Requirement: User marker shows heading only when reliable
The indoor map SHALL draw the position marker at the current position with a 0.25-second linear animation, with a look that follows source and trust (beacon, untrusted beacon, set by the shopper, simulated), and SHALL draw a heading arrow only at a trusted beacon marker and only WHILE `isUserHeadingReliable` is true.

#### Scenario: Heading is unreliable
- **GIVEN** the compass heading is unavailable or its accuracy is worse than 25 degrees
- **WHEN** the marker is drawn
- **THEN** no arrow is drawn

### Requirement: Route line is drawn from the navigation route
WHILE the active route contains points, the indoor map SHALL draw only the remaining route from the current route progress point to the destination, scaled to the map; for a single product the line SHALL be drawn only after „Weg zeigen“. The sheet SHALL show the remaining route length, or the straight-line distance between position and target WHEN the route has fewer than two points, as „ca. <n> m“ or „unter 1 m“, worded by the route origin: „noch …“ from a position, „ab Eingang …“, or „ab <Stopp> …“; with a simulated position it SHALL read „… (simuliert)“. WHEN no distance is available, no distance line SHALL be shown.

#### Scenario: Route of 12.4 m
- **GIVEN** the remaining route length is 12.4 meters from a trusted position
- **WHEN** the sheet is shown
- **THEN** it displays „noch ca. 12 m“

#### Scenario: Customer walks along the route
- **GIVEN** a 30 m route and the customer has progressed 10 m along it
- **WHEN** the map is drawn
- **THEN** the first 10 m of the route are not drawn and the sheet shows „noch ca. 20 m“ without a new route being built

### Requirement: Target card offers route and planning actions
WHILE a target product is set and no tour is active, the map SHALL show the target sheet with the product name; the product area, aisle and price (the price only WHEN above zero), or „Nicht im Testbereich – bitte Personal fragen“ WHEN no shelf matches; the shelf detail (see „Shelf location is described in customer words“); the distance; a button „Ziel entfernen“; „Weg zeigen“ or „Weg ausblenden“ WHEN a shelf matches; and „Zur Liste“, shown as disabled „Auf der Liste“ WHILE the product is already on the selected list.

#### Scenario: Customer starts the route
- **GIVEN** the target sheet for „Butter“ is visible
- **WHEN** the customer taps „Weg zeigen“
- **THEN** the route to the matching shelf is drawn and the button reads „Weg ausblenden“

#### Scenario: Customer hides the route
- **GIVEN** the route is drawn
- **WHEN** the customer taps „Weg ausblenden“
- **THEN** the route line disappears and the target stays marked

### Requirement: Tour panel controls the active shopping session
WHILE a tour exists, the map SHALL show the tour sheet instead of the target sheet. WHILE a stop is open it SHALL show the progress „Stopp <n> von <m>“ with a progress bar, the distance, the product area of the stop with its aisle, and the items of the stop in list order (open ones and already ticked ones of the same shelf): tapping an item toggles it between done and open, and an open item offers „Nicht gefunden“ as a bordered button of at least 44 pt. It SHALL show „<n> Artikel ohne Standort im Markt“ WHEN unresolved or unavailable items exist (only unavailable ones: „<n> Artikel nicht verfügbar“), which opens their names, each unavailable one with its notice, the button „Alles gefunden“ and a menu „Mehr“ with „Stopp überspringen“, „Neu planen“, „Reihenfolge: <Modus>“, „Produkt suchen“ and „Liste“. After a stop was left it SHALL offer „Rückgängig“ for 5 seconds (with VoiceOver until the next stop); the offer SHALL NOT return after it expired. The bar names the product area, or the products WHEN they were not found. Each action SHALL apply to the stop it was drawn for and SHALL do nothing if that stop is no longer current, and the buttons of the sheet SHALL ignore taps for 0.7 seconds after the current stop changed or the tour finished. The progress bar SHALL fill finished stops and half of the current one. WHEN no stop remains it SHALL show „Geschafft“ (or „Kein Standort im Markt“ WHEN nothing was found, missed or skipped and only items without a shelf or unavailable ones were open; „Nicht verfügbar“ WHEN all of those are unavailable) with the numbers of list entries „Gefunden“, „Nicht gefunden“ and „Übersprungen“ that are above zero, the items without a shelf and the unavailable ones as tickable rows, each with its notice, under „Ohne Standort im Markt“ (only unavailable ones: „Nicht verfügbar“) with „Frag dafür das Personal.“, and the actions „Einkauf abschließen“ (ends the tour, opens „Einkauf“) and „Liste ansehen“. WHEN a stop is left, the app SHALL request the upsell opportunity `station:<stopId>` with source `shopping_session` and then preload plans for the remaining stops.

> **Status 2026-12-22 — PROFILE full ONLY:** the upsell request after a left stop (`AppModel.offerSuggestion`) has no effect in the shipped profile `pilot`; the rest of the sheet is active. Tracked: none.

#### Scenario: Stop is completed
- **GIVEN** the active stop „Molkereiprodukte“ contains two open items
- **WHEN** the customer taps „Alles gefunden“
- **THEN** both items become done, the next planned stop becomes the route target, and the upsell opportunity of the left stop is evaluated

#### Scenario: Double tap
- **GIVEN** a tour with two stops
- **WHEN** the customer double-taps „Alles gefunden“
- **THEN** only one stop is completed

#### Scenario: Accessibility text size
- **GIVEN** an accessibility text size on a small phone
- **WHEN** a stop is shown
- **THEN** „Alles gefunden“ is visible without scrolling, markers, map labels and floating chips stay capped, and the sheet leaves the map at least 230 pt below the chips

#### Scenario: Route mode toggled
- **GIVEN** route mode is „Optimiert“
- **WHEN** the customer chooses „Reihenfolge: Optimiert“
- **THEN** route mode becomes „Listenreihenfolge“, is persisted, and the remaining stops are re-planned

#### Scenario: Re-planning on request
- **GIVEN** a tour is active in optimized mode
- **WHEN** the customer chooses „Neu planen“
- **THEN** the remaining stops are re-planned from the current projected position and the route is rebuilt to the new active stop

### Requirement: Upsell plans are preloaded on tour changes
WHILE a tour is active, `AppModel` SHALL call upsell plan preloading with the ordered stops, the unresolved items, the active store and source `shopping_session` WHEN the tour list or the current stop changes, WHEN a floor plan is applied, and after a stop was left.

> **Status 2026-12-22 — PROFILE full ONLY:** `UpsellModel.preloadPlan` returns early when `AppEnvironment.allowsExtendedFeatures` is false (shipped profile `pilot`), so no plan is preloaded. Tracked: none.

#### Scenario: Layout finishes loading during a tour
- **GIVEN** a tour is active
- **WHEN** the store floor plan is applied
- **THEN** the tour is re-synchronized and plan preloading is requested

### Requirement: Settings sheet exposes tracking and map options
The settings sheet SHALL be presented with the title „Einstellungen“ and SHALL contain: „So funktioniert Indooro“, which shows the introduction; WHEN study mode is enabled, a „Testleitung“ entry; section „Ortung“ with the picker „Modus“ („Mit Ortung“, „Ohne Ortung“; DEBUG builds additionally „Simulation“, see `mobile-positioning-navigation`) ; section „Karte“ with „Kartengröße“ as percentage and a slider from 0.25 to 2.5 in steps of 0.05 (Debug builds additionally the toggle „Tippen setzt Ziel“, and under „Diagnose“ the current position as „<x> m / <y> m“ with one decimal); and, in profile `full` only, section „AR“ with „AR Route starten“, disabled WHILE the route has fewer than two points together with the hint „Wähle zuerst ein Ziel, damit eine Route berechnet werden kann.“. WHEN „AR Route starten“ is tapped, the app SHALL dismiss the sheet and present the AR view full screen after 0.35 seconds. The app SHALL start with „Ohne Ortung“; the shopper chooses „Mit Ortung“ to start beacon positioning.

> **Status 2026-12-12 — PROFILE full ONLY:** the AR section is hidden in the shipped profile `pilot` (`SettingsSheet`, `AppEnvironment.allowsExtendedFeatures`). Tracked: none.

#### Scenario: No route exists
- **GIVEN** no target is set in profile `full`
- **WHEN** the settings sheet is opened
- **THEN** „AR Route starten“ is disabled and the hint is shown

#### Scenario: Pilot profile
- **GIVEN** the shipped profile `pilot`
- **WHEN** the settings sheet is opened
- **THEN** no AR section is shown

#### Scenario: App start
- **GIVEN** the app was just launched
- **WHEN** the settings sheet is opened
- **THEN** the picker shows „Ohne Ortung“

### Requirement: Map taps set target or position only when enabled
WHILE positioning is „Ohne Ortung“, WHILE „Tippen setzt Ziel“ is disabled (it SHALL be disabled in „Ohne Ortung“; the toggle is visible in Debug builds only), or after „Ich bin hier“, the indoor map SHALL accept taps and convert the tap location to meters. A tap after „Ich bin hier“ SHALL set the position; otherwise IF „Tippen setzt Ziel“ is enabled THEN the tap SHALL set the route target, else it SHALL set the manual position. The map SHALL show the hint „Tippen setzt Ziel“ or „Tippen setzt Position“ for 3 seconds, once per app run when the map opens and again when the setting changes, only while no tour and no product is shown.

#### Scenario: Manual calibration by tap
- **GIVEN** tracking mode is „Mit Ortung“ and „Tippen setzt Ziel“ is disabled
- **WHEN** the customer taps at 4.2 m / 7.9 m
- **THEN** the user position is set to the nearest walkable point near that point

#### Scenario: Customer mode with target taps enabled
- **GIVEN** tracking mode is „Mit Ortung“ and „Tippen setzt Ziel“ is enabled
- **WHEN** the customer taps the map without „Ich bin hier“
- **THEN** no target or position change happens

### Requirement: Shelf location is described in customer words
The list, the search results, the map search, the target sheet and the tour sheet SHALL describe the location of a product by the product area of the matched shelf: its label without an aisle prefix such as „Gang 4 – “, else „Regal <meter>“. The target sheet and the tour sheet SHALL show the aisle separately. WHEN the `fach` and `reihe` segments of the `layoutCode` are numeric, the target sheet SHALL show „<fach>. Boden von unten · Position <reihe>“. These views SHALL NOT display the category code of a `layoutCode`. WHEN no shelf matches, list and search SHALL show „ohne Standort im Markt“ and the target sheet „Nicht im Testbereich – bitte Personal fragen“.

#### Scenario: Labeled shelf
- **GIVEN** a product with layoutCode `800/1/3/2` and a matching shelf labeled „Gang 4 – Backzutaten“
- **WHEN** the target sheet is shown
- **THEN** it shows „Backzutaten, Gang 4“ and „3. Boden von unten · Position 2“ and does not show „800“

#### Scenario: Shelf without label
- **GIVEN** a product with layoutCode `310/2/1/1` and a matching shelf without label and without a category name
- **WHEN** it is listed in the search
- **THEN** the location reads „Regal 2“

#### Scenario: No matching shelf
- **GIVEN** a product whose layoutCode matches no shelf in the active layout
- **WHEN** the customer selects it
- **THEN** the sheet shows „Nicht im Testbereich – bitte Personal fragen“ and no route is offered

### Requirement: Customer can set the position with „Ich bin hier“
The indoor map SHALL offer one position control WHILE a floor plan is shown: a chip („Standort unbekannt“ without a position, else the navigation status message or „Standort ungenau“, with „Festlegen“) WHILE the position is not trusted, otherwise a round button; a simulated position SHALL instead show „Simulierter Standort, keine Messung“ without a menu. Chip and button SHALL open a menu with „Ich bin hier“ and „QR-Code scannen“. „Ich bin hier“ SHALL show the hint „Tippe auf deinen Standort“, and the next tap on the map SHALL set the manual position at the nearest walkable point regardless of the „Tippen setzt Ziel“ setting, then end the one-shot mode. The sheet SHALL word the distance „ab Eingang“ or „ab <Stopp>“ WHILE the route starts from a fallback origin.

#### Scenario: Correcting the position
- **GIVEN** „Tippen setzt Ziel“ is on and the route starts at the entrance
- **WHEN** the customer chooses „Ich bin hier“ and then taps a point in aisle 5
- **THEN** the manual position is set to the nearest walkable point in aisle 5, the route is rebuilt from there, and the one-shot mode ends

#### Scenario: Fallback origin is visible
- **GIVEN** no trusted position and a completed stop „Kaffee“
- **WHEN** the tour sheet is shown
- **THEN** the distance starts with „ab Kaffee“

### Requirement: One readable label per zone
The iOS store map SHALL draw one label for each group of connected shelves that share a product area, with the product area as its text, and SHALL NOT draw labels that overlap each other. A label that finds no room beside the route MAY lie over it, and the area of the target or current stop SHALL always be labelled.

> **Status 2026-12-12 — PARTLY MET:** the layout logic (`MapZoneLabelLayout`, `Views/Components/MapZoneLabels.swift`) is implemented and unit-tested, but the nightly accessibility audit (`.github/workflows/ios-a11y-audit.yaml`) has failed since 2026-12-05 on insufficient contrast and clipped text of these zone labels. Whole-store camera and the retained open store have no automated test. Tracked: none.

#### Scenario: Four neighbouring shelves of one category
- **WHEN** four touching shelves carry the title "Drogerie & Körperpflege"
- **THEN** the map shows the title once, centred on the group

#### Scenario: Labels that would collide
- **WHEN** two zone labels would overlap at the current zoom
- **THEN** the map shows only the label of the larger zone until the shopper zooms in

### Requirement: Untrusted positions are rendered as degraded
WHILE a beacon position is not trusted (low confidence, fewer than three beacon measurements, or positioning switched off since the fix), the indoor map SHALL draw it as a grey dot with a dashed ring and SHALL show the position chip with the navigation status message or „Standort ungenau“ and the action „Festlegen“ (see „Customer can set the position with „Ich bin hier““).

#### Scenario: Two beacons visible
- **GIVEN** only two beacons have fresh measurements
- **WHEN** the map renders the position marker
- **THEN** the marker is grey with a dashed ring and the chip is shown

#### Scenario: Confidence recovers
- **GIVEN** the chip is shown
- **WHEN** confidence reaches 0.55 with at least three beacons
- **THEN** the marker is drawn as a trusted position and the chip becomes the round position button

#### Scenario: Position set by the shopper
- **GIVEN** positioning is „Ohne Ortung“
- **WHEN** the customer sets the position by tap
- **THEN** the marker is drawn as the shopper's own input and no chip is shown

## ADDED Requirements

### Requirement: Another store ends the tour
A shopping tour SHALL belong to the store it was started in. WHEN another store becomes active during a tour, the app SHALL end the tour, SHALL keep the status of every list item, SHALL forget the position of the previous store, and SHALL look up the open items in the new store (see „Places are looked up again by product id“ in `mobile-shopping-lists`), so that a new tour can start there. A tour that was started before any store was active SHALL stay active when the first store opens. A failed store selection SHALL change nothing.

#### Scenario: Store without the listed products
- **GIVEN** a tour in store A with one finished and two open items, and store B sells none of the products
- **WHEN** store B becomes active
- **THEN** no tour is active, no finished state is shown, the list still has two open items, and „Einkauf starten“ is disabled with the reason

## REMOVED Requirements

### Requirement: Store overview renders stores on MapKit

**Reason**: The MapKit overview was deliberately replaced by a store picker without a map; the app no longer imports MapKit.

**Migration**: See „A store picker chooses the store and the Karte tab shows the indoor map“. Store coordinates are still decoded but no view shows them.
