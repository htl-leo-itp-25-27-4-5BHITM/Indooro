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
| Map open, tap hint (first 3 s) | | `*-0-map-hint` |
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
  The floor sits on a light grid surface that is part of the scrolled content and
  reaches every screen edge, also while panning. The page passes the height
  covered at the top (bar and chip) and at the bottom (tab bar and panel).
- **Zoom instead of rotation.** The demo floor is landscape (24 x 14 m) on a
  portrait phone. The floor is drawn large enough to fill the height of the free
  area, at most 2x the size at which it fits completely; it overflows sideways
  and is panned, and pinch-out shows the whole floor. It is drawn at that size
  (not scaled up by the scroll view), so labels stay sharp; shelf labels and
  icons may now grow to 17 pt and 22 pt. Rotating the plan by 90 degrees was
  rejected: the plan would no longer match the admin floor plan and the printed
  marker sheets, the heading arrow and tap-to-position would need a second
  coordinate transform, and every label would need its own counter-rotation.
- **Camera follows the subject.** When a product, a route or a tour stop is
  selected, the map moves to it; a route is zoomed so it fits completely between
  the bar and the panel (start and goal visible, line large). Without a subject
  the camera starts on the known position, or on the entrance when there is none,
  with that point in the lower third; the camera keeps the floor filling the free
  area, so the entrance at the floor's edge does not leave half the screen empty.
  Walking along a route does not move the camera, so it never fights the user's
  own panning.
- **One floating bar.** Back, store name, settings and the search field share one
  `.regularMaterial` card. The "Aktive Filiale • date" line is gone; a second line
  appears only for an unusual plan source (offline copy or fallback plan). The
  decorative viewfinder icon in the search field was removed: it did nothing.
- **Search never moves the map.** Results, the loading row and a compact
  "Keine Produkte gefunden" state float under the bar in the same material as the
  bar (result rows drop their own opaque fill there, also in dark mode). Up to
  two results show without a scroll view, more scroll inside a 360 pt panel.
- **One position control.** While the position is untrusted, a chip
  "Position ungenau · Festlegen" (`positionBanner`); once trusted, a round
  location button (`positionMenu`). Both open one menu with "Ich bin hier" and
  "QR-Code scannen". "Position setzen" did exactly the same as "Ich bin hier", so
  the menu keeps only one of them. While the user picks a spot, the chip is
  replaced by "Tippe auf deinen Standort" with a cancel button.
- **Transient tap hint.** "Tippen setzt Ziel" shows once per app run for 3 s when
  the map opens (`*-0-map-hint`), and again only when the tap mode changes in the
  settings.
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

## Follow-up: whole store at start, zone labels

The first version started the floor at "cover" size. A real store (Spar layout,
32 m x 25 m) was cut off at the right edge, and every shelf printed its own title.

- The map now starts with the whole store between the top bar and the tab bar.
  Minimum zoom is this overview.
- Double tap zooms in on a point and back. "Ganzen Markt zeigen" appears after
  zoom or pan and returns to the overview.
- One label per zone (connected shelves with the same title) at a constant
  on-screen size. Colliding labels hide the smaller zone until the shopper zooms in.
- Single tap, double tap and the debug long press are UIKit recognizers on the
  scroll view. A SwiftUI gesture inside the hosted map blocked them.

Captures (taken with the simulator, Spar layout served by a local mock):
`overview-se-light-1-spar-overview.jpg`, `overview-se-dark-1-spar-overview.jpg`,
`overview-pro-light-2-product-route.jpg` (UI test store, product selected).
