## 1. Package A — Visual regression


- [x] 1.1 A1 admin-ui visual: Record dashboard, management list, form/dialog and editor capture states; add deterministic role/scope fixtures and readiness/font checks to the existing browser suite.

- [x] 1.2 A1 admin-ui visual: Add `toHaveScreenshot` projects at 390, 768 and 1440 px with fixed heights, reduced motion, disabled animations, targeted volatile masks and `maxDiffPixelRatio` <= 0.01.

- [x] 1.3 A2 pilot-showcase visual: Add initial view, representative tab and tour screenshots at all three widths with fixed data, readiness checks and the same motion, masking and threshold policy.

- [x] 1.4 A3 customer web visual: Add a local static-assets suite covering landing plus `/customer/` store selection, results and map/list at all three widths, using fixed public API fixtures and the same screenshot policy.

- [x] 1.5 A1–A3 CI: Extend the browser jobs on `ubuntu-24.04`, preserving existing checks and adding customer/landing coverage, matching browser/font installation and expected/actual/diff report uploads on failure; include relevant source, fixture and workflow paths.

- [x] 1.6 A1–A3 baseline bootstrap: On the first implementation push run only the new visual tests with `--update-snapshots=missing`, upload each snapshot folder, download using `gh run download`, inspect and commit the Linux baselines without replacing them with Mac images.

- [x] 1.7 A1–A3 strict verification: Remove the bootstrap flag, push again and pass comparison at every width; temporarily prove an excessive unmasked difference and a missing baseline each fail CI, then remove those negative controls.

  Evidence (2026-11-28): Strict flags/scripts and committed Linux PNGs: PRs #252/#248/#249/#257/#263; latest green main run `46139991535`. Run `46178181678` on temporary commit `1f3b04ab` fails on the removed admin baseline and ~98% showcase landing difference at every width; `git revert` commit `d4c53c7d` restores all controls. Final net diff is docs-only, so post-revert CI skips web jobs; no new clean browser execution is claimed (orchestrator-approved). See `verification.md` and PR #265 for final check status.

- [x] 1.8 A1–A3 documentation: Record exact capture inventories, Linux artifact paths, bootstrap/download commands, strict local/CI commands and the reviewed intentional-update procedure.

  Evidence (2026-11-28): `docs/ui-quality-gates.md` records exact source inventories, widths/themes, artifact destinations, strict/bootstrap commands and the reviewed Linux update procedure; linked from `docs/visual-baselines.md` (baseline tooling PR #257).

## 2. Package B — Accessibility gates


- [x] 2.1 B1 admin axe: Install `@axe-core/playwright` with lockfile updates; scan dashboard, list, form/dialog and editor fixture states at all three widths with `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa`; fail on serious/critical impact and retain full diagnostics.

  Evidence (2026-11-28): PR #254 adds the pinned dependency/lockfile and WCAG-tagged admin scans in `admin-ui/tests/browser/a11y.spec.ts`; main still scans only 390/1440 px and filters before asserting without attaching full axe JSON. 768 px and full diagnostics remain missing.

  Completion evidence (2026-11-29, PR #268): `admin-ui/tests/browser/a11y.spec.ts` now scans all 16 route fixtures at 390×844, 768×1024 and 1440×900 in light/dark, including dashboard, populated lists, forms/dialogs and selected editor/coverage/mobile-layout states. Every scan attaches the unfiltered axe result as state-named JSON before the unchanged serious/critical assertion. Local `playwright test --project=a11y --workers=3`: 96 passed. Existing pinned dependency/lockfile and all four WCAG tags remain intact.

- [x] 2.2 B2 showcase axe: Add tagged scans for initial view, active content tabs and tour states at 390, 768 and 1440 px with the same severity policy and reports.

  Evidence (2026-11-28): PR #251: `pilot-showcase/tests/a11y/accessibility.spec.ts` has tagged scans/full JSON, sections/panels/tour, but only 390/1440 px. The required 768 px scan is absent.

  Completion evidence (2026-11-29, PR #268): showcase adds 768×1024 alongside 390×844 and 1440×900 in both themes. Initial sections, all three active content tabs, search/list/navigation states, both markets, operator stages, 3D and all 17 tour dialogs retain full axe JSON. Tour scans await the existing `data-busy=false` signal; operator scans await enabled buttons and settled opacity after check/fix actions. Local full axe project: 86 passed. No rule exclusions or product rendering changes.

- [x] 2.3 B3 customer web axe: Add anonymous tagged scans for landing, store selection, product results and map/list at all three widths with the same severity policy and reports.

- [x] 2.4 B1–B3 remediation: Fix reported serious/critical findings in each package while preserving German UI copy and existing auth boundaries; retain lower-impact findings in reports without blanket exclusions or disabled rules.

  Evidence (2026-11-28): Remediations merged in PRs #249/#254/#251 and theme coverage in #260; no disabled axe rules found. Admin still drops lower-impact diagnostics, so the full acceptance criterion is not met.

  Completion evidence (2026-11-29, PR #268): expanded clean local suites pass (admin 96, showcase 86). Transient contrast diagnostics were traced to scans during asynchronous tour setup and operator button enable transitions; explicit existing readiness signals resolve them without suppressions or product changes. Admin now retains all impacts, including incomplete results, passes and rule/node/help diagnostics. Customer CI job passes in run `46200441570`. German copy, auth boundaries, axe rules, severity policy and visual references/thresholds are unchanged.

- [x] 2.5 B1–B3 CI verification: Wire scans into pull-request jobs, preserve functional/visual checks, prove a temporary serious/critical fixture fails and a lower-impact finding remains reported, then remove negative controls and pass clean scans.

  Evidence (2026-11-28): `ci.yaml` runs admin functional+axe and customer axe. Showcase `test:e2e` explicitly selects desktop/mobile; its separate `a11y` project is not selected by that CI command. Admin full lower-impact reporting is also absent. Run `46178181678` proves critical customer button-name rejection; the extra moderate probe is incomplete/reported but its violation assertion fails, not a successful moderate-only passing proof. See `verification.md`; controls reverted by `d4c53c7d`. These results do not close the cross-package gaps.

  Completion evidence (2026-11-29, PR #268): `test:e2e` now selects showcase `a11y`; CI stores admin/showcase browser reports separately from visual output and uploads them on success as well as failure. Minimal scope exceptions are `pilot-showcase/package.json` and `.github/workflows/ci.yaml`; existing path filters already include both. After marking PR #268 ready, temporary commit `22083328` ran in [46200441570](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/actions/runs/46200441570): admin job `141151302778` fails only on serious `autocomplete-valid` at `#severity-serious` (378 other tests pass). The moderate-only test passes and its attached JSON contains exactly moderate `html-xml-lang-mismatch` on `html`. Downloaded `admin-ui-playwright` and inspected both full JSON attachments in `playwright-browser-report/index.html`. Controls removed with `git revert --no-commit 22083328` and commit `1452d26c`; clean local suites pass (96 admin, 86 showcase). The unfinished showcase job in the proof run was cancelled by the clean push, so it provides no clean showcase evidence. Final clean CI/strict visual results are tracked on [PR #268](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/268); no negative-control failure was retried as a flake. No baseline refresh was needed.

- [x] 2.6 B4 iOS audit: Extend `MCindooroAppUITests` with `performAccessibilityAudit` for Start, Planung, Rezepte, Einkaufen, Karte and representative search/tour/dialog states using `-uiTesting` fixtures without live network, BLE or permission prompts.

  Evidence (2026-11-28): Merged PR #247: `MCindooroAppUITests/AccessibilityAuditUITests.swift` and `UITestSupport.swift` audit Start, store map, product search (Planung), shopping list (Einkaufen), settings and onboarding using -uiTesting and a local mock. Rezepte and an active tour are not audited. The updated iOS spec names the implemented six states, but this task still explicitly requires recipes/tour coverage.

- [x] 2.7 B4 iOS audit: Run the audits in `.github/workflows/ios-a11y-audit.yaml` (nightly + `workflow_dispatch`) instead of PR CI (decision 2026-11-27: findings vary on iOS 26 and a macOS cycle takes ~35 min); upload `.xcresult` and a step summary; skip `AccessibilityAuditUITests` in `ios.yaml` swift-tests.

  Evidence (2026-11-28): Merged PR #247: `.github/workflows/ios-a11y-audit.yaml` schedules 02:30 UTC and accepts workflow_dispatch ref, runs only AccessibilityAuditUITests, uploads `ios-a11y-audit` xcresult/log and writes a summary. `.github/workflows/ios.yaml` skips that class while retaining other tests.

- [x] 2.8 B4 iOS remediation and verification: Fix audit findings without suppression (first round in PR #247: Dynamic Type caps, line limits, secondary-text contrast), triage the nightly audit reports and reach a passing audit run.

- [x] 2.9 B1–B4 documentation: Record covered states, commands, artifacts and automated coverage limits, retaining manual keyboard, VoiceOver and Dynamic Type verification guidance.

  Evidence (2026-11-28): `docs/ui-quality-gates.md` documents actual B1–B4 states, commands, reports and current coverage gaps; retains manual keyboard, VoiceOver and Dynamic Type verification guidance. Does not claim task 2.8 is complete.

## 3. Package C — Shared design tokens


- [x] 3.1 C1 token source + CSS generation: Inventory existing web/iOS color, typography, spacing and radius values and capture pre-migration appearance evidence; establish DTCG `design-tokens/tokens.json` with typed values, aliases and explicit platform/appearance semantics.

  Evidence (2026-11-29): `design-tokens/INVENTORY.md` now records the canonical iOS per-file color/font/spacing/radius expressions, native accent asset, scaled typography seeds and explicit fixed/system/dynamic light/dark semantics against pre-migration source `8bab3863`. The typed source is unchanged. Source appearance evidence is recorded; simulator image parity remains task 3.7.

- [x] 3.2 C1 token source + CSS generation: Implement deterministic CSS custom property generation with documented type/unit mappings, supported DTCG subset, generated-file headers and a regeneration command; reject invalid values, unsupported types, unresolved/cyclic aliases and output-name collisions without partial writes.

- [x] 3.3 C1 token source + CSS generation: Commit generated CSS, integrate it into admin-ui, pilot-showcase, customer and landing build/static serving, and replace corresponding shared values with generated properties while preserving responsive behavior and German copy.

  Evidence (2026-11-29): Landing and customer HTML load `/design-tokens/tokens.css`; exact palette/spacing/radius/font-size matches use generated properties while retaining local appearance rules. `web-quality/server.mjs` minimally allowlists that served file. All 24 local axe/keyboard tests pass. A temporary same-browser comparison covers seven states × three widths × two appearances: 31 PNGs are byte-identical; the other 11 differ by only 4–11 edge pixels (within the unchanged strict gate). Linux CI remains authoritative; no baseline is refreshed.

- [x] 3.4 C1 token source + CSS generation: Add temporary-output drift checking to CI, trigger affected web gates for token/generator changes and verify generation determinism, error handling, stale-output failure and all web builds.

- [x] 3.5 C2 iOS Swift generation: Generate typed Swift constants from the same source with explicit color/alpha, dimension, font and light/dark mappings; document and commit the generated output and include it in the canonical MCindooroApp target.

  Evidence (2026-11-29): `build-swift.mjs` generates CGFloat px/rem/font sizes, typed native font designs and trait-dependent light/dark colors with alias inheritance. The committed source remains in MCindooroApp. Ten Node generator tests pass, including deterministic output, font fallback, aliases, stale/missing Swift and failure before writes; shared `build.mjs --check` passes. Existing CSS outputs and token values are byte-identical.

- [x] 3.6 C2 iOS Swift generation: Migrate corresponding canonical views to generated constants and verify compilation, alias/error handling, deterministic output and stale-Swift failure in CI; trigger iOS build/audit checks for token/generator changes.

  Evidence (2026-11-29, verified by PR #269 `swift-tests` run `46200810399`): Remaining exact canonical spacing/radius/font-size and explicit black/white matches now use generated constants; semantic fonts, Dynamic Type scaling and unmatched native colors stay local. Added app tests cover appearance traits, rem and fonts. Existing contract/ios.yaml token filters and drift checks apply; audits intentionally remain nightly/on demand under the accepted spec. Local Xcode cannot build because iOS 26.2 is not installed; the PR #269 swift-tests job built and tested the app on CI.

- [x] 3.7 C1–C2 parity verification: Pass A/B gates against pre-migration web baselines and compare iOS before/after captures on the same simulator in light/dark and representative Dynamic Type settings; correct conversion drift without refreshing baselines to hide it.
  Evidence (2026-11-29): iOS 26.3.1 simulator `Indooro-Parity`, `8bab3863` vs `9af1309e`, six screens x light/dark x large/AXXXL = 24 pairs, all pixel identical (only the timestamped settings log differs; 0 px above it), no drift to fix; see `docs/polish/ios-tokens/README.md`. Web baselines untouched by #255/#269 (`web-quality/server.mjs` only); green gates in main run `46202512667`.

- [x] 3.8 C1–C2 documentation: Record exact output paths, shared regeneration/check commands, naming/conversion rules, consumer integration and normal build delivery/rollback steps; confirm no production infrastructure deployment is required.

  Evidence (2026-11-28): `docs/ui-quality-gates.md` lists all generated outputs, naming/unit/appearance rules and omissions, consumer integration, shared regeneration/check, normal build delivery/rollback and explicitly states no production infrastructure deployment is required; grounded in PRs #255/#253/#260.

## 4. Final verification and archive


- [x] 4.1 Verify every added requirement against implementation evidence, keep existing tests/security/CI gates intact, and run `npx -y @fission-ai/openspec@1.3.1 validate add-ui-quality-gates --strict` plus `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

  Evidence (2026-11-28): Requirement-by-requirement verification is in `verification.md`, including explicit unmet criteria. Both requested OpenSpec 1.3.1 strict validations pass (60/60 all items); generator --check and 8 generator tests pass. Existing gates/tests/security are preserved; controls are reverted before delivery. Verification does not imply every implementation task is complete.

- [x] 4.2 After A, B and C are implemented and verified, archive `add-ui-quality-gates` with OpenSpec so the reviewed deltas reach permanent specs, then validate the archived result. Do not archive this proposal-only PR. (Archived on 2026-11-29 after #253, #255, #269 and #275; parity evidence in docs/polish/ios-tokens.)

## Main verification — 2026-11-28

Reviewed `origin/main` at `31be5ae6` (PR #264), using implementation sources,
workflow commands and `gh pr view` metadata for PRs #246–#264 relevant to A/B/C.
PR #261 merged after this verification; its audit triage is recorded under task 2.8
below. See `verification.md` for requirement mapping and reproducible CI evidence.
A merged package alone does not close a task with unmet acceptance criteria.

Tasks 2.8 (separate iOS triage), 3.7 (same-simulator parity captures) and 4.2
(archive) remain unchecked by explicit scope. The change stays active.

### Task 2.8 audit triage (2026-11-28)

Baseline: Actions run `46135081559`, main `e1bc4125`, iPhone 17 Pro / iOS
26.5 (23F77). Downloaded `ios-a11y-audit` and extracted the xcresult summary,
activity details, complete issue descriptions and app/element screenshots with
`xcrun xcresulttool get test-results` / `export attachments`. The workflow step
summary reports six failed tests; the log and xcresult agree:

| Test / screen | Issue type | Element | Exact label | Disposition |
| --- | --- | --- | --- | --- |
| `testStartAccessibilityAudit` / Start | `textClipped` (131072) | StaticText | `Finde alles.\nSchnell und einfach.` | Give the multiline hero text its full intrinsic height. |
| `testOnboardingAccessibilityAudit` / introduction sheet | `textClipped` (131072) | StaticText | `Ortung ist freiwillig. Du kannst auch ohne Standort- oder Bluetooth-Zugriff einkaufen.` | Stack the icon above wrapping text at accessibility sizes to reclaim paragraph width. |
| `testProductSearchAccessibilityAudit` / Planung results | `contrast` (1) | StaticText | `Suchergebnisse` | Exact label/type exclusion in this test only: attached screenshot shows the scrolled header behind iOS 26 navigation-bar Liquid Glass blur. |
| `testSettingsAccessibilityAudit` / settings sheet | `dynamicType` (65536), partially unsupported | StaticText | `Diagnose` | Give settings section headers an explicit semantic headline style, wrapping and the existing secondary-text palette. |
| `testShoppingListAccessibilityAudit` / Einkaufen | `dynamicType` (65536), partially unsupported | StaticText | `Gang 2 – Molkereiprodukte` | Use a larger semantic subheadline style and intrinsic wrapping height for checklist location text. This is ordinary row text, not a map-canvas exception. |
| `testStoreMapAccessibilityAudit` / Karte | Audit execution error -56, timed out | None | None | No exclusion; must complete in a verification run. |

The baseline stops after its first finding in each test, so it does not establish
that these are the only issues. The follow-up handler collects all findings while
returning false for every real/unrecognized issue. The single-line product search
TextField and both map-overlay `...xxxLarge` caps remain intact. The stale
multiline-field comment is removed. Verification is pending; task 2.8 stays open.


Cycle 1: run `46136705451`, branch `beb0eca7`, failed. `xcresulttool`
attachments and complete issue descriptions were exported and reviewed. Unlike
the baseline, this cycle collects all findings. Onboarding failed during mock
setup (request timeout), so no onboarding accessibility conclusion is possible.
The map audit completed; its baseline timeout did not recur.

| Test | Issue type / description | Element | Exact label | Count |
| --- | --- | --- | --- | --- |
| `testProductSearchAccessibilityAudit` | Contrast failed (`1`) | None | `None` | 3 |
| `testSettingsAccessibilityAudit` | Contrast failed (`1`) | Button | `Fertig` | 1 |
| `testSettingsAccessibilityAudit` | Contrast failed (`1`) | None | `None` | 4 |
| `testSettingsAccessibilityAudit` | Contrast failed (`1`) | StaticText | `Diagnose` | 1 |
| `testSettingsAccessibilityAudit` | Potentially inaccessible text (`2`) | None | `None` | 1 |
| `testSettingsAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Diagnose` | 1 |
| `testSettingsAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | Button | `Fertig` | 1 |
| `testSettingsAccessibilityAudit` | Text clipped (`131072`) | None | `None` | 1 |
| `testSettingsAccessibilityAudit` | Text clipped (`131072`) | StaticText | `Diagnose` | 1 |
| `testSettingsAccessibilityAudit` | Text clipped (`131072`) | StaticText | `Ohne Ortung` | 1 |
| `testSettingsAccessibilityAudit` | Text clipped (`131072`) | Button | `Fertig` | 1 |
| `testShoppingListAccessibilityAudit` | Contrast nearly passed (`1`) | StaticText | `Auf deiner Liste` | 1 |
| `testShoppingListAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `€ 1,79` | 1 |
| `testShoppingListAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Auf deiner Liste` | 1 |
| `testShoppingListAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Bio-Vollmilch 1L` | 1 |
| `testShoppingListAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Gang 2 – Molkereiprodukte` | 1 |
| `testStartAccessibilityAudit` | Contrast failed (`1`) | StaticText | `Plane deinen Einkauf und finde im Markt schnell den richtigen Weg.` | 1 |
| `testStartAccessibilityAudit` | Contrast failed (`1`) | StaticText | `Erledigt` | 1 |
| `testStartAccessibilityAudit` | Contrast failed (`1`) | StaticText | `Route, Produktziel und Standort auf einen Blick.` | 1 |
| `testStartAccessibilityAudit` | Text clipped (`131072`) | StaticText | `Attributes: StaticText, 0x10ac29900, {{96.7, 134.7}, {208.7, 54.3}}, label: 'Finde alles.` | 1 |
| `testStartAccessibilityAudit` | Text clipped (`131072`) | StaticText | `Route, Produktziel und Standort auf einen Blick.` | 1 |
| `testStoreMapAccessibilityAudit` | Contrast failed (`1`) | Button | `QR-Code scannen` | 1 |
| `testStoreMapAccessibilityAudit` | Contrast failed (`1`) | Button | `Position setzen` | 1 |
| `testStoreMapAccessibilityAudit` | Contrast failed (`1`) | StaticText | `Ich bin hier` | 1 |
| `testStoreMapAccessibilityAudit` | Contrast failed (`1`) | StaticText | `QR-Code scannen` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are unsupported (`65536`) | StaticText | `Gang 3` | 2 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | Button | `QR-Code scannen` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Aktive Filiale • 01.10.2026, 08:00` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | TextField | `(empty label; placeholder/value: Produkt suchen)` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are unsupported (`65536`) | StaticText | `Gang 2` | 2 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `A12` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `A1` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Position ungenau` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are unsupported (`65536`) | StaticText | `Gang 1` | 2 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `QR-Code scannen` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `UI-Testmarkt` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | Button | `Position setzen` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are partially unsupported (`65536`) | StaticText | `Ich bin hier` | 1 |
| `testStoreMapAccessibilityAudit` | Dynamic Type font sizes are unsupported (`65536`) | StaticText | `Eingang` | 1 |
| `testStoreMapAccessibilityAudit` | Text clipped (`131072`) | StaticText | `Eingang` | 1 |

Cycle 2 remediation: darker existing secondary-text palette and a named dark
green text color for tinted map controls; intrinsic wrapping height for the
Start map description and checklist name; natural hero-heading wrapping;
explicit semantic checklist section header; full-height settings sheet to
provide space for larger content. Add default/XXL screenshot evidence before
considering any further Dynamic Type exclusions. Preserve both map-overlay caps.

Proven cycle 1 exclusions: only the observed nil-element screen/type pairs
(contrast in search; contrast, element detection and clipping in settings),
map-canvas labels A1, A12, Gang 1–3 and Eingang for Dynamic Type, rotated Eingang
for clipping, and native settings confirmation button Fertig for contrast,
Dynamic Type and clipping. Each match is limited by screen, issue type and exact
label/element kind, or explicitly missing element. Comments cite the source and
screenshot proof. The map-overlay Dynamic Type findings remain unsuppressed:
the intentional xxxLarge caps do restrict the larger accessibility categories.
PR checks, including `swift-tests` at `70931674`, and
`openspec validate add-ui-quality-gates --strict` pass. The audit run on the
branch head decides which findings remain for 2.8.

Cycle 3: run `46175851635`, branch `70931674`, failed. All contrast findings
are fixed or excluded. Remaining unexcluded findings per test: Onboarding 3x
text clipped; Product search 1x text clipped; Settings 1x text clipped;
Shopping list 4x partial Dynamic Type; Start 1x text clipped; Store map 8x
partial Dynamic Type (the intentional map-overlay `...xxxLarge` caps). The
onboarding test also used the invalid predicate key path `hittable`; it now
filters matches with `isHittable`. Task 2.8 stays open for the clipping and
Dynamic Type findings.

### Task 2.8 clipping follow-up (PR #266)

Downloaded run `46175851635` with `gh run download -n ios-a11y-audit`.
Exported `get test-results summary` and `export attachments` using
`xcrun xcresulttool`; reviewed the complete issue descriptions and element PNGs.
The clipping descriptions explicitly concern **larger Dynamic Type sizes**;
the baseline-size element crops contain the full text and do not alone establish
a false positive. No exclusions were added in the first follow-up cycle; cycle 5 below records
the later maximum-size evidence for exact false-positive exclusions.

| Test | Exact element label | Evidence / implementation |
| --- | --- | --- |
| Onboarding | `Suche unter „Planung“ nach einem Produkt und öffne die Karte.` | Element PNG `25C42C36-5930-4906-B55D-81B9C7449EE2.png`: complete two-line paragraph. Give the full row intrinsic height, retain unlimited wrapping and accessibility-size stacking. |
| Onboarding | `Ortung ist freiwillig. Du kannst auch ohne Standort- oder Bluetooth-Zugriff einkaufen.` | Element PNG `534289DD-D13A-4E01-9B8D-DF0DA44976CE.png`: same wrapping-row treatment. |
| Onboarding | `Die Markierung und die Ortsangabe zeigen dir das gesuchte Regal.` | Element PNG `069733C1-0C25-4E9C-B2A0-618D0BFA7910.png`: same wrapping-row treatment. |
| Product search | `Was möchtest du kaufen?` (value `Milch`) | Element PNG `8FE74C27-8528-4921-BEBF-E16A6D663F8C.png`: UITextField. Keep it single-line; explicitly use body font and intrinsic vertical sizing. |
| Settings | `Ohne Ortung` | Element PNG `AA03847F-384E-4F73-BB99-B86EC3A8BB1B.png`: native picker value. Use a navigation-link picker with intrinsically sized choices. |
| Start | `Route, Produktziel und Standort auf einen Blick.` | Element PNG `7FBADA90-4B3F-4579-BA97-2AF6FC0370F4.png`: complete two-line text. Stack the icon above text at accessibility sizes. |
| Shopping list | `Auf deiner Liste` | Element PNG `0EA49DB7-454D-4252-A92F-E0EB704D74BD.png`: move the semantic heading into section content to avoid the system section-header sizing path. Retain its header trait. |
| Shopping list | `€ 1,79` | Element PNG `D4A7C777-0A93-4F4F-A5DB-2BAACD3B2269.png`: use semantic subheadline and place below row content at accessibility sizes. |
| Shopping list | `Gang 2 – Molkereiprodukte` | Element PNG `6A2CB850-47F3-4D89-85F2-5EC359E41D5D.png`: unlimited semantic text in a vertically expanding accessibility layout. |
| Shopping list | `Bio-Vollmilch 1L` | Element PNG `D5472A41-B097-4A86-8501-E1A188A5FE02.png`: retain semantic headline and allow full row width when stacked. |

The eight expected map-overlay partial Dynamic Type findings are `UI-Testmarkt`,
`Aktive Filiale • 01.10.2026, 08:00`, `Ich bin hier`, `QR-Code scannen`
(top control), `Position ungenau`, `QR-Code scannen` (position banner),
`Position setzen`, and the `Produkt suchen` TextField. Both intentional
`.dynamicTypeSize(...DynamicTypeSize.xxxLarge)` caps in `StoreMapPage.swift`
remain unchanged. These eight findings remain failures, with no exclusions.
Existing map-canvas and system-chrome exclusions are unchanged.

Dispatch `46180244415` was cancelled before audit results because it raced the
branch push; replacement run `46180293671` explicitly targets `d0c37a52`.


Cycle 4 (follow-up audit 1/3): run `46180293671`, branch `d0c37a52`,
failed. Settings now passes: `Ohne Ortung` is no longer reported. Remaining
unexcluded findings: onboarding 3 × `textClipped` (same paragraphs), product
search 1 × `textClipped` (single-line field), Start 1 × `textClipped` (map
summary), shopping list 4 × partial `dynamicType` (same heading/product/location/
price), map 8 × partial `dynamicType` (intentional overlay caps, labels above).
Existing exclusions still handle the same system-chrome/canvas findings.
The xcresult issue descriptions and screenshots were exported again. Because
semantic fonts and adaptive layouts did not remove the predictive findings,
add direct default/maximum-size screenshot and growth evidence before deciding
whether any exact finding is a false positive. Task 2.8 remains open.


Cycle 5 (follow-up audit 2/3): run `46182135974`, branch `c36ea561`,
failed. Settings passes. Onboarding and product search audits timed out (-56),
so this run alone makes no audit-pass claim for those screens. Remaining
unexcluded reported findings: Start 1 × `textClipped`, shopping list 4 × partial
`dynamicType`, map 8 × partial `dynamicType` (deliberate caps).

The added `testDynamicTypeClippingEvidence` **passed**, capturing each exact
reported element at default (`UICTContentSizeCategoryL`) and maximum
(`UICTContentSizeCategoryAccessibilityXXXL`) size. Exported and visually reviewed
all nine maximum-size element PNGs plus screen context. Each includes its full
text, without truncation or cut glyphs; the text field still has one line.

| Exact label | Default → maximum height (pt) | Maximum-size element PNG |
| --- | --- | --- |
| `Suche unter „Planung“ nach einem Produkt und öffne die Karte.` | 42.3 → 311.3 | `945ED97E-A7C3-44FF-928B-DD14DCE10960.png` |
| `Die Markierung und die Ortsangabe zeigen dir das gesuchte Regal.` | 42.3 → 373.3 | `13158AE3-E1B4-4888-AA8F-C98E59B3F702.png` |
| `Ortung ist freiwillig. Du kannst auch ohne Standort- oder Bluetooth-Zugriff einkaufen.` | 64.3 → 435.3 | `1536AA1B-D1C5-4658-8441-5BFF3EE56E89.png` |
| `Route, Produktziel und Standort auf einen Blick.` | 38 → 232.7 | `9D7AF684-C497-4F1D-8074-D962D1B5932B.png` |
| `Was möchtest du kaufen?`, value `Milch` | 22 → 65 | `FABFF3AD-30E6-49EC-8DD2-E8C8871C1157.png` |
| `Auf deiner Liste` | 52 → 155.3 | `EA54693F-A643-46C5-837F-4390456EF79B.png` |
| `Bio-Vollmilch 1L` | 20.3 → 125.3 | `0D1C9385-F34B-4755-A8D6-9CE322D1638B.png` |
| `Gang 2 – Molkereiprodukte` | 18 → 174.7 | `67D57BDA-8C58-4264-B8C0-EDCEF1FAEDD6.png` |
| `€ 1,79` | 18 → 58.7 | `D52E6A1D-58B6-4C60-AE8B-DE14B33BC4F0.png` |

Screen PNG `52C80385-8695-476A-B348-2A9DA79851E1.png` shows the maximum-size
single-line search field; `7E662B02-918C-4012-8E37-CA0B3283B4A2.png` shows the
full expanded shopping row with its price below the description. These direct
maximum-size captures establish false positives for the five clipping and four
shopping scaling findings. Add exclusions only for the exact test/type/element
label pairs, citing this run and PNGs in comments. Keep the growth/screenshot
test (renamed `testZDynamicTypeClippingEvidence` to run after screen audits).
No new nil-element, broad, or map-cap exclusions. Task 2.8 awaits cycle 6.


Cycle 6 (follow-up audit 3/3): run `46183844938`, branch `621b434a`,
failed. Read the complete `AUDIT` lines and exported attachments. No fourth
cycle is dispatched.

| Test | Result / remaining unexcluded findings |
| --- | --- |
| Start | Passed; the exact paragraph false positive is handled. |
| Shopping list | Passed; the four screenshot-proven scaling false positives are handled. |
| Onboarding | Mock setup request timed out before launch; no audit conclusion. |
| Product search | Mock setup request timed out before launch; no audit conclusion. |
| Settings | 1 × contrast nearly passed, element label `Modus`; the original `Ohne Ortung` clipping did not recur. |
| Map | 8 × partial Dynamic Type, the unchanged intentional overlay caps. |
| Maximum-size evidence | Default-size captures and maximum-size onboarding/Start captures passed; the helper then lost the virtualized planning TextField while scrolling and failed its existence assertion. Cycle 5 retains the complete passing evidence for all nine elements. |

Settings element PNG `3DC4F1B4-53A5-4DF4-9541-A5F22D8D9869.png` and screen
`6F24EF03-A64D-4183-AFE8-3FB4A9BC1ABA.png` show a black `Modus` label **and a
light-gray selected value** in the same reported element. Replace that native
navigation-summary value with an inline picker whose choices explicitly use
primary text and intrinsic wrapping height. Do not exclude this finding.
Fix the diagnostic helper to scroll **toward the top** when its search field is
absent from the lazy List accessibility tree; retain every growth, existence and
screen-fit assertion.

These final corrections are parser-checked and included in PR functional CI,
but are **not re-audited**, honoring the three-cycle limit. Task **2.8 stays
unchecked**: no completed run is green except the expected map-cap findings.
Onboarding/search need a completed audit, the inline settings picker needs audit
verification, and the evidence helper correction needs another dedicated run.
The eight map-cap findings remain documented and unsuppressed.

Local verification: navigation/support package 144 tests, zero failures;
IndooroKit 402 tests, zero failures, two existing skips. Changed Swift files pass
`swiftc -frontend -parse` and `git diff --check`. The scoped OpenSpec change
passes strict validation. Global `openspec validate --all --strict` reports
58 passes and two failures in untouched changes `establish-pilot-field-measurement`
and `modernize-ios-client-architecture`. A local app simulator build could not
run because the installed Xcode lacks the iOS simulator platform; PR CI supplies
the app build and existing functional UI test evidence.

Cycle 4: run `46189125975`, main after PR #266, failed only in
`testStoreMapAccessibilityAudit` with eight "Dynamic Type font sizes are
partially unsupported" findings on the capped map overlay (Ich bin hier,
QR-Code scannen text and button, Position setzen, Position ungenau,
UI-Testmarkt, the "Aktive Filiale • …" subtitle and the "Produkt suchen"
field). Decision 2026-11-28: the `.xxxLarge` caps on the map toolbar and bottom
card are a deliberate design choice, so these exact overlay elements are
excluded in the map test with that reason. Every other screen passes. Task 2.8
closes once the next audit run is green.

Cycle 5: run `46190900690`, branch `fix/ios-audit-map-caps`. The map test now
passes. The shopping list test reported its header card (list name, item
count, description, "Tour starten") as partially unsupported Dynamic Type,
which no earlier run did. These elements use semantic fonts; the description
now also wraps to its intrinsic height. They join the evidence test, which
asserts growth at AccessibilityXXXL, and an exact exclusion.

Cycle 6: run `46192534312`, branch `fix/ios-audit-map-caps`. Map, shopping
list, start, settings and onboarding pass; `testZDynamicTypeClippingEvidence`
passes with 26 evidence captures. The only failure was the known single-line
search field clip, which escaped its exclusion because a dropped keystroke left
the value "Milc". The exclusion now matches the field label only.

Cycle 7: run `46195164377`, branch `fix/ios-audit-map-caps` (PR #267), passed:
every audit test and `testZDynamicTypeClippingEvidence` are green. Task 2.8 is
complete; the nightly audit now reports only new findings.


## Task 2.6 coverage completion — 2026-11-29 (PR #271)

The audit inventory adds populated Rezepte (full feature profile), empty Planung
search (`Milsch`), an active shopping tour after `Tour starten` (route creation
confirmed with `Route ab Eingang`, then the active list/next-stop controls), and
the `Artikel teilen` selection sheet. Every state uses the existing `audit(_:)` helper
and `UITestSupport` with `-uiTesting`, the local `ui-test-store` API mock and no
BLE or permission prompts. The recipe mock serves the existing `recipes.json`
fixture with remote image URLs removed; this minimal shared-mock edit is the only
file outside the assigned iOS/tasks scope. Search remains single-line, map
`.xxxLarge` caps and existing exclusions/evidence remain unchanged, and
`ios.yaml` still skips this audit class in PR CI.

Verification cycles (initial limit three; orchestrator extension after cycle 3; user reset after cycle 4 permits runs 5 and 6):

1. Run `46203685364`, commit `e483f0d`, dispatched with
   `gh workflow run ios-a11y-audit.yaml -f ref=codex/ios-audit-coverage`.
   Xcode 26.6, iOS 26.5, iPhone 17 Pro. Failed in the four newly added states;
   all six existing audits and the original maximum-size evidence test passed.
   Empty-search screenshots show light system headers/description and bright
   recommendation chips. Recipe metadata needs vertical space at large sizes;
   remove two-line title/summary limits and use the existing a11y text palette.
   The active next-stop header needs explicit contrast/wrapping. Remediate these
   without exclusions. The native rename alert audit lost the app and attached
   the Home screen (`2B019B09-6D38-41A2-9D39-4A12CFF60493.png`), so use the existing
   `Artikel teilen` selection sheet instead; no live sharing action is invoked.
   Add direct default/AccessibilityXXXL evidence for newly reported text and the
   native recipe search field before considering any predictive false positives.

2. Run `46205006057`, commit `2a14ab6`, same workflow command and simulator.
   Rendering fixes and the sharing selection sheet are included, with expanded
   default/AccessibilityXXXL screenshots and growth assertions. Failed; all six
   existing audits and the expanded evidence test passed (76 element captures,
   each with a retained screen and element PNG). The empty-search assertion failed
   because the simulator entered `Mils` instead of `Milsch`; the exported hierarchy
   `CDA822A5-E095-42FD-9AC5-49B1F2114135.txt` records the exact field value. The
   shared text-entry helper now verifies the requested value and retries up to
   three times rather than accepting a different query.

   Real sheet findings are fixed: put 44×44 frames inside the `Alle`/`Keine`
   button labels, give the summary full width, darken `Offene Artikel` and the
   bordered action with the existing palette. Preserve all existing exclusions
   byte-for-byte. New exclusions match only observed test/type/exact-label pairs:

   | Test / issue | Direct cycle 2 evidence / reason |
   | --- | --- |
   | Empty search / `dynamicType`: four exact reported labels; `textClipped`: exact no-results title | Maximum-size PNGs `CD92F749`, `D385A51B`, `AA8E09C7`, `572038BE` show complete text, growing 20→125, 18→175, 18→117 and 14→153 pt. The predictive findings were reported in cycle 1; cycle 2 direct evidence verifies the remediated layout. |
   | Active tour / `dynamicType`: next-stop header, shelf, product, remaining count, checklist header, row and price | Full maximum-size PNGs `5375F98F`, `6E099F13`, `DDAAB680`, `4FDEB2AE`, `5A38DDBC`, `2EC5BAC9`, `4DD98C69`, `2A18D8BA`; heights grow 40→145, 20→187, 18→59, 14→153, 52→155, 20→125, 18→175, 18→59 pt. |
   | Recipes / `dynamicType`: exact metadata values and observed titles/summaries | Metadata PNGs `A45A1401`, `611B02C7`, `1B77E61D`, `672A12FE`, `A9654257`, `06D9CCD0` show complete 14→51 pt text. `7D36D3D0` shows the full Apfelmus title; `8737DA05`, `19845ABB`, `50518165` show complete titles/summaries growing 42→187 and 30→204/153 pt. |
   | Recipes / `textClipped`: `Rezepte suchen`, the observed Smoothie title and Dessert summary | Native search PNG `8ED89308-BF0B-479D-AD3A-E0E2B131E0F8.png` shows every placeholder glyph and vertical padding (44→124 pt). The title/summary PNGs above retain all glyphs after removing two-line limits. |
   | Recipes / `contrast`: only the six exact reported labels at the floating tab bar | Scene `F3143700-C746-4C27-97B8-F9621189514D.png` shows Liquid Glass covering these labels; unobscured black/#47474D/#005747 glyphs on white exceed 8:1. Match only the bar/blur region (bar frame expanded vertically by 72 pt), so identical text elsewhere still fails. |
   | Share sheet / `textClipped`: exact selection summary | PNG `B6A44556-1562-49BA-870C-91D0FE3CB897.png` shows every word at maximum size (38→175 pt); the summary now also has full width. |
   | Share sheet / `dynamicType`: native `Abbrechen` toolbar button — classification withdrawn | Cycle 2 scene `F5050086-13CE-4F90-BAD1-3EF0E9FD7B58.png` shows the full title but does not establish scaling. Cycle 3's explicit growth check fails (36→36 pt); its element PNGs `9EA3E1F7` and `E92D7F2B` confirm the native metrics. Remove this new exclusion and replace the native toolbar control with a semantic body-font cancellation control. |

   Full PNG filenames are in the exported `manifest.json` (prefixes above are
   unique within this run). No new nil-element, blanket, or map-cap exclusions.
   The discovery list also clips drawing to its viewport so content does not
   render below floating system chrome. The evidence test additionally captures
   the Apfelmus title explicitly on the final run; cycle 2 already shows its complete maximum-size text in context.

3. Final permitted run `46207997903`, commit `1fe97026`, dispatched with the
   same branch-ref command. Failed. Recipes and all six original audits passed;
   new active-tour header findings, three nil-element empty-search contrast
   findings, sharing-action contrast and the new native cancellation growth check
   failed. The cancellation control stayed at 36 pt at maximum size, disproving
   the cycle 2 false-positive classification; remove that new exclusion. Task 2.6
   remains unchecked and PR #271 returns to draft. No fourth audit cycle has been
   dispatched or is authorized by the original three-cycle limit.

PR `swift-tests` run `46208003535` passed on `1fe97026`: 144 navigation/package
checks, 402 IndooroKit tests (two pre-existing skips), 87 app unit tests and 17
functional UI tests; simulator and unsigned Release builds also passed. No tests
or gates were removed or newly skipped.

Local checks: Swift frontend parser validation of the changed Swift files,
`git diff --check`, `openspec validate add-ui-quality-gates --strict`, and an
HTTP mock check (20 recipe cards, all image URLs null, empty typo search) pass.
Audit artifacts are named `ios-a11y-audit` (log and `.xcresult`);
`gh run download <run-id> -n ios-a11y-audit -D <temporary-directory>` retrieves them.
Automated fixture scans supplement manual VoiceOver and Dynamic Type review.
Local simulator execution is unavailable: `xcodebuild -showdestinations` reports
that the required iOS 26.2 platform is not installed; CI provides execution evidence.

Post-cycle-3 preparation (not yet simulator-verified): the cancellation control
moves into the sheet's top safe-area inset with an explicit semantic body font
and a 44 pt label target; the native-control exclusion is removed. Keep the growth
assertion unchanged. The sharing move action uses a plain white surface and the
existing secondary text palette instead of the native tinted bordered pill.
Cycle 3 crop `EDAB0DA2-3EA5-4E02-BBFB-59DF4A374120.png` contains sRGB glyph interiors
#006959 on #D2DFDF (4.85:1), close enough to the threshold to warrant a stronger
surface rather than suppressing the contrast finding. Recommendation labels now
use the existing secondary text palette: warning text on its own 10% tinted chip
is only 4.39:1, while secondary text on the same surface is 8.05:1. This targets
the remaining nil-element findings without adding nil exclusions. Newly reported
active-tour header labels/buttons join the evidence test but remain unexcluded
pending direct growth evidence. The three-cycle limit now blocks verification
of these concrete fixes; request an orchestrator decision before further dispatch.


Orchestrator decision after cycle 3 (2026-11-29, via `codex-agent ask`):
"Approved: up to 2 more audit cycles. Keep fixing real findings first."
Nil-element empty-search contrast may be excluded only with screenshot proof and
measured colors, scoped to that test/contrast/nil element. If both additional
cycles remain red, mark the PR ready with task 2.6 open and document the remainder.
This explicitly extends the original three-cycle limit to at most five total;
no additional cycle was dispatched before this decision.

4. Additional audit 1/2, run `46210516621`, commit `cecd9039`, dispatched only
   after the decision above with the same branch-ref command. Verifies the real
   control/contrast fixes and captures the new active-tour header elements.
   Failed. Sharing sheet and all 90 direct-size captures passed; the cancellation
   control now grows 44→63 pt. Active-tour audit execution timed out (-56).
   Empty search reported five contrast labels beneath the floating bar plus the
   single-line field clip; product search reported one further occluded title.
   Recipes reported three nearly-passing ingredient-count labels. The prior
   nil-element empty-search contrast findings are gone after the stronger chip
   palette; no nil-element exclusion is added.

   Direct active-header evidence: PNGs `50B9CA79`, `AFB6F5AF`, `14806BD1`,
   `4E712CD2`, `AADB2A55` show every glyph; list name, count and description grow
   24→196, 18→117, 38→291 pt, and both action buttons grow 34→201 pt. These exact
   test/type/label pairs gain an exclusion backed by the retained growth checks.
   The execution timeout is not excluded: retry exactly error domain
   `com.apple.xcode.xctest.accessibilityAudit`, code -56, at most once while the
   app remains foregrounded, retaining the timeout screenshot/log. A second
   timeout and every other error still throw; already recorded findings remain
   failures. No audit types or assertions are removed.

   Contrast triage: scene `B940A5D9`, crops `C878140C`, `03DFFD67`, `805BDEC7`
   identify `Kategorien`/`Milch`/`Brot`/`Bananen`/`Kaffee` inside the tab bar's blur.
   AppKit bitmap sampling converted to sRGB finds #75757B on #EAEFF5 (3.96:1)
   and #7C7C81 on #F6F0EB (3.67:1) after system blur; unobscured secondary text
   in `D997643C-0F8F-4887-9D31-74FBE1C072C0.png` is #595960 on white (6.95:1).
   Exclude only those exact contrast labels intersecting the observed bar/blur
   region. Product scene `4D9B1997` and crop `98B71303` contain the tab bar,
   not the reported `Milch & Käse Frühstücksbox 300g` title: its AX frame is below
   the clipped viewport. Add only that exact contrast label intersecting the bar.
   Recipe crop `11AF68F6` measures #006959 on white (6.64:1), yet the audit reports
   nearly-passing contrast; strengthen all metadata to the existing secondary
   palette rather than adding an unrestricted contrast exclusion. The longer
   `Milsch` field gets its own direct growth/crop capture before considering a
   new clipping exclusion; the existing single-line field remains intact.

User limit reset after run `46210516621` (2026-11-29): two more audit cycles are
explicitly authorized, runs 5 and 6. Exclusions still require screenshot/measured
color proof and exact test/type/element matching. If both remain red, mark PR #271
ready with task 2.6 open and record the remaining findings. This supersedes the
previous remaining-cycle count; at most six task-specific workflows total.

Local UI-test type checking also passes with the installed iOS Simulator 26.2 SDK,
Swift 5, XCTest framework and Swift overlay search paths. Simulator execution
still requires the unavailable runtime; no local execution pass is claimed.


5. First cycle after the user's reset, run `46227867446`, commit `396294f1`.
   Same workflow dispatch command. Failed only in empty search: five contrast
   reports had no AX element, followed by the exact `Milsch` field clip. Every
   other audit passed, and all 92 direct-size captures passed. Recipes completed
   successfully after the retained, single -56 retry; no finding was cleared.

   Maximum-size field crop `6C5550BA-CFF5-48FF-9C1F-8AA3B323E0E2.png` shows every
   glyph of `Milsch` with vertical padding; the field grows 22→65 pt. Add only
   `testEmptyProductSearchAccessibilityAudit` + `textClipped` + TextField label
   `Was möchtest du kaufen?` + exact value `Milsch`; retain its query-specific
   maximum-size capture/growth assertion. The field remains single-line.

   Contrast scenes `577D01D2`, `0BF5F776`, `44EB1E66`, `05E010C5`, `A212F30C`
   reproduce run 4's five occluded labels but the framework now omits AX binding.
   Measured sRGB interiors in unobscured crop `8BF5384C` are #595960 on white
   (6.95:1); chip crops from scene `577D01D2` show the same bar-blurred samples
   #75757B/#7C7C81 on #EAEFF5/#F6F0EB (3.96/3.67:1). The actual low contrast is
   system occlusion; resolved category/product crops in run 4 contain the bar
   instead of the reported text. Apply the previously approved nil exception
   only to this test/contrast/nil case when the exact `Milsch` state is present
   AND all five exact live labels (`Kategorien`, `Milch`, `Brot`, `Bananen`,
   `Kaffee`) intersect the observed bar/blur region. Limit it to at most five
   reports per attempt and retain a runtime proof screenshot/log. A missing
   label, different query/geometry, resolved unknown element, sixth nil report,
   or different issue type still fails. This is not a global nil-element rule.
   One reset-budget cycle remains after this run.

6. Final authorized cycle, run `46230319132`, commit `815f0ac4` (2026-11-29).
   `gh workflow run ios-a11y-audit.yaml -f ref=codex/ios-audit-coverage` completed
   **green: 11 tests, 0 failures**, including loaded recipes, active-tour
   list/next-stop controls, the sharing selection sheet and empty search.
   All 92 direct default/AccessibilityXXXL captures and growth assertions passed.
   No -56 retry was needed. The empty-search proof logged `match=true`, with all
   five exact labels intersecting `(0, 719, 402, 227)`; its retained scene and
   per-element clipping evidence remain in the `ios-a11y-audit` artifact.
   Task 2.6 is complete on this evidence. All six task-specific audit cycles are
   accounted for; no further audit workflow was dispatched.

   Final PR `swift-tests` validation runs when PR #271 becomes ready; its exact
   result is linked in the PR test evidence. The earlier intermediate green
   run is recorded above and is not presented as final-source validation.
