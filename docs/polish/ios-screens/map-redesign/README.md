# iOS store map: map-first redesign (before and after)

The "Karte" tab after a store is chosen. Before, the floor plan was a small card
below a header, a chip row, a "Position ungenau" card, a search card and a
permanent hint pill. Search results and the product card pushed the map down;
on an iPhone SE the map disappeared completely while a product was selected.

## Method

- Xcode 26.3, iOS 26.3.1 simulators `iPhone SE (3rd generation)` (4.7", 375x667 pt)
  and `iPhone 17 Pro` (6.3", 402x874 pt), status bar fixed to 9:41.
- App built from this branch (after) and from `origin/main` at `c04ccc82` (before),
  started with `-uiTesting` against `scripts/dev/mock_mobile_api.py` with
  `MOCK_DATASET=ui-test-store` (store "UI-Testmarkt").
- The same flow for every capture: Karte tab, store card, search "Joghurt",
  "Auf Karte zeigen" on the result.
- XCUITest runners do not start on this Mac (`DTServiceHub` not blessed), so the
  flow was driven by simulator taps; the UI tests run in CI (`swift-tests`).

File name: `<before|after>-<se|pro>-<light|dark>[-AXXXL]-<n>-<state>.jpg`.

| State | Before | After |
| --- | --- | --- |
| Map open | `*-1-map` | `*-1-map` |
| Search results | `*-2-search` | `*-2-search` |
| Product selected | `*-3-product` | `*-3-product` |
| Product panel expanded | | `after-pro-light-4-product-expanded` |
| Route to the product | | `after-pro-light-5-route` |
| Position menu | | `after-pro-light-6-position-menu` |
| Picking the own position | | `after-pro-light-7-tap-position` |
| Position set (round button) | | `after-pro-light-8-trusted` |
| Shopping tour | | `after-pro-light-9-tour` |
| Accessibility XXXL (capped at xxxLarge) | | `after-se-light-AXXXL-*` |

## Design decisions

- **Map fills the screen.** `MapView` spans the whole screen behind the controls.
  The page passes the height covered at the top (bar and chip) and at the bottom
  (tab bar and panel). The floor is fitted to the screen width (8 pt margin) and
  centred in the free band; when zoomed in it can be scrolled out from under the
  controls. Opening or expanding the bottom panel moves the floor up instead of
  shrinking it.
- **One floating bar.** Back, store name, settings and the search field share one
  `.regularMaterial` card. The "Aktive Filiale • date" line is gone; a second line
  appears only for an unusual plan source (offline copy or fallback plan). The
  decorative viewfinder icon in the search field was removed: it did nothing.
- **Search never moves the map.** Results, the loading row and a compact
  "Keine Produkte gefunden" state float under the bar in a material panel. Up to
  two results show without a scroll view, more scroll inside a 360 pt panel.
- **One position control.** While the position is untrusted, a chip
  "Position ungenau · Festlegen" (`positionBanner`); once trusted, a round
  location button (`positionMenu`). Both open one menu with "Ich bin hier" and
  "QR-Code scannen". "Position setzen" did exactly the same as "Ich bin hier", so
  the menu keeps only one of them. While the user picks a spot, the chip is
  replaced by "Tippe auf deinen Standort" with a cancel button.
- **Transient tap hint.** "Tippen setzt Ziel" shows for 4 s when the map opens or
  the tap mode changes, then fades.
- **Product bottom panel with two detents.** Collapsed: name, shelf, "Route
  starten" and "Einplanen"/"Geplant". Expanded (tap or drag the handle): shelf
  detail, price and route origin. At accessibility sizes "Einplanen" becomes an
  icon button (VoiceOver still reads "Einplanen") so "Route starten" keeps its
  label on one line. The panel is a custom view above the floating tab bar, not a
  system sheet, because a sheet would cover the tab bar and conflict with the
  settings and scanner sheets.
- **Compact route panel.** While a route to one product runs, the panel shows the
  direction, stop text, remaining distance and "Route beenden" only.
- **Tour.** The shopping tour panel is unchanged and floats at the bottom like the
  product panel.
- Text in the floating controls stays capped at `.xxxLarge`, the search field is
  single-line, and no app-wide tint or appearance was changed. Positioning code
  (`BeaconManager`) is untouched.

## UI test changes

- `UITestSupport.openPositionMenu` opens the position menu; the QR scanner helper
  and `PositionUITests` use it before tapping "QR-Code scannen" or "Ich bin hier".
- `PositionUITests` taps the middle of the floor (`mapSummary`) instead of the
  middle of the full-screen `storeMap` element. The assertions are unchanged.
- The nightly accessibility audit evidence captures the store name, the position
  chip and both menu items instead of the removed date line and chip row.
