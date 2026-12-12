# iOS screen evidence: simulator captures (extend-ios-ui-verification 2.1 to 2.3)

Captures of the iOS screens that the XCUITest audits do not reach, in light and
dark appearance, at `large` and `accessibility-extra-extra-extra-large` (AXXXL),
before and after the fixes listed below.

## Method and environment

- Simulator `Indooro-Parity`, iPhone 17, iOS 26.3.1, Xcode 26.3. The task named
  `Indooro-A11y` (iOS 18.6); this Mac's Xcode 26.3 cannot start UI test runners on
  it (`DTServiceHub` not blessed), so iOS 26.3.1 was installed and used for every
  capture, before and after.
- Fixed status bar (9:41), fixtures as in `docs/archive/polish/ios-tokens/README.md`
  (`-uiTesting`, mock API with `ui-test-store`, container reinstalled per
  combination, full feature profile where the screen needs it).
- No XCUITest or `agent-device` input was possible, so a temporary launch-argument
  shim (not committed) presented each state: it set the tab, opened the store,
  assigned an upsell prompt with two suggestions, a transfer package, the study
  sheet (`INDOORO_STUDY_MODE=1`), the item selection sheet and `.beacon`
  tracking mode with location access revoked (`simctl privacy revoke location`).
  Fixture texts (long list name, long product names) are deliberately long to
  stress wrapping.

## Screens and captures

File name: `<id>-<screen>-<light|dark>-<L|AXXXL>-<before|after>.jpg` (360 px wide).

| Id | Screen | Notes |
| --- | --- | --- |
| B1 | Upsell sheet ("Passt gut dazu") | two suggestions, over the Einkaufen tab |
| B2 | Permission banner ("Standortzugriff fehlt") | map tab in "Mit Ortung" mode, location revoked |
| B3 | Study mode ("Testleitung") | start form |
| B4 | List import sheet ("Liste importieren") | transfer package, 3 articles |
| B5 | Item selection sheet ("Artikel teilen") | export; the system share sheet is not ours |
| B6 | Store map (Karte, UI-Testmarkt layout) | grid clip as on main |
| B7 | Store overview (Filialen) | after only; the "before" B2 shows it behind the banner |

## Findings and fixes

All findings are at AXXXL unless noted. Dark appearance is identical to light for
all of these: `ContentView` sets `.preferredColorScheme(.light)`, so system dark
mode changes only system chrome. That is existing behaviour, not changed here.

| # | Finding | Fix | Commit |
| --- | --- | --- | --- |
| 1 | Permission banner (B2): labels truncated ("Standortzugr...", "Einstellungen..."), the banner grew into the status bar area and had no vertical padding | `fixedSize(horizontal: false, vertical: true)` on the labels and the button, 8 pt vertical padding, `dynamicTypeSize(...xxxLarge)` as for the other map overlays | `ddf1c442` |
| 2 | Import sheet (B4): value column of the "Datei" rows broke long names letter by letter ("Wo-chen-ein-kauf...") | title above value when `dynamicTypeSize.isAccessibilitySize` | `809da162` |
| 3 | Upsell sheet (B1): only the title and the first lines fit the 360 pt and medium detents, suggestions and buttons were reachable only by scrolling | added a `.large` detent | `14a22250` |
| 4 | Store overview (B7): fixed 220 pt store cards truncated name and code ("UI-T...", "UITEST...") and wrapped the address per syllable | `dynamicTypeSize(...xxxLarge)` on the overview overlay | `3c9b3cb7` |

No copy defects were found (all texts German, no placeholder or technical text).
No contrast defect was found: disabled controls ("Sitzung starten", "Kopie teilen")
are intentionally dimmed system-disabled states; text and action colours follow
the token palette. Study mode (B3), item selection (B5) and the store map (B6)
needed no change; the map overlay keeps its accepted `.xxxLarge` cap.

## Limits

- AR route view and the camera QR scanner need a real device and camera; only
  their entry points could be checked in the simulator.
- Bluetooth state cannot be changed in the simulator, so the "Bluetooth ist aus"
  banner variant is verified by code reading only; the location variant shares
  the same layout.
- The system share sheet (`UIActivityViewController`) and the file picker are
  system UI and not captured.
- Dark appearance does not restyle the app (forced light colour scheme, see above).
- Captures are single viewport screenshots: content below the fold at AXXXL was not
  scrolled through.
