# Impeccable report: before and after the admin density change

Tool: `impeccable@4.13.16`, `detect`. Before = commit `40bc2b0a`, after = commit `4b1bac56` (integration tip of the change), after plus fix = this branch (`d536627c`). Run on 2026-12-18 against the local stack, store `DEMO-DICHT`, 1440 x 900.

## What Impeccable checks

`detect` has 63 rules (`impeccable detect --list-rules --json`): 31 in the category `slop` (tells of generated UI: decoration, copy and layout habits) and 32 in the category `quality` (measured defects). It prints findings, never a score or percentage. Each finding has a rule id, severity (`warning`, `advisory`, `error`), a selector and a snippet. Exit code 2 means "primary findings"; `advisory` findings never change the exit code. A project can add `DESIGN.md` rules (`design-system-*`); this repository has one, and the scans were run once from `/tmp` and once from the repository root. The result was identical, so no design-system finding exists.

Two engines sit behind the same rule list:

- **Static** (`detect <dir>`): regex over `.tsx`/`.css`. It sees only what is written literally in source. On `admin-ui/src` it reported 0 findings for before and after. This is not evidence of a clean UI: the interesting rules need computed styles.
- **Rendered** (`detect --cdp <port>` against a Chromium that has the page open): evaluates the real DOM and computed styles. This is what this report uses.

**Slop rules** (id: what it flags): `side-tab` (coloured bar on one side of a rounded box), `border-accent-on-rounded`, `overused-font`, `flat-type-hierarchy`, `gradient-text`, `ai-color-palette`, `cream-palette`, `nested-cards`, `monotonous-spacing`, `bounce-easing`, `pulsing-dot`, `blinking-cursor`, `shape-assembled-illustration`, `dark-glow`, `radial-halo`, `radial-spotlight-glow`, `marquee`, `icon-tile-stack`, `italic-serif-display`, `hero-eyebrow-chip`, `kicker-above-heading`, `numbered-section-labels`, `em-dash-overuse`, `marketing-buzzword`, `aphoristic-cadence`, `oversized-h1`, `extreme-negative-tracking`, `gpt-thin-border-wide-shadow`, `repeating-stripes-gradient`, `codex-grid-background`, `theater-slop-phrase`.

**Quality rules**: `organic-clip-path`, `buried-raster`, `hard-offset-shadow`, `broken-image`, `script-error`, `content-hidden-at-rest`, `edge-flush-cards`, `text-occlusion`, `first-viewport-column-overflow`, `hover-layout-shift`, `gray-on-color`, `low-contrast`, `line-length`, `cramped-padding`, `body-text-viewport-edge`, `tight-leading`, `skipped-heading`, `heading-rhythm`, `justified-text`, `straggler`, `unbalanced-heading`, `tiny-text`, `undersized-ui-text`, `all-caps-body`, `wide-tracking`, `text-overflow`, `repeated-container-text`, `clipped-overflow-container`, `design-system-font`, `design-system-color`, `design-system-radius`, `design-system-font-size`.

## Method

1. `git archive` of `admin-ui`, `design-tokens` and the two readiness JSON files the editor imports, for each commit, into `/private/tmp/imp/admin-<commit>`; `npm ci`; `vite` with `scripts/dev/admin-density.vite.config.mjs` (before on port 5181, after on 5182; the API proxies to the running backend).
2. Chrome (Playwright, `--remote-debugging-port=9333`), login as `indooro-admin` like `scripts/dev/measure_admin_density.py`, `color_scheme` light and dark, 1440 x 900.
3. Per page: open it, wait for network idle, run `impeccable detect --json --cdp 9333 --target localhost:<port>`. Telemetry question not answered (stays unset, nothing sent). `impeccable install` not run.
4. Pages: stores list, store detail, readiness, products (store `DEMO-DICHT`), beacons, dashboard, layout editor. 7 pages x 2 themes x 3 builds = 42 scans.

The URL mode (`detect <url>`) opens its own browser without the admin session and would only see the Keycloak login page, so the dark-theme URL scan was done through the CDP mode with the dark colour scheme on every page (not only store detail and products).

Caveats: the scan sees the loaded state only (no hover, no open menus or dialogs). The dev server (Vite) is not the production bundle; CSS is the same. Data comes from the shared stack (4 stores, 29 beacons).

Raw output (outside git): `/private/tmp/imp/out/` (before and after, `<build>-<theme>-<page>.json`), `/private/tmp/imp/out-fixed/` (after plus fix), `/private/tmp/imp/out-ds/` (run from the repo root), rules `/private/tmp/imp/rules.json`, screenshots `/private/tmp/imp/shots/` and `/private/tmp/imp/shots-fixed/`, evidence scripts and JSON `/private/tmp/imp/*.py`, `ev-before.json`, `ev-after.json`.

## Findings per rule and page

Each cell is `before / after / after plus fix`. Light theme first.

| rule | stores | detail | readiness | products | beacons | dashboard | editor | total |
|---|---|---|---|---|---|---|---|---|
| `kicker-above-heading` | 1/0/0 | 1/0/0 | 1/0/0 | 1/0/0 | 1/0/0 | 1/0/0 | - | 6/0/0 |
| `skipped-heading` | 1/0/0 | 1/0/0 | 1/0/0 | 1/0/0 | 1/0/0 | 1/0/0 | - | 6/0/0 |
| `line-length` | - | - | - | 1/0/0 | - | - | - | 1/0/0 |
| `tiny-text` | - | - | - | - | - | - | 2/2/0 | 2/2/0 |
| `straggler` | - | - | 0/1/0 | - | - | - | 0/1/0 | 0/2/0 |
| `side-tab` | 1/1/1 | 1/1/1 | 1/1/1 | 1/1/1 | 1/1/1 | 1/1/1 | 1/1/1 | 7/7/7 |
| `radial-spotlight-glow` | 1/1/1 | 0/1/1 | - | 1/1/1 | 1/1/1 | - | - | 3/4/4 |
| `first-viewport-column-overflow` | - | 0/1/1 | - | - | - | - | - | 0/1/1 |
| **all rules** | 4/2/2 | 3/3/3 | 3/2/1 | 5/2/2 | 4/2/2 | 3/1/1 | 3/4/1 | **25/16/12** |

Dark theme (same pages): totals 26 / 17 / 8. Differences to light: `radial-spotlight-glow` is not reported (the shadow colour is invisible on the dark surface) and `low-contrast` appears.

| rule (dark) | stores | products | beacons | editor | total |
|---|---|---|---|---|---|
| `low-contrast` (placeholder) | 1/1/0 | 1/1/0 | 1/1/0 | 1/2/0 | 4/5/0 |

`kicker-above-heading`, `skipped-heading`, `line-length`, `side-tab`, `tiny-text`, `straggler`, `first-viewport-column-overflow` are the same as in light.

Notes on the before editor (all builds): the first run reported `script-error` and a Vite error overlay because my archive lacked `backend/.../readiness/*.json`, which `admin-ui/src/editor/reachability.ts` imports. That was a harness error, fixed and re-run; the numbers above come from the working run.

## Notable findings

**Gone with the density change (13 findings per theme)**
- `kicker-above-heading` x6: the eyebrow line ("Katalog" above "Produkte") was removed from every page header (critique #9).
- `skipped-heading` x6: sections were `h3` directly under `h1`; they are `h2` now (critique #14).
- `line-length` x1: the 148-character CSV rule text on products is no longer on the page by default (CSV panel opens on request).
- Dark `low-contrast` on the beacons and products search went from 2.4:1 to 3.4:1 (the field sat on a `#3b3b3b` background before, `#15252f` now); still below 4.5, fixed below.

**New or unchanged after the change, real, fixed in this PR (commit `d536627c`)**
- `low-contrast`, 3.4:1 (needs 4.5:1): the placeholder of every text input in the dark theme (search on stores, products, beacons, release note and number fields in the editor). Cause: no `::placeholder` rule, so the browser default `#757575` was used on the dark surface `#15252f`. Fix in `admin-ui/src/style.css`: `input::placeholder, textarea::placeholder { color: var(--text-muted); opacity: 1; }` (`--text-muted` is `#506779` on white and `#b4c8d1` on `#15252f`, both above 4.5:1). Test: `admin-ui/tests/browser/accessibility.spec.ts`, "input placeholders meet WCAG AA text contrast in the light|dark theme"; without the fix the dark test fails with 3.41, with the fix both pass. Visual baselines: all 51 visual tests still pass on macOS against a locally regenerated baseline of the unchanged CSS (CI compares against the Linux baselines).
- `tiny-text` x2 (11px): the status line in the editor canvas footer (`.editor-fit .le-canvas-footer`). Raised to the existing 12px token in `admin-ui/src/editor/LayoutEditor.css`. The footer keeps its fixed 46px height (two lines of 12px fit).
- `straggler` x2 (advisory): one orphan word on the last line of the readiness fact "darunter" and of the editor hint "abgelesen).". `text-wrap: pretty` on `dd` and `.le-hint`.

**Remaining after the fix**
| finding | where | verdict |
|---|---|---|
| `side-tab` (warning) | every page, `#admin-navigation a[aria-current="page"]` | Intentional, not a defect. The 3px `inset` bar marks the current page in the sidebar (`style.css`, `.sidebar a[aria-current="page"]`). Impeccable asks for "a full border, a tint or an icon instead", and the item already has the tint; the bar is the second, non-colour-only cue for the current page. Kept. If the product owner wants zero findings, drop the `box-shadow: inset 3px 0` and rely on tint plus weight; it would change all visual baselines. |
| `radial-spotlight-glow` (warning) | light theme, `div.table-scroll` on stores, store detail, products, beacons | False positive. It is the horizontal scroll-shadow of `.table-scroll` (`radial-gradient(farthest-side at left, #102a3b40, transparent)`, 0.9rem wide, `background-attachment: scroll`), visible only at a cut edge. It is not a glow behind a hero; the detector sizes the gradient against the whole table surface. It also appears in `before`. |
| `first-viewport-column-overflow` (warning) | store detail, `div.page-split` | Real but accepted. The main column (set-up, 15 beacons, layout versions, history) is 163% of the viewport, the side column 63%. This is data dependent (15 beacons in `DEMO-DICHT`) and a consequence of design D4 (steps, beacons and history in the main column). The page is 1624 px high instead of 14422 px; the fold now falls inside the beacon table, with the header actions, set-up and "Kundenansicht" visible in the first view. Not cheap to change without reshuffling the layout; left open. |

## The 20 critique findings of PR #633, state in the after build

"Checked" = measured or read in the running after build (`ev-before.json`, `ev-after.json`, screenshots in `/private/tmp/imp/shots/`).

| # | Finding | State after | Evidence |
|---|---|---|---|
| 1 | Store detail 14422 px, history unbounded | fixed | 1624 px; five newest history entries and a link to the full log; set-up steps collapsed ("Erledigte Schritte (6)") |
| 2 | Readiness: first finding at y=908 | fixed | first finding at y=169 (all 7 visible) |
| 3 | Products: first row at y=886, CSV panel open by default | fixed | first row y=309; CSV panel closed (opens on "CSV-Import") |
| 4 | Product rows about 94px, 3 stacked buttons, price wraps | fixed | row height 137 to 61 px on this seed; "Bearbeiten" plus a "..." menu with "Verfügbarkeit" and "Löschen"; price cell `white-space: nowrap` (2 lines before, 1 line after, also at 1100 px) |
| 5 | Focus ring 1.64:1 (`--focus-on-dark` on light surfaces) | fixed | keyboard focus on a filter input: outline `#ffbf47` (amber on white) before, `#005f73` after; dark theme `#94dce9`; buttons also use the theme tokens |
| 6 | store-viewer sees write controls on Beacons and Products | fixed | viewer login (`indooro-viewer`): Beacons shows only the copy-id buttons, Products only "Suchen"; before: "0 zuweisen", checkboxes, "Bearbeiten", "Löschen", "Produkt anlegen", "CSV", "Belegplan (PDF)", file input |
| 7 | Stores: text links as actions, wrapping "Anwenden" | fixed | row = "Details" plus "..." menu (3 text links before); "Anwenden" on one line |
| 8 | Beacons: bulk bar with 0 selected, first row y=528, rows 72px | fixed | no bar with 0 selected (it appears with 1 selected, "1 zuweisen" and "Auswahl aufheben"); first row y=269; rows 71 to 53 px. The checkbox alignment (offset) was not separately measurable; in the screenshot it is centred |
| 9 | Eyebrow plus restating sentence, card around filter, table and sections | fixed | `.eyebrow` count 1 to 0 on every page; stores and beacons show filter and table without a surrounding card |
| 10 | Editor: header stack, store name twice, "Veröffentlichen" wraps | fixed | one header row (101 to 49 px), release note moved into it; name 3 to 2 text occurrences in `main` (header and inspector); the button is one line in both builds on this data (36 to 32 px); canvas 356464 to 486434 px2 |
| 11 | Dashboard: quick links repeat sidebar, 4 metric cards, "1 Stores" | fixed | 11 links to 4 contextual ones, counts are a compact "In Ihrem Zugriff" list, text reads "1 Store ohne aktives Layout" |
| 12 | `.audit-page .field-error` uses undefined `--danger` | fixed | `style.css` now `color: var(--danger-text)`; no error state was rendered during the scan, checked in the CSS |
| 13 | `.content` capped at 1280 px, 430 px unused at 1920 | fixed (partly) | main width at 1920 x 1080: 1280 to 1440 px; 240 px still unused, accepted as the wider cap |
| 14 | Sections are `h3` under `h1` | fixed | headings are `h2`; `skipped-heading` 6 to 0 |
| 15 | "Für Kunden freigeben" primary and enabled with 6 blockers | rejected, unchanged | still enabled (`button primary`, not disabled); the readiness step now stands directly above it. Disabling changes a business rule |
| 16 | 12 flat sidebar entries, 72px masthead | rejected | still 12 entries; masthead is 52 px now (shell was touched by the change), navigation structure not |
| 17 | `window.confirm` for destructive actions | rejected, still open | still used in 13 source files; a dialog component is out of scope |
| 18 | "du"/"Sie" mixed, raw codes in findings, "63.3 %" vs "63,3 %" | rejected, still open | readiness page still shows both "63.3 %" and "63,3 %"; copy and backend messages were not touched. The du/Sie and raw-code parts were not re-audited |
| 19 | Editor canvas stays white in dark theme | rejected, unchanged | the editor panels and canvas surround are dark; the plan sheet inside the canvas is still white (screenshot `/private/tmp/imp/shots/after-dark-editor.png`) |
| 20 | Reduced-motion rule kills all transitions globally | rejected, unchanged | the `*` rule is still in `style.css` (`prefers-reduced-motion`) |

Summary: 14 fixed (one of them partly), 6 rejected with the stated reason and unchanged. None is "still open" in the sense of an unaddressed, unrejected finding; #17 and #18 stay on the known-issue list as before.

## What this means

- The density change removed 13 of 25 findings (light), added 4 (two stragglers, the scroll-shadow false positive on store detail, the column overflow on store detail) and left 8 unchanged: 25 to 16, and 12 after the fix here. It was not aimed at the tool; the main gain is in measured layout (height, first row, rows in view, see `RESULT.md`), which Impeccable does not rate.
- The scan found one real defect class the density change did not touch (placeholder contrast in the dark theme, three further small ones in the editor). They are fixed here; the three remaining finding types are an intentional active-nav marker, a detector false positive and a data-dependent column imbalance.
- Do not use "0 findings" as a quality claim: the static scan reports 0 for both builds, the rendered scan reports 25 and 16.

## Round 2 (2026-12-18)

Branch `admin/clarify-polish`: the Impeccable commands `clarify` and `polish` applied to the whole admin UI (refinement, not redesign: identity, tokens, features and business logic unchanged). Same tool and harness as above (`impeccable@4.13.16`, `detect --cdp`, 1440 x 900, store `DEMO-DICHT`, Vite dev server of this branch against the local backend). Three builds: **before** = `40bc2b0a` (before the density change), **round 1** = the integration tip with the density change, fix commit and the follow-ups (confirm dialog, grouped sidebar, dark editor canvas, reduced motion), **round 2** = this branch. Ten pages, light and dark.

### Rendered detect scan, findings per page (before / round 1 / round 2)

| page | light | dark |
|---|---|---|
| stores | 4 / 2 / **0** | 4 / 1 / **0** |
| store detail | 3 / 3 / **0** | 3 / 2 / **0** |
| readiness | 3 / 1 / **0** | 3 / 1 / **0** |
| products | 5 / 2 / **0** | 5 / 1 / **0** |
| beacons | 4 / 2 / **0** | 4 / 1 / **0** |
| dashboard | 3 / 1 / **0** | 3 / 1 / **0** |
| editor | 3 / 1 / **0** | 4 / 1 / **0** |
| categories | 4 / 5 / **0** | 5 / 4 / **0** |
| recipes | 4 / 4 / **0** | 4 / 3 / **0** |
| audit | 4 / 4 / **0** | 4 / 3 / **0** |
| **total** | 37 / 25 / **0** | 39 / 18 / **0** |

For the seven pages of the first report the round-1 column is the "after plus fix" column above (12 light, 8 dark); categories, recipes and audit were not in the first report and were scanned for this round (before = `40bc2b0a`, round 1 = integration tip). Everything the first report kept as remaining is gone: `side-tab` (the sidebar marks the current page by tint, weight, ring and dot, no stripe), `radial-spotlight-glow` (the table scroll shadow is a linear gradient now), `first-viewport-column-overflow` on store detail (balanced columns). The categories, recipes and audit findings of round 1 were the same classes as before (eyebrow, skipped heading, side tab, line length). There is no remaining finding to argue as a false positive. As in the first report, 0 findings is a statement about this rule list, not a quality claim; the scores below carry the judgement. Raw output: `/private/tmp/imp/round2/out-r2b/` (round 2), `/private/tmp/imp/round2/out-before/` and `out-r1/` (categories, recipes, audit), screenshots `/private/tmp/imp/shots-final/` (`after-light-<page>.png` for all ten pages, `after-dark-<page>.png` for the same, plus `-full`).

### Critique (10 Nielsen heuristics, 0 to 4)

Method: `reference/critique.md` and `critique-rubric.md`, applied to the screenshots (`/private/tmp/imp/shots/before-*.png` for before, `/private/tmp/imp/shots/after-*.png` for round 1, `/private/tmp/imp/shots-final/after-*.png` for round 2) and to the running pages. The scores are a judgement, not a measurement.

| # | heuristic | before | round 1 | round 2 | what moved in round 2 |
|---|---|---|---|---|---|
| 1 | visibility of system status | 2 | 3 | 3 | counts in the header meta, numbers right-aligned with tabular figures, loading and empty states say what is missing |
| 2 | match with the real world | 2 | 2 | 3 | one word Store, "Auffindbarkeit" instead of "Routing-Status", German label for every readiness code, "63,3 %" everywhere |
| 3 | user control and freedom | 2 | 3 | 3 | unchanged since the confirm dialog (focus on "Abbrechen", consequences in the body) |
| 4 | consistency and standards | 1 | 2 | 3 | all pages on `PageHeader`, `FilterBar`, `RowActions`, `DataTable`, h2 sections; one polite voice; one number formatter |
| 5 | error prevention | 2 | 3 | 3 | validation texts name the rule and an example ("zum Beispiel 2,49") |
| 6 | recognition rather than recall | 2 | 3 | 3 | help sits next to its control; code shown as secondary text under its German label |
| 7 | flexibility and efficiency | 2 | 3 | 3 | no new shortcuts; filters apply live, primary action plus "..." menu in every row |
| 8 | aesthetic and minimalist design | 1 | 3 | 3 | polish: one base style for controls, hover and active for every button variant, alerts without side stripe |
| 9 | recognise, diagnose, recover from errors | 2 | 2 | 3 | every error says what failed and what to do ("Bitte versuchen Sie es in einigen Minuten erneut") |
| 10 | help and documentation | 2 | 2 | 3 | the setup guide link, help texts rewritten as one sentence about the control |
| | **total** | **17 / 40 (Poor)** | **26 / 40 (Acceptable)** | **30 / 40 (Good)** | |

Why not higher: the layout editor and the legacy editor keep their own chrome (`le-*`), so consistency stays at 3; there is no saved-filter or keyboard-shortcut layer (flexibility 3); dashboard and editor remain dense for first-time users (minimalism 3); some text comes from the backend and the database (see "Remaining").

Cognitive load (checklist of 8): before 4 failures (eyebrow plus sentence, open CSV panel, three stacked buttons per row, 12 flat navigation entries), round 1 2, round 2 1 (the store detail main column still holds setup, beacons, versions and history). Personas: the pilot-store operator reaches "release" from the store page in two clicks; a viewer sees no write control; a first-time admin gets the German label before the code and a next step in each empty state.

Findings of this critique (P0 to P3), none open at P0 or P1:

| id | sev | finding | state |
|---|---|---|---|
| F1 | P2 | the store change history showed raw `PRODUCT · UPSERT` | fixed (German entity and action labels) |
| F2 | P2 | editor said "Filialname", "Filiallayout" | fixed ("Store-Name", "Store-Layout") |
| F3 | P2 | numeric columns left-aligned, prices and counts did not line up | fixed (`cell-num`, tabular figures) |
| F4 | P2 | readiness showed backend codes as the only text | fixed (label first, code secondary, fallback for unknown codes) |
| F5 | P3 | "Verfügbarkeit" column and hints worded differently on products and store pages | fixed (one word) |
| F6 | P3 | audit entries written by the backend still say "Filiale", "Markt", ASCII transliterations | open, backend and stored data (see "Remaining") |
| F7 | P3 | layout editor chrome differs from the list pages | accepted (separate tool surface, own design in `DESIGN.md`) |

### Audit (5 dimensions, 0 to 4)

Method: `reference/audit.md`; evidence from the rendered scan, `axe` (WCAG 2.1 AA, project `a11y`), the bundle gate and the screenshots at 1440 and 390 px.

| dimension | before | round 1 | round 2 | evidence for round 2 |
|---|---|---|---|---|
| accessibility | 2 | 3 | 4 | axe wcag2a/2aa/21a/21aa: 0 violations on 17 pages x light/dark x 1440/768/390 plus open dialogs and menus, `a11y-known.json` stays `[]`; focus ring tokens, placeholder contrast 4.5:1, labels keep accessible names |
| performance | 3 | 3 | 3 | initial JS 80.5 kB gzip (gate 100 kB), `totalJS` 273.8 kB (gate 275 kB), all route budgets unchanged and met; not 4 because the page building blocks now sit in the initial chunk (+1.5 kB gzip) |
| theming | 2 | 3 | 4 | tokens only, no new colour or font, base control style and button states for both themes, every page scanned and read in light and dark |
| responsive | 2 | 3 | 3 | no horizontal overflow at 390 px (stores, audit checked), tables become cards; not re-read page by page at 768 px |
| anti-patterns | 1 | 3 | 4 | detect: 0 findings on 10 pages x 2 themes (was 37 and 39 findings before) |
| **total** | **10 / 20 (Acceptable)** | **15 / 20 (Good)** | **18 / 20 (Excellent)** | |

### State of the 20 critique findings of PR #633 after round 2

| # | state | note |
|---|---|---|
| 1 to 14 | fixed | as in the table above; round 2 added right-aligned numeric columns (#4, #8), one header, filter and row-action pattern on the pages that still had their own (#7, #9), "Store-Name" in the editor (#10), h2 sections everywhere (#14) |
| 15 | accepted | "Für Kunden freigeben" stays possible with blockers by design (business rule); the store page shows it as a warning button that names the blockers |
| 16 | fixed (integration) | three labelled sidebar groups (Betrieb, Katalog, Verwaltung), masthead 52 px |
| 17 | fixed (integration) | `confirmDialog`; no `window.confirm` left in `admin-ui/src` |
| 18 | fixed (round 2) | one form of address (Sie), German number format through `admin-ui/src/format.ts`, German label for every readiness code with the code as secondary text, unit test that fails when the backend emits a code without a label |
| 19 | fixed (integration) | dark editor canvas, visible in `after-dark-editor.png` |
| 20 | fixed (integration) | the reduced-motion rule keeps opacity and colour transitions only |

### Remaining, with reason

| item | reason |
|---|---|
| backend finding messages in Java use ASCII transliterations ("wuerde"), "Filiale", "Markt" and `layoutCode`; the UI localises decimals only | backend text, out of scope for a UI change; listed in `docs/agents/KNOWN-ISSUES.md` terms as follow-up |
| stored audit summaries and demo data ("Filiale für Kunden freigegeben", "Demo Markt Dicht", "Oesterreich") | database content, shown as stored |
| editor chrome (`le-*`) uses its own idiom | separate tool surface; the editor has 0 detect findings and the dark canvas |
| flaky `editor-route-preview.spec.ts:75` under parallel load (passes alone, 3 of 3) | select type-ahead timing in headless Chromium, unrelated to this change |
| Linux visual baselines are stale | regenerated by the orchestrator, as agreed |
| no real-device or screen-reader pass | not available here; axe only |
