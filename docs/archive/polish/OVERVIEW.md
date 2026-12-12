# UI rework overview

Single entry point for all UI polish and quality work on every Indooro platform.

- Goal: make every surface consistent, readable at any text size, accessible, themeable and guarded by automated gates.
- Timeframe: 2026-11-25 (OpenSpec `polish-platform-consistency`, [#228](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/228)) to 2026-11-29 (`add-ui-quality-gates` archived, [#276](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/276); iOS simulator evidence, [#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275)). Updated 2026-12-05 after PR [#273](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/273) (iOS dark and rename alert audits) and [#282](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/282) (audit follow-up) merged.
- How to use: start with the table, jump to the surface section, follow the PR link for the diff and the evidence link for before/after screenshots. Per-area detail lives in `docs/archive/polish/*/README.md`; hand-off notes in [`HANDOFF.md`](../../../HANDOFF.md); gate commands in [`docs/guides/ui-quality-gates.md`](../../guides/ui-quality-gates.md).

## At a glance

| Surface | Main changes | PRs |
|---|---|---|
| iOS app | Truncation and Dynamic Type fixes, German copy, map labels and VoiceOver, generated tokens, accessibility audits, sheet fixes | [#235](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/235), [#247](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/247), [#253](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/253), [#261](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/261), [#266](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/266), [#267](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/267), [#269](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/269), [#271](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/271), [#274](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/274), [#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275) |
| Admin UI | Shared `DataTable`, unified buttons and copy, state components, editor fits viewport, 390/768 responsive, phone cards, dark mode, lazy routes | [#232](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/232), [#234](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/234), [#236](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/236), [#238](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/238), [#240](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/240), [#258](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/258), [#259](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/259), [#260](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/260), [#263](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/263) |
| Customer web + landing | Copy, focus ring, mobile spacing, map labels not clipped, visual and axe gates, tokens, dark mode | [#230](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/230), [#249](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/249), [#255](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/255), [#269](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/269) |
| Pilot showcase | Layout and copy at 375/768/1440, visual and axe gates, dark mode, error state for failed 3D import | [#233](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/233), [#243](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/243), [#248](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/248), [#251](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/251), [#258](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/258), [#260](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/260) |
| Legacy web and Android docs | `app/` marked legacy (not deployed), contract docs updated | [#229](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/229) |
| Cross-cutting | Design tokens, dark mode, visual baselines, axe gates, iOS audit workflow, bundle budgets, CI | [#246](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/246), [#250](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/250), [#255](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/255), [#256](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/256), [#257](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/257), [#259](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/259), [#265](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/265), [#268](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/268) |

## iOS app

Evidence: `docs/archive/polish/ios/` (before/after, iPhone SE and 16 Pro, iOS 18.6), `docs/archive/polish/ios-tokens/` (24 pixel-identical parity pairs), `docs/archive/polish/ios-screens/` (sheets, light/dark, Large vs AXXXL).

Cross-screen changes ([#235](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/235), [#274](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/274)):
- No fixed heights or truncation with large text on Start, shopping list, store cards, recipe cards and category tiles.
- Sheets use the app tint instead of system blue.
- German copy: prices as `€ 1,79`, "Min.", "…", "50 %", shorter titles and placeholder; umlauts instead of transliteration ("nächsten" in Settings, String Catalog entry).
- Dynamic Type verified up to Accessibility XXXL on all tabs (modernize-ios-client-architecture 12.2-12.4).

Per screen:
- **Start**: no truncation at large text; token parity check (`1-start-*` captures in `ios-tokens/`). Introduction sheet scrolls at large sizes (was cut off).
- **Karte / store map**: position hint no longer truncated on small iPhones; controls and subtitle wrap; shelf tiles show the aisle ("Gang 1") when the name does not fit; entrance label upright; tap hint above the map; subtitle without store name; map centred; meter axis labels (`MapAxes`) removed; overlay text capped at `.xxxLarge`. VoiceOver: map container "Marktkarte" with target/distance/position value, separate stop elements announce station, open/current state and article hints ([#274](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/274)). Store overview: `dynamicTypeSize(...xxxLarge)` so 220 pt store cards no longer truncate name and code ([#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275)).
- **Planung / search**: no fixed heights; captured at normal and AX sizes (`ios/after/se-planning*.png`, `se-search.png`).
- **Einkaufen / shopping + tour**: list no longer truncated at AX sizes. Tour panel: stop text full width, route controls on their own row, repeated shelf name removed, "1 Stopp" singular, duplicate "Ich bin hier" / "QR-Code scannen" row hidden during a tour at accessibility sizes; VoiceOver tour progress ([#274](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/274)). Audit coverage for tour states ([#271](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/271)).
- **Rezepte**: recipe detail was wider than the screen because of the aspect-filled image; fixed. Audit coverage ([#271](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/271)).
- **Einstellungen**: German copy fix; dark-system capture (`ios/after/se-settings-dark.png`).
- **Upsell sheet ("Passt gut dazu")**: added a `.large` detent, because suggestions and buttons were only reachable by scrolling at 360 pt ([#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275), `ios-screens/B1-*`).
- **Import / share transfer sheets ("Liste importieren", "Artikel teilen")**: in the "Datei" rows the title now sits above the value at accessibility sizes, so long names no longer break letter by letter ([#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275), `B4`, `B5`).
- **Permission banner ("Standortzugriff fehlt")**: labels were truncated ("Standortzugr..."); now vertical wrapping, 8 pt padding and `.xxxLarge` cap ([#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275), `B2`).
- **Study mode ("Testleitung")**: captured, no change needed (`B3`).
- **Rename alert**: audited with the edited native alert and keyboard (PR [#273](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/273)). UIKit crashes in the Dynamic Type and clipping passes of this alert, so those two passes are skipped for it only.
- **Dark appearance**: `-uiTestingDarkAppearance` switches the app to dark in DEBUG UI tests only; the shipped app stays light. #273 added dark audits for Start, map, planning, shopping, recipes and settings, plus exact, evidence-backed exclusions and maximum-size crops.
- **#273 fixes**: content kept clear of the floating tab bar and modal chrome, dark-safe accessibility colors, one-column suggestion chips at accessibility sizes, map badge labels, collapsed settings log, explicit search prompt colors.
- **Accessibility audit**: XCUITest `performAccessibilityAudit()` on main screens ([#247](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/247)); real fixes for palette contrast, Dynamic Type clipping and wrapping ([#261](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/261), [#266](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/266)); narrow documented exclusions and triage closed ([#267](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/267)); recipes, tour and dialog states added ([#271](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/271)).
- **Tokens**: `IndooroTokens.swift` generated from `design-tokens/tokens.json` ([#253](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/253)), integrated for all exact matches ([#269](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/269)). Same-simulator parity `8bab3863` vs `9af1309e`: 24 pairs pixel identical ([#275](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/275)).

## Admin UI

Evidence: `docs/archive/polish/admin-pages/` (before/after, empty and error shots at 1280/1440), `docs/archive/polish/admin-editor/`, `docs/archive/polish/admin-responsive/` (390/768/1280, regenerate with `shots.mjs`).

- **Pages and tables** ([#232](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/232), [#236](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/236)): store create lands on store detail; shared `DataTable`; unified buttons and German copy; codes and ids stay on one line.
- **Layout editor** ([#234](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/234)): fills the viewport, canvas and panels scroll internally; `contain: size` on the canvas fixes the flaky 768 px capture ([#257](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/257)).
- **Responsive** ([#238](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/238), [#240](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/240)): 390/768 px layouts, menu instead of sidebar, single h1, compact beacon actions; on phones (viewport <= 900 px and container <= 600 px) every table becomes stacked cards with all columns, no sideways scroll.
- **States** ([#258](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/258)): reserved-space loading with reduced-motion-aware spinner; shared German error copy for network, 403, 404, expired session and server failure; empty states with actions (e.g. "Ersten Beacon anlegen"); retry refetches reads only.
- **Performance** ([#259](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/259)): routes lazy-loaded, initial gzip JS -27 %, bundle budget gate.
- **Dark mode** ([#260](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/260), [#263](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/263)): compact icon switch "Darstellung" (Hell/Dunkel/System) in the header; the former dropdown was replaced because it looked like a form field.
- **Gates**: 42 visual baselines ([#252](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/252)), WCAG axe gate with editor contrast fixes ([#254](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/254)), browser suite and CI jobs ([#237](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/237), [#239](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/239), [#242](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/242)).

## Customer web and landing

Evidence: `docs/archive/polish/customer-web/` (`before-*` / `after-*` at mobile, tablet, desktop: finder empty, list, results, no result).

- [#230](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/230): landing umlauts, focus ring, mobile spacing, reduced motion; customer map viewBox margin (labels not clipped), header alignment, "Eingang" label fit, empty status hidden; no horizontal overflow at 375/768/1440.
- [#249](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/249): visual regression and axe gates (light and dark, 390/768/1440).
- [#255](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/255), [#269](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/269): shared generated tokens (`--ind-*`); dark mode via `[data-theme=dark]` and `prefers-color-scheme`.

## Pilot showcase

Evidence: `docs/archive/polish/showcase/` (`before/`, `after/`, 8 sections at 375/768/1440).

- [#233](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/233): hero headline descender no longer clipped; hero buttons; one gutter, eyebrow style, heading size and spacing; German copy (step count "vier"); demo panel truncation; operator demo CSV columns at phone width; floating tour button no longer covers the footer; deep links land correctly; SVG attribute errors fixed.
- [#243](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/243): functional specs run with reduced motion; tour spotlight NaN rect fixed.
- [#248](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/248), [#251](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/251): 108 visual baselines, WCAG gate with fixes.
- [#258](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/258): failed lazy 3D import shows a safe error with reload retry.
- [#260](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/260): dark mode (the site previously had no theme).

## Legacy web and Android docs

- [#229](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/229): `app/**` is not deployed (checked Quarkus resources, `application.properties`, k8s, Pages, workflows); marked legacy in `app/README.md`; no GUI polish or screenshots. Evidence: `docs/archive/polish/legacy-web/README.md`. The static admin in `META-INF/resources/admin` tolerates 201/204 + `Location` ([#230](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/230)).
- Backend contract behind the UI work ([#231](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/231), [#262](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/262)): create POSTs answer `201` + `Location`; shared v1 contract.

## Cross-cutting

- **Design tokens** ([#255](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/255), [#253](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/253), [#269](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/269), [#270](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/270)): `design-tokens/tokens.json` (DTCG) generates CSS vars `--ind-*`, TS and `IndooroTokens.swift`; `--check` in the contract job catches stale output; light output byte-identical to before dark mode.
- **Dark mode on web** ([#260](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/260), [#263](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/263)): admin, showcase, customer. Only the admin has a switch (icons Hell/Dunkel/System); showcase and customer web follow the OS appearance, the showcase selector was removed.
- **Visual baselines** ([#248](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/248), [#249](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/249), [#252](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/252), [#257](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/257)): Linux-only, generated by `visual-baselines.yaml` / `scripts/visual-baselines.sh`; see `docs/guides/visual-baselines.md`. Never refresh to hide an unintended change.
- **Axe gates** ([#249](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/249), [#251](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/251), [#254](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/254), [#268](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/268)): axe-core wcag2a/aa and wcag21a/aa, serious and critical fail, light and dark, 768 px included, full reports kept as CI artifacts.
- **iOS accessibility audit** ([#247](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/247) and triage PRs): `ios-a11y-audit.yaml`, nightly 02:30 UTC plus manual (`gh workflow run ios-a11y-audit.yaml -f ref=<branch>`), not a PR gate; xcresult artifact `ios-a11y-audit`.
- **Bundle budgets** ([#259](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/259)): `check-bundle-budget.mjs`, +10 % headroom.
- **CI**: path filters, per-PR concurrency, draft skip ([#246](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/246)); Maven Central retry ([#241](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/241)); browser jobs `admin-ui-browser`, `pilot-showcase-browser` on `ubuntu-24.04` ([#239](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/239)).
- **Docs and OpenSpec**: [#228](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/228) and [#244](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/244) (`polish-platform-consistency`), [#250](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/250), [#256](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/256), [#265](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/265), [#276](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/276) (`add-ui-quality-gates`), [#272](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/272) (`extend-ios-ui-verification`). Reference: [`docs/guides/ui-quality-gates.md`](../../guides/ui-quality-gates.md).

## Still open / known limits

- iOS map overlay text stays capped at `.xxxLarge` on purpose; the audit reports partial Dynamic Type support (accepted, [#267](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/267)).
- The shipped app still forces light appearance; dark is audited through the UI-test fixture only.
- The iOS accessibility audit (nightly/manual) is not green yet. PR [#282](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/282) fixed the settings `Fertig` contrast (local toolbar tint), isolated the settings sheet for VoiceOver, made the product-search Dynamic Type evidence pass and raised the audit job timeout to 90 minutes. Still red (audit run 47481157228): nil-element contrast findings on the planning screen (light, dark, empty) and light settings, caused by list text under the floating tab bar, and recipe metadata ending below the tab-bar boundary in `testZDynamicTypeClippingEvidence`. An opaque tab-bar appearance did not help and was not merged. No exclusions were added; `extend-ios-ui-verification` tasks 1.3/1.4 stay open, so the change is not archived yet.
- Two #273 layout changes were reverted because they broke PR UI tests: the planning search in a top inset (with 80 pt bottom padding and folded categories) and the app-wide accent tint.
- AR route view and the camera QR scanner need a real device.
- The "Bluetooth ist aus" banner variant is verified by code review only (Bluetooth cannot be toggled in the simulator).
- Physical-device and VoiceOver gesture verification are pending; system share sheet and file picker are not captured.
- Simulator: Xcode 26.3 cannot drive iOS 18.6 for UI tests; captures use `Indooro-Parity` (iPhone 17, iOS 26.3.1). Screenshots in `docs/archive/polish/ios/` come from iOS 18.6; tour and large-text map shots there predate the map follow-up.
- Admin axe filters before asserting and does not attach full JSON; the showcase `a11y` project must be run explicitly (see `docs/guides/ui-quality-gates.md`).
- Admin phone cards were not checked with a screen reader.
- The 201 + `Location` contract was not yet deployed to LeoCloud at hand-off time (clients are tolerant).
- Captures are single viewports; content below the fold at AXXXL was not scrolled through.
