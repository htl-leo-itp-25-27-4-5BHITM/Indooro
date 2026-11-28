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


- [ ] 2.1 B1 admin axe: Install `@axe-core/playwright` with lockfile updates; scan dashboard, list, form/dialog and editor fixture states at all three widths with `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa`; fail on serious/critical impact and retain full diagnostics.

  Evidence (2026-11-28): PR #254 adds the pinned dependency/lockfile and WCAG-tagged admin scans in `admin-ui/tests/browser/a11y.spec.ts`; main still scans only 390/1440 px and filters before asserting without attaching full axe JSON. 768 px and full diagnostics remain missing.

- [ ] 2.2 B2 showcase axe: Add tagged scans for initial view, active content tabs and tour states at 390, 768 and 1440 px with the same severity policy and reports.

  Evidence (2026-11-28): PR #251: `pilot-showcase/tests/a11y/accessibility.spec.ts` has tagged scans/full JSON, sections/panels/tour, but only 390/1440 px. The required 768 px scan is absent.

- [x] 2.3 B3 customer web axe: Add anonymous tagged scans for landing, store selection, product results and map/list at all three widths with the same severity policy and reports.

- [ ] 2.4 B1–B3 remediation: Fix reported serious/critical findings in each package while preserving German UI copy and existing auth boundaries; retain lower-impact findings in reports without blanket exclusions or disabled rules.

  Evidence (2026-11-28): Remediations merged in PRs #249/#254/#251 and theme coverage in #260; no disabled axe rules found. Admin still drops lower-impact diagnostics, so the full acceptance criterion is not met.

- [ ] 2.5 B1–B3 CI verification: Wire scans into pull-request jobs, preserve functional/visual checks, prove a temporary serious/critical fixture fails and a lower-impact finding remains reported, then remove negative controls and pass clean scans.

  Evidence (2026-11-28): `ci.yaml` runs admin functional+axe and customer axe. Showcase `test:e2e` explicitly selects desktop/mobile; its separate `a11y` project is not selected by that CI command. Admin full lower-impact reporting is also absent. Run `46178181678` proves critical customer button-name rejection; the extra moderate probe is incomplete/reported but its violation assertion fails, not a successful moderate-only passing proof. See `verification.md`; controls reverted by `d4c53c7d`. These results do not close the cross-package gaps.

- [ ] 2.6 B4 iOS audit: Extend `MCindooroAppUITests` with `performAccessibilityAudit` for Start, Planung, Rezepte, Einkaufen, Karte and representative search/tour/dialog states using `-uiTesting` fixtures without live network, BLE or permission prompts.

  Evidence (2026-11-28): Merged PR #247: `MCindooroAppUITests/AccessibilityAuditUITests.swift` and `UITestSupport.swift` audit Start, store map, product search (Planung), shopping list (Einkaufen), settings and onboarding using -uiTesting and a local mock. Rezepte and an active tour are not audited. The updated iOS spec names the implemented six states, but this task still explicitly requires recipes/tour coverage.

- [x] 2.7 B4 iOS audit: Run the audits in `.github/workflows/ios-a11y-audit.yaml` (nightly + `workflow_dispatch`) instead of PR CI (decision 2026-11-27: findings vary on iOS 26 and a macOS cycle takes ~35 min); upload `.xcresult` and a step summary; skip `AccessibilityAuditUITests` in `ios.yaml` swift-tests.

  Evidence (2026-11-28): Merged PR #247: `.github/workflows/ios-a11y-audit.yaml` schedules 02:30 UTC and accepts workflow_dispatch ref, runs only AccessibilityAuditUITests, uploads `ios-a11y-audit` xcresult/log and writes a summary. `.github/workflows/ios.yaml` skips that class while retaining other tests.

- [ ] 2.8 B4 iOS remediation and verification: Fix audit findings without suppression (first round in PR #247: Dynamic Type caps, line limits, secondary-text contrast), triage the nightly audit reports and reach a passing audit run.

- [x] 2.9 B1–B4 documentation: Record covered states, commands, artifacts and automated coverage limits, retaining manual keyboard, VoiceOver and Dynamic Type verification guidance.

  Evidence (2026-11-28): `docs/ui-quality-gates.md` documents actual B1–B4 states, commands, reports and current coverage gaps; retains manual keyboard, VoiceOver and Dynamic Type verification guidance. Does not claim task 2.8 is complete.

## 3. Package C — Shared design tokens


- [ ] 3.1 C1 token source + CSS generation: Inventory existing web/iOS color, typography, spacing and radius values and capture pre-migration appearance evidence; establish DTCG `design-tokens/tokens.json` with typed values, aliases and explicit platform/appearance semantics.

  Evidence (2026-11-28): PR #255: typed `design-tokens/tokens.json` and `INVENTORY.md` inventory web values; PR #260 adds explicit web dark semantics. No complete pre-migration iOS inventory/appearance captures were found; task 3.7 also remains open.

- [x] 3.2 C1 token source + CSS generation: Implement deterministic CSS custom property generation with documented type/unit mappings, supported DTCG subset, generated-file headers and a regeneration command; reject invalid values, unsupported types, unresolved/cyclic aliases and output-name collisions without partial writes.

- [ ] 3.3 C1 token source + CSS generation: Commit generated CSS, integrate it into admin-ui, pilot-showcase, customer and landing build/static serving, and replace corresponding shared values with generated properties while preserving responsive behavior and German copy.

  Evidence (2026-11-28): PRs #255/#260: generated `dist/admin-ui.css` and `dist/pilot-showcase.css` are imported by web entry points. Generator serves a backend `design-tokens/tokens.css` copy, but customer/landing HTML/CSS does not load/migrate it (`design-tokens/README.md` explicitly records follow-up).

- [x] 3.4 C1 token source + CSS generation: Add temporary-output drift checking to CI, trigger affected web gates for token/generator changes and verify generation determinism, error handling, stale-output failure and all web builds.

- [ ] 3.5 C2 iOS Swift generation: Generate typed Swift constants from the same source with explicit color/alpha, dimension, font and light/dark mappings; document and commit the generated output and include it in the canonical MCindooroApp target.

  Evidence (2026-11-28): PR #253: `build-swift.mjs` generates `indooroApp/DesignSystem/IndooroTokens.swift`, compiled in canonical MCindooroApp. sRGB/alpha and px-to-point spacing/radius exist; font/rem generation and dynamic light/dark mappings are absent. Web-only dark aliases are deliberately omitted.

- [ ] 3.6 C2 iOS Swift generation: Migrate corresponding canonical views to generated constants and verify compilation, alias/error handling, deterministic output and stale-Swift failure in CI; trigger iOS build/audit checks for token/generator changes.

  Evidence (2026-11-28): PR #253 migrates selected canonical views and adds `MCindooroAppTests/IndooroTokensTests.swift`; shared `build.mjs --check`, generator tests and ios.yaml token paths protect output/builds. Audits run nightly/on demand, without a token-change trigger. Required typography/appearance generation remains absent (3.5); no full task completion claimed.

- [ ] 3.7 C1–C2 parity verification: Pass A/B gates against pre-migration web baselines and compare iOS before/after captures on the same simulator in light/dark and representative Dynamic Type settings; correct conversion drift without refreshing baselines to hide it.

- [x] 3.8 C1–C2 documentation: Record exact output paths, shared regeneration/check commands, naming/conversion rules, consumer integration and normal build delivery/rollback steps; confirm no production infrastructure deployment is required.

  Evidence (2026-11-28): `docs/ui-quality-gates.md` lists all generated outputs, naming/unit/appearance rules and omissions, consumer integration, shared regeneration/check, normal build delivery/rollback and explicitly states no production infrastructure deployment is required; grounded in PRs #255/#253/#260.

## 4. Final verification and archive


- [x] 4.1 Verify every added requirement against implementation evidence, keep existing tests/security/CI gates intact, and run `npx -y @fission-ai/openspec@1.3.1 validate add-ui-quality-gates --strict` plus `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

  Evidence (2026-11-28): Requirement-by-requirement verification is in `verification.md`, including explicit unmet criteria. Both requested OpenSpec 1.3.1 strict validations pass (60/60 all items); generator --check and 8 generator tests pass. Existing gates/tests/security are preserved; controls are reverted before delivery. Verification does not imply every implementation task is complete.

- [ ] 4.2 After A, B and C are implemented and verified, archive `add-ui-quality-gates` with OpenSpec so the reviewed deltas reach permanent specs, then validate the archived result. Do not archive this proposal-only PR.

## Main verification — 2026-11-28

Reviewed `origin/main` at `31be5ae6` (PR #264), using implementation sources,
workflow commands and `gh pr view` metadata for PRs #246–#264 relevant to A/B/C.
PR #261 is still unmerged: its handoff table entry is not implementation evidence
on main. See `verification.md` for requirement mapping and reproducible CI evidence.
A merged package alone does not close a task with unmet acceptance criteria.

Tasks 2.8 (separate iOS triage), 3.7 (same-simulator parity captures) and 4.2
(archive) remain unchecked by explicit scope. The change stays active.
