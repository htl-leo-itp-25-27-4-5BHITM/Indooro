# ios-store-map-experience Specification

## Purpose
Defines the „Karte“ tab of the iOS app: the MapKit store overview, manual store selection, the scaled indoor layout map with markers and route line, target and tour panels, upsell preloading triggers (profile `full`), the settings sheet, and tap-based target or position setting.
## Requirements
### Requirement: Map tab switches between store overview and indoor map
The „Karte“ tab SHALL show either the outdoor store overview or the indoor layout view. WHEN the tab appears, the iOS app SHALL load mobile stores if none are loaded, SHALL open the indoor view IF a pending „open last store layout“ request exists and a store layout is active, and otherwise SHALL show the indoor view WHILE the active layout was activated by beacon detection, WHILE a shopping session is active for the active store, WHILE only an offline copy of a store layout exists and no store list is loaded, or WHILE the active layout is the store the shopper opened earlier from the store overview (`StoreMapPage.openedStoreID`, kept until the shopper returns to the overview). In the shipped profile `pilot`, beacon detection only suggests a store and the layout becomes active after the shopper confirms (see `mobile-store-detection`).

#### Scenario: Store detected by beacon before opening the tab
- **GIVEN** the active layout store was activated by beacon detection
- **WHEN** the customer opens the map tab
- **THEN** the indoor layout view is shown

#### Scenario: Shopper opened a store earlier
- **GIVEN** the shopper opened the map of a store and left the map tab
- **WHEN** the shopper opens the map tab again and that store's layout is still active
- **THEN** the indoor view of that store is shown, not the store overview

#### Scenario: No store activated
- **GIVEN** no store layout is active
- **WHEN** the customer opens the map tab
- **THEN** the store overview is shown

#### Scenario: Tour starts with a manually selected store
- **GIVEN** the customer selected a store manually earlier
- **WHEN** a shopping tour starts
- **THEN** the map tab opens directly in the indoor view of that store

### Requirement: Store overview renders stores on MapKit
The store overview SHALL render a SwiftUI `Map` with realistic elevation, the system user annotation, and one pin per mobile store whose persisted latitude is within −90…90 and longitude within −180…180. The app SHALL NOT derive coordinates from city names, store codes, or any other fallback. Stores without valid coordinates SHALL be excluded from pins and camera fitting and SHALL be listed in a selectable chip row „Ohne Kartenposition“. The initial camera SHALL center on latitude 48.3069 and longitude 14.2858 with span 0.34 × 0.48 degrees. WHEN the store list changes or the customer taps the locate button, the camera SHALL fit all pins with span `max(0.045, 1.8·Δlat + 0.035)` × `max(0.055, 1.8·Δlon + 0.045)`. The header SHALL show the title „Filialen“, the subtitle „Filialen werden geladen“, „1 Filiale“, or „<n> Filialen“ counting all active stores, and buttons to fit pins, reload stores (disabled while loading), and open settings. Store cards SHALL show name, address (or city), and store code.

#### Scenario: Three stores are loaded
- **GIVEN** three active stores with coordinates
- **WHEN** the overview is shown
- **THEN** three pins and three horizontally scrollable store cards with name, address, and store code are shown and the subtitle reads „3 Filialen“

#### Scenario: Store without coordinates
- **GIVEN** one of three active stores has no latitude
- **WHEN** the overview is shown
- **THEN** two pins are shown, the third store appears under „Ohne Kartenposition“, and tapping it loads its layout

#### Scenario: Store loading fails
- **GIVEN** `GET /mobile/stores` fails and no stores exist
- **WHEN** the overview is shown
- **THEN** the bottom panel shows the error message with a retry button

#### Scenario: Stores are loading for the first time
- **GIVEN** no stores are loaded yet and a request is running
- **WHEN** the overview is shown
- **THEN** a large progress indicator is centered on the map

### Requirement: Manual store selection loads the store layout
WHEN the customer taps a store pin or store card and no other selection is pending, the iOS app SHALL authorize upsell plan preloading for that store with reason `manual_store_tap` (effective in profile `full` only), mark the store as pending (showing a loading pin and disabling other pins), clear the target product, and load `GET /mobile/stores/{storeId}/layout/current`. WHEN the layout load finishes for the pending store, the app SHALL clear the search, dismiss the keyboard, and animate to the indoor view; WHEN it finishes for another store or fails, the app SHALL clear the pending state.

#### Scenario: Store tap succeeds
- **GIVEN** the overview shows „EUROSPAR Leonding/Hart“
- **WHEN** the customer taps its pin and the layout loads
- **THEN** the indoor view shows that store's layout and the header shows the store name

#### Scenario: Double tap during loading
- **GIVEN** a store selection is pending
- **WHEN** the customer taps another pin
- **THEN** the tap is ignored

### Requirement: Indoor view header and search
The indoor view SHALL show one floating top bar with a back button (accessibility label „Zur Filialübersicht“) that returns to the store overview (clearing target product and search and refitting pins), the active store name or „Marktkarte“, a notice line with the layout status WHILE the applied layout is a server fallback or an offline copy, a warning badge „Ersatzplan“ WHILE the applied layout is a server fallback, a settings button, and a search field „Produkt suchen“. WHEN the trimmed search text has more than two characters, the app SHALL search products with `size=50` scoped to the active store; otherwise it SHALL clear the results. Results SHALL be shown in a floating panel under the search field with rows whose navigate action is labeled „Auf Karte zeigen“, and SHALL show „Produkte werden gesucht …“ WHILE the request runs, „Suche fehlgeschlagen“ with the error and „Erneut versuchen“ WHEN the request failed, or the compact empty state „Keine Produkte gefunden“ with „Probiere einen anderen Suchbegriff oder suche in der Planung über Kategorien.“.

#### Scenario: Customer searches on the map
- **GIVEN** the indoor view is visible
- **WHEN** the customer types „butter“
- **THEN** a product search for „butter“ is sent and results appear above the map

#### Scenario: Customer returns to overview
- **GIVEN** a target product is set
- **WHEN** the customer taps the back button
- **THEN** the store overview is shown and the target product is cleared

#### Scenario: Search while offline
- **GIVEN** the device is offline
- **WHEN** the customer types „butter“
- **THEN** the panel shows „Suche fehlgeschlagen“ and „Erneut versuchen“

#### Scenario: Default layout delivered for a store
- **GIVEN** the store has no active layout and the server returns `fallback: true`
- **WHEN** the indoor view is shown
- **THEN** the header shows the badge „Ersatzplan“ and the notice names the Standard-Layout (kein aktives Filial-Layout)

### Requirement: Indoor map renders the layout to scale
The indoor map SHALL start with the whole floor visible between the top bar and the tab bar (see „Whole store visible at start“). It SHALL render the layout grid at a fitted `pixelsPerMeter` that is at most twice the size at which the whole floor fits (`MapView.maximumStartZoom`), inside a zoomable scroll view whose minimum zoom is the whole-store zoom (the shopper cannot zoom out beyond it) and whose maximum zoom is 2.5 (or the whole-store zoom if larger). The z-order SHALL be: canvas and grid lines, shelves and zones (60), route line (80), inactive stop markers (96), target marker (110), active stop marker (120), and user marker (130).

#### Scenario: Wide layout on a narrow phone
- **GIVEN** a 30 m × 12 m layout on a 390-point wide screen
- **WHEN** the map renders
- **THEN** the complete layout width is visible without horizontal scrolling at the start zoom

#### Scenario: Customer pinches
- **GIVEN** the map is at zoom 1.0
- **WHEN** the customer pinches beyond 2.5
- **THEN** the zoom stays at 2.5

#### Scenario: Customer pinches out
- **GIVEN** the map shows the whole store
- **WHEN** the customer pinches further out
- **THEN** the zoom stays at the whole-store zoom

### Requirement: Layout elements are drawn with zone styling
The indoor map SHALL draw every non-beacon layout element at its `x`, `y`, `width`, and `height` in meters, rotated by `rotation` degrees, colored by a zone palette derived from the element label or category. Individual shelves SHALL NOT carry their own title; titles are drawn as zone labels (see „One readable label per zone“). Beacons and axes SHALL only be drawn WHILE the debug tracking mode is active.

#### Scenario: Rotated shelf
- **GIVEN** a shelf with `rotation: 90`
- **WHEN** the map renders
- **THEN** the shelf is drawn rotated by 90 degrees around its center

#### Scenario: Normal customer mode
- **GIVEN** tracking mode is „Mit Ortung“ in a release build
- **WHEN** the map renders
- **THEN** beacon icons and coordinate axes are hidden

### Requirement: User marker shows heading only when reliable
The indoor map SHALL draw the user marker at the displayed user position with a 0.5-second ease-in-out position animation, and SHALL rotate the marker arrow by the published heading only WHILE `isUserHeadingReliable` is true; otherwise the arrow SHALL point north on screen.

#### Scenario: Heading is unreliable
- **GIVEN** the compass heading is unavailable or its accuracy is worse than 25 degrees
- **WHEN** the marker is drawn
- **THEN** the arrow is not rotated

### Requirement: Route line is drawn from the navigation route
WHILE the active route contains points, the indoor map SHALL draw only the remaining route, from the current route progress point to the destination, scaled to the map, and SHALL display the remaining route length as „Noch ca. <n> m“ or „Noch unter 1 m“, falling back to straight-line distance between the projected position and the target WHEN the route has fewer than two points, and SHALL show „Ziel ist auf der Karte markiert“ WHEN no distance is available. The user marker SHALL animate between consecutive published positions.

#### Scenario: Route of 12.4 m
- **GIVEN** the remaining route length is 12.4 meters
- **WHEN** the target card is shown
- **THEN** it displays „Noch ca. 12 m“

#### Scenario: Customer walks along the route
- **GIVEN** a 30 m route and the customer has progressed 10 m along it
- **WHEN** the map is drawn
- **THEN** the first 10 m of the route are not drawn and the card shows „Noch ca. 20 m“ without a new route being built

### Requirement: Target card offers route and planning actions
WHILE a target product is set and no shopping tour is active, the indoor view SHALL show a product panel (`StoreMapPage.productPanel`) with two detents that the shopper switches by tapping or dragging the handle. The collapsed panel SHALL show the product name, the shelf label or „Nicht im Testbereich – bitte Personal fragen“, a close button „Ziel entfernen“, a „Route starten“ button, and an „Einplanen“ button that adds the product to the selected list. The expanded panel SHALL additionally show the shelf detail (see „Shelf location is described in customer words“), the price, and the route origin WHEN the route starts from a fallback origin. WHILE a route to the target is active, the app SHALL show a compact route panel with the direction, the remaining distance, and „Route beenden“.

#### Scenario: Customer starts the route
- **GIVEN** the product panel for „Butter“ is visible
- **WHEN** the customer taps „Route starten“
- **THEN** the route to the matching shelf is calculated and drawn and the route panel is shown

#### Scenario: Customer expands the panel
- **GIVEN** the collapsed product panel is visible
- **WHEN** the customer taps the handle
- **THEN** shelf detail, price and route origin become visible

### Requirement: Tour panel controls the active shopping session
WHILE a shopping session snapshot exists, the indoor view SHALL show the tour panel instead of the target card. The panel (`ShoppingSessionPanel`) SHALL show the active stop title, a preview of up to two item names with „+<n>“, the route-mode button („Optimiert“ or „Listenreihenfolge“), a „Neu planen“ button, „<n> Stopps · <m> offen“ („1 Stopp“ for one stop), an „Erledigt“ button, an „Überspringen“ button, and „<n> Artikel ohne Regalposition“ WHEN unresolved items exist. WHEN no stop remains, the panel SHALL show „Alle Stopps erledigt!“ with „Einkaufen öffnen“. WHEN a stop is marked done or skipped, the app SHALL request the upsell opportunity `station:<stopId>` with source `shopping_session` and then preload plans for the remaining stops.

> **Status 2026-12-12 — PROFILE full ONLY:** the upsell request after „Erledigt“ and „Überspringen“ (`StoreMapPage.requestUpsellForCompletedStop`) has no effect in the shipped profile `pilot`; the rest of the panel is active. Tracked: none.

#### Scenario: Stop is completed
- **GIVEN** the active stop „Molkerei“ contains two open items
- **WHEN** the customer taps „Erledigt“
- **THEN** both items become done, the next planned stop becomes the route target, and the upsell opportunity for „Molkerei“ is evaluated

#### Scenario: Route mode toggled
- **GIVEN** route mode is „Optimiert“
- **WHEN** the customer taps the mode button
- **THEN** route mode becomes „Listenreihenfolge“, is persisted, and the remaining stops are re-planned

#### Scenario: Re-planning on request
- **GIVEN** a tour is active in optimized mode
- **WHEN** the customer taps „Neu planen“
- **THEN** the remaining stops are re-planned from the current projected position and the route is rebuilt to the new active stop

### Requirement: Map tab preloads upsell plans on tour changes
WHILE a shopping session is active, the map tab SHALL call upsell plan preloading with the ordered stops, unresolved items, the active store (active layout store, otherwise detected store), and source `shopping_session` WHEN the tab appears, the active list changes, the current stop changes, the active store changes, or a layout load finishes.

> **Status 2026-12-12 — PROFILE full ONLY:** `UpsellModel.preloadPlan` returns early when `AppEnvironment.allowsExtendedFeatures` is false (shipped profile `pilot`), so no plan is preloaded. Tracked: none.

#### Scenario: Layout finishes loading during a tour
- **GIVEN** a tour is active
- **WHEN** the store layout finishes loading
- **THEN** the session is re-synchronized and plan preloading is requested

### Requirement: Settings sheet exposes tracking and map options
The settings sheet SHALL be presented with the title „Einstellungen“ and SHALL contain: WHEN study mode is enabled, a „Testleitung“ entry; section „Ortung“ with the picker „Modus“ („Mit Ortung“, „Ohne Ortung“) and the current position as „<x>m / <y>m“ with one decimal; section „Karte“ with „Kartengröße“ as percentage and a slider from 0.65 to 2.5 in steps of 0.05 (Debug builds additionally the toggle „Tippen setzt Ziel“); and, in profile `full` only, section „AR“ with „AR Route starten“, disabled WHILE the route has fewer than two points together with the hint „Wähle zuerst ein Ziel, damit eine Route berechnet werden kann.“. WHEN „AR Route starten“ is tapped, the app SHALL dismiss the sheet and present the AR view full screen after 0.35 seconds. The app SHALL start with „Ohne Ortung“; the shopper chooses „Mit Ortung“ to start beacon positioning.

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
WHILE the debug tracking mode („Ohne Ortung“) is active or „Tap setzt Ziel“ is disabled (it is disabled in „Ohne Ortung“; the toggle is visible in Debug builds only), the indoor map SHALL accept taps and convert the tap location to meters; IF „Tap setzt Ziel“ is enabled THEN the tap SHALL set the route target, otherwise it SHALL perform a manual position calibration. The map SHALL show the badge „Tippen setzt Ziel“ or „Tippen setzt Position“ WHILE taps are accepted.

#### Scenario: Manual calibration by tap
- **GIVEN** tracking mode is „Mit Ortung“ and „Tap setzt Ziel“ is disabled
- **WHEN** the customer taps at 4.2 m / 7.9 m
- **THEN** the user position is calibrated to the nearest walkable edge near that point

#### Scenario: Customer mode with target taps enabled
- **GIVEN** tracking mode is „Mit Ortung“ and „Tap setzt Ziel“ is enabled
- **WHEN** the customer taps the map
- **THEN** no target or position change happens

### Requirement: Shelf location is described in customer words
The product panel and the tour panel SHALL describe the location of a product with the label of the matched shelf element as primary text and, WHEN the `fach` and `reihe` segments of the product's `layoutCode` are numeric, with the detail „<fach>. Boden von unten · Position <reihe>“. WHEN the matched shelf has no label, the primary text SHALL be „Regal <meter>“. Customer-facing views SHALL NOT display the category code segment of `layoutCode`. WHEN no shelf matches, the card SHALL show „Nicht im Testbereich – bitte Personal fragen“.

#### Scenario: Labeled shelf
- **GIVEN** a product with layoutCode `800/1/3/2` and a matching shelf labeled „Gang 4 · links · Backzutaten“
- **WHEN** the expanded product panel is shown
- **THEN** it shows „Gang 4 · links · Backzutaten“ and „3. Boden von unten · Position 2“ and does not show „800“

#### Scenario: Shelf without label
- **GIVEN** a product with layoutCode `310/2/1/1` and a matching shelf without label
- **WHEN** the expanded product panel is shown
- **THEN** it shows „Regal 2“ and „1. Boden von unten · Position 1“

#### Scenario: No matching shelf
- **GIVEN** a product whose layoutCode matches no shelf in the active layout
- **WHEN** the customer selects it
- **THEN** the panel shows „Nicht im Testbereich – bitte Personal fragen“ and no route is drawn

### Requirement: Customer can set the position with „Ich bin hier“
The indoor map SHALL offer one position control WHILE a store layout is shown: a warning chip („Position ungenau“ or the navigation status message, with „Festlegen“) WHILE the position is untrusted, otherwise a round button. Both SHALL open a menu with „Ich bin hier“ and „QR-Code scannen“. Activating „Ich bin hier“ SHALL show the hint „Tippe auf deinen Standort“, and the next tap on the map SHALL set the manual position at the nearest walkable point regardless of the „Tippen setzt Ziel“ setting, then end the one-shot mode. The tour panel SHALL show „Route ab Eingang“ or „Route ab <Stopp>“ WHILE the route starts from a fallback origin.

#### Scenario: Correcting the position
- **GIVEN** „Tippen setzt Ziel“ is on and the route starts at the entrance
- **WHEN** the customer taps „Ich bin hier“ and then taps a point in aisle 5
- **THEN** the manual position is set to the nearest walkable point in aisle 5, the route is rebuilt from there, and the next map tap sets a target again

#### Scenario: Fallback origin is visible
- **GIVEN** no trusted position and a completed stop „Kaffee“
- **WHEN** the tour panel is shown
- **THEN** it contains „Route ab Kaffee“

### Requirement: Whole store visible at start
The iOS store map SHALL show the complete store floor between the top bar and the tab bar when the shopper opens the map and no product, route or tour stop is selected.

#### Scenario: Open the map of a store wider than the screen
- **WHEN** the shopper opens the map of a 32 m x 25 m store on a portrait iPhone with no selection
- **THEN** all four edges of the floor are visible and no floor part lies under the top bar or the tab bar

#### Scenario: Return to the whole store
- **WHEN** the shopper has zoomed or panned the map and taps "Ganzen Markt zeigen"
- **THEN** the map shows the complete store floor again

### Requirement: One readable label per zone
The iOS store map SHALL draw one label for each group of connected shelves that share a title, and SHALL NOT draw labels that overlap each other.

> **Status 2026-12-12 — PARTLY MET:** the layout logic (`MapZoneLabelLayout`, `Views/Components/MapZoneLabels.swift`) is implemented and unit-tested, but the nightly accessibility audit (`.github/workflows/ios-a11y-audit.yaml`) has failed since 2026-12-05 on insufficient contrast and clipped text of these zone labels. Whole-store camera and the retained open store have no automated test. Tracked: none.

#### Scenario: Four neighbouring shelves of one category
- **WHEN** four touching shelves carry the title "Drogerie & Körperpflege"
- **THEN** the map shows the title once, centred on the group

#### Scenario: Labels that would collide
- **WHEN** two zone labels would overlap at the current zoom
- **THEN** the map shows only the label of the larger zone until the shopper zooms in

### Requirement: Untrusted positions are rendered as degraded
WHILE the tracking mode is beacon and the navigation state is low confidence or fewer than three beacon measurements are active, the indoor map SHALL draw the user marker at 45 % opacity with a dashed uncertainty ring of 3 m radius and SHALL show the position chip with the current navigation status message or „Position ungenau“ and the action „Festlegen“, which opens the position menu (see „Customer can set the position with „Ich bin hier““).

#### Scenario: Two beacons visible
- **GIVEN** only two beacons have fresh measurements
- **WHEN** the map renders the user marker
- **THEN** the marker is translucent with an uncertainty ring and the chip „Position ungenau“ is shown

#### Scenario: Confidence recovers
- **GIVEN** the chip is shown
- **WHEN** confidence reaches 0.55 with at least three beacons
- **THEN** the marker is drawn fully opaque and the chip becomes the round position button

#### Scenario: Debug mode
- **GIVEN** tracking mode is „Ohne Ortung“
- **WHEN** the customer calibrates the position by tap
- **THEN** the marker is drawn fully opaque without chip

