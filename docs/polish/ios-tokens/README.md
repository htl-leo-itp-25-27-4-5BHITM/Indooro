# iOS token migration: same-simulator parity (add-ui-quality-gates 3.7)

Evidence that the generated-token migration of the iOS app (PRs #253, #255, #269)
did not change how the app looks. The same six screens were captured from the
pre-migration source and from the post-migration source on one simulator and
compared pixel by pixel.

## Method

- Simulator: `Indooro-Parity`, iPhone 17, iOS 26.3.1 (23D8133), Xcode 26.3.
  One device for all captures. The dev Mac's Xcode 26.3 does not start UI test
  runners against the iOS 18.6 device (`DTServiceHub` cannot be blessed), so the
  iOS 26.3 runtime was installed and used for *both* sides.
- Status bar fixed with `simctl status_bar override --time 9:41` (battery full,
  4 cellular bars, 3 Wi-Fi bars).
- Fixtures: `-uiTesting` (mode "Ohne Ortung", no location prompt), empty list
  (`-shoppingListStore.v1 ""`), mock API `scripts/dev/mock_mobile_api.py` with
  `MOCK_DATASET=ui-test-store` on 127.0.0.1:18090, app container reinstalled
  before every combination.
- Appearance: `simctl ui appearance light|dark`. Content size: launch argument
  `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL` (`large`) and
  `UICTContentSizeCategoryAccessibilityXXXL` (`accessibility-extra-extra-extra-large`).
- Navigation: XCUITest and `agent-device` input could not be used on this Mac (same
  `DTServiceHub` limitation). Both trees therefore received the *same* temporary
  launch-argument shim (`-captureTab`, `-captureSearch`, `-captureSeed`,
  `-captureStore`, `-captureSettings`) that selects the tab, fills the search
  field, plans the first "Milch" hit, opens the first store and the settings sheet.
  The shim only drives navigation; it is not part of this change and was never
  committed.
- Pixel diff: ImageMagick `compare -metric AE -fuzz 3%` on the full-size
  1206 x 2622 PNGs.

## Commits

| Side | Commit | Meaning |
| --- | --- | --- |
| before | `8bab3863` | last commit before the token integration (`design-tokens/INVENTORY.md`) |
| after | `9af1309e` | PR #269, final token PR (#253 and #255 are ancestors) |

`9af1309e` rather than current `main` is the "after" side on purpose: later
commits (#271, #274) intentionally changed layout (clipping, section headers,
umlauts, Dynamic Type) and would hide or mix up conversion drift. A first run
against `ba931a63` showed exactly those deltas on Planung and Rezepte (0.2 and
2 percent of pixels) and is not part of this evidence.

## Pairs and result

Screens: Start, Karte (UI-Testmarkt layout), Planung (search "Milch"),
Einkaufen (one item planned), Rezepte (full profile), Einstellungen
(settings sheet). Each screen in light and dark, at `large` and
`accessibility-extra-extra-extra-large`: 24 pairs.

- 23 of 24 pairs are **pixel identical** (0 differing pixels at 3 % fuzz).
- `6-einstellungen-light-L` and `6-einstellungen-dark-L` differ in 0.5 % / 0.9 %
  of pixels. All of it lies in the "Diagnose" log, which prints wall-clock
  timestamps. Cropping the settings sheet above the log
  (`-extract 1206x1700+0+0`) gives 0 differing pixels for both.
- No colour, spacing, radius or font drift. No fix to the generated-token
  consumption was necessary and no pre-migration expectation was changed.

Note: the app sets `.preferredColorScheme(.light)` in `ContentView`, so the
dark system appearance renders the same light UI apart from system chrome. The
dark pairs are included to prove that.

## Web check

The web visual baselines were not refreshed by the token PRs:

- `git log --oneline -- admin-ui/tests/browser/visual/screens.spec.ts-snapshots pilot-showcase/tests/e2e/visual/snapshots web-quality`
  lists no commit of #255 or #253. #269 (`9af1309e`) touches only
  `web-quality/server.mjs` (3 added, 1 removed line, no baseline image).
  Last baseline-touching commits are #263, #260, #258, #257, #252, #248, #249,
  all before the migration closed.
- Green main CI after #269: `ci.yaml` run `46202512667` (commit `a1d6d039`, #268):
  `web-quality`, `admin-ui-browser` and `pilot-showcase-browser` all `success`.
  The first run on `9af1309e` (`46202317489`) failed only `pilot-showcase-browser`
  with a 120 s timeout in the `store3d` mobile test (`locator.click`), 121 other
  showcase tests passed and no visual comparison failed; the next push is green.
  Later main runs (`46236032235`, #271) are green as well.

## Files

`<screen>-<light|dark>-<L|AXXXL>-<before|after>.jpg`, 360 px wide JPEG
(`1-start`, `2-karte`, `3-planung`, `4-einkaufen`, `5-rezepte`, `6-einstellungen`).
`L` is `large`, `AXXXL` is `accessibility-extra-extra-extra-large`.
