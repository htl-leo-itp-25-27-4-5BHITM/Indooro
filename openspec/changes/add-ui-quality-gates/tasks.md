## 1. Package A — Visual regression

- [x] 1.1 A1 admin-ui visual: Record dashboard, management list, form/dialog and editor capture states; add deterministic role/scope fixtures and readiness/font checks to the existing browser suite.
- [x] 1.2 A1 admin-ui visual: Add `toHaveScreenshot` projects at 390, 768 and 1440 px with fixed heights, reduced motion, disabled animations, targeted volatile masks and `maxDiffPixelRatio` <= 0.01.
- [x] 1.3 A2 pilot-showcase visual: Add initial view, representative tab and tour screenshots at all three widths with fixed data, readiness checks and the same motion, masking and threshold policy.
- [x] 1.4 A3 customer web visual: Add a local static-assets suite covering landing plus `/customer/` store selection, results and map/list at all three widths, using fixed public API fixtures and the same screenshot policy.
- [x] 1.5 A1–A3 CI: Extend the browser jobs on `ubuntu-24.04`, preserving existing checks and adding customer/landing coverage, matching browser/font installation and expected/actual/diff report uploads on failure; include relevant source, fixture and workflow paths.
- [x] 1.6 A1–A3 baseline bootstrap: On the first implementation push run only the new visual tests with `--update-snapshots=missing`, upload each snapshot folder, download using `gh run download`, inspect and commit the Linux baselines without replacing them with Mac images.
- [ ] 1.7 A1–A3 strict verification: Remove the bootstrap flag, push again and pass comparison at every width; temporarily prove an excessive unmasked difference and a missing baseline each fail CI, then remove those negative controls.
- [ ] 1.8 A1–A3 documentation: Record exact capture inventories, Linux artifact paths, bootstrap/download commands, strict local/CI commands and the reviewed intentional-update procedure.

## 2. Package B — Accessibility gates

- [ ] 2.1 B1 admin axe: Install `@axe-core/playwright` with lockfile updates; scan dashboard, list, form/dialog and editor fixture states at all three widths with `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa`; fail on serious/critical impact and retain full diagnostics.
- [ ] 2.2 B2 showcase axe: Add tagged scans for initial view, active content tabs and tour states at 390, 768 and 1440 px with the same severity policy and reports.
- [x] 2.3 B3 customer web axe: Add anonymous tagged scans for landing, store selection, product results and map/list at all three widths with the same severity policy and reports.
- [ ] 2.4 B1–B3 remediation: Fix reported serious/critical findings in each package while preserving German UI copy and existing auth boundaries; retain lower-impact findings in reports without blanket exclusions or disabled rules.
- [ ] 2.5 B1–B3 CI verification: Wire scans into pull-request jobs, preserve functional/visual checks, prove a temporary serious/critical fixture fails and a lower-impact finding remains reported, then remove negative controls and pass clean scans.
- [ ] 2.6 B4 iOS audit: Extend `MCindooroAppUITests` with `performAccessibilityAudit` for Start, Planung, Rezepte, Einkaufen, Karte and representative search/tour/dialog states using `-uiTesting` fixtures without live network, BLE or permission prompts.
- [ ] 2.7 B4 iOS audit: Run the audits in `.github/workflows/ios-a11y-audit.yaml` (nightly + `workflow_dispatch`) instead of PR CI (decision 2026-11-27: findings vary on iOS 26 and a macOS cycle takes ~35 min); upload `.xcresult` and a step summary; skip `AccessibilityAuditUITests` in `ios.yaml` swift-tests.
- [ ] 2.8 B4 iOS remediation and verification: Fix audit findings without suppression (first round in PR #247: Dynamic Type caps, line limits, secondary-text contrast), triage the nightly audit reports and reach a passing audit run.
- [ ] 2.9 B1–B4 documentation: Record covered states, commands, artifacts and automated coverage limits, retaining manual keyboard, VoiceOver and Dynamic Type verification guidance.

## 3. Package C — Shared design tokens

- [ ] 3.1 C1 token source + CSS generation: Inventory existing web/iOS color, typography, spacing and radius values and capture pre-migration appearance evidence; establish DTCG `design-tokens/tokens.json` with typed values, aliases and explicit platform/appearance semantics.
- [x] 3.2 C1 token source + CSS generation: Implement deterministic CSS custom property generation with documented type/unit mappings, supported DTCG subset, generated-file headers and a regeneration command; reject invalid values, unsupported types, unresolved/cyclic aliases and output-name collisions without partial writes.
- [ ] 3.3 C1 token source + CSS generation: Commit generated CSS, integrate it into admin-ui, pilot-showcase, customer and landing build/static serving, and replace corresponding shared values with generated properties while preserving responsive behavior and German copy.
- [x] 3.4 C1 token source + CSS generation: Add temporary-output drift checking to CI, trigger affected web gates for token/generator changes and verify generation determinism, error handling, stale-output failure and all web builds.
- [ ] 3.5 C2 iOS Swift generation: Generate typed Swift constants from the same source with explicit color/alpha, dimension, font and light/dark mappings; document and commit the generated output and include it in the canonical MCindooroApp target.
- [ ] 3.6 C2 iOS Swift generation: Migrate corresponding canonical views to generated constants and verify compilation, alias/error handling, deterministic output and stale-Swift failure in CI; trigger iOS build/audit checks for token/generator changes.
- [ ] 3.7 C1–C2 parity verification: Pass A/B gates against pre-migration web baselines and compare iOS before/after captures on the same simulator in light/dark and representative Dynamic Type settings; correct conversion drift without refreshing baselines to hide it.
- [ ] 3.8 C1–C2 documentation: Record exact output paths, shared regeneration/check commands, naming/conversion rules, consumer integration and normal build delivery/rollback steps; confirm no production infrastructure deployment is required.

## 4. Final verification and archive

- [ ] 4.1 Verify every added requirement against implementation evidence, keep existing tests/security/CI gates intact, and run `npx -y @fission-ai/openspec@1.3.1 validate add-ui-quality-gates --strict` plus `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 4.2 After A, B and C are implemented and verified, archive `add-ui-quality-gates` with OpenSpec so the reviewed deltas reach permanent specs, then validate the archived result. Do not archive this proposal-only PR.

## Main verification — 2026-11-27

Reviewed against `origin/main` at `cc0c1e9b`, including merged PRs #249, #252,
#248, #254, #251, #255, #253 and #246. A merged package does not close a task
whose full acceptance criteria are still outstanding.

Completed evidence:

- A1–A3: `admin-ui/tests/browser/visual/`,
  `pilot-showcase/tests/e2e/visual/`, `web-quality/tests/pages.spec.mjs` and their
  Playwright configs contain deterministic captures at 390, 768 and 1440 px,
  fixed heights, readiness/font checks and a 0.5% screenshot budget. Committed
  Linux baselines came from Actions artifacts (admin run `46053802361`, showcase
  strict run `46056367534`, customer bootstrap run `46053635228` and strict run
  `46054007303`); `.github/workflows/ci.yaml` retains Ubuntu jobs and failure
  reports. PR #246 adds matching source/workflow/token path filters.
- B3: `web-quality/tests/pages.spec.mjs` runs tagged axe scans
  with full JSON attachments at all three widths in light/dark themes.
  PRs #249, #254 and #251 fix customer, admin/editor and showcase findings;
  the admin and showcase audit sources retain the serious/critical policy
  without disabling rules.
- C1 generation and CI: `design-tokens/build.mjs`, `build.test.mjs` and
  `README.md` define CSS/TS mappings, aliases, validation and regeneration.
  The contract job tests/checks generated outputs; token paths trigger affected
  web jobs. PR #255 records passing builds and strict web gates against the
  existing baselines, with no PNG updates.

Unchecked tasks retain these limits:

- 1.7: strict comparisons exist, but the merged implementation evidence does
  not demonstrate both temporary excessive-difference and missing-baseline
  negative controls in CI.
- 1.8: the customer README documents the full baseline procedure; equivalent
  complete capture inventories and update/download guidance for admin and
  showcase are not documented in their READMEs.
- 2.1 and 2.2: `admin-ui/tests/browser/a11y.spec.ts` and
  `pilot-showcase/tests/a11y/accessibility.spec.ts` scan 390 and 1440 px only.
  Admin also discards lower-impact results rather than attaching full axe JSON.
- 2.4: remediation is merged, but admin does not retain lower-impact findings
  in reports, so the full task remains open.
- 2.5: scans run in CI, but evidence of the temporary failing fixture and
  retained lower-impact report is incomplete (including admin diagnostics).
- 2.6–2.8: B4 remains open with PR #247; no iOS audit completion is claimed.
  2.9 also awaits complete B1–B4 documentation and manual verification guidance.
- 3.1: `INVENTORY.md` inventories web values; the complete iOS inventory,
  pre-migration appearance evidence and explicit appearance semantics remain
  unverified.
- 3.3: admin/showcase consume generated tokens and the backend serves a checked
  CSS copy. `design-tokens/README.md` explicitly leaves customer/landing HTML
  loading and value migration as follow-up.
- 3.5: `build-swift.mjs` generates sRGB colors/alpha and px spacing/radii into
  `indooroApp/DesignSystem/IndooroTokens.swift`; it omits fonts and rem values
  and provides no light/dark mapping.
- 3.6: canonical views adopt exact constants, generated Swift is drift-checked,
  and token changes trigger iOS CI, but the required audit integration remains
  open with B4. PR #253 reports stale/missing Swift negative checks separately.
- 3.7: PR #255 verifies web parity, but equivalent iOS before/after simulator
  captures in light/dark and representative Dynamic Type settings are absent.
- 3.8: shared regeneration/output documentation exists; complete Swift naming
  and conversion guidance plus delivery/rollback documentation remain open.
- 4.1–4.2: full implementation verification and archive await the above work.
  Keep this change active.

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
