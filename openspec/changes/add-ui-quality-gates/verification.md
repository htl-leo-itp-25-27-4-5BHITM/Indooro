# Verification of add-ui-quality-gates

Reviewed main `31be5ae6a02e7e45d1b119fb59237e012a0905c0` (PR #264) on
2026-11-28. PR metadata/merge status and validation evidence were read using
`gh pr view`, `gh run view` and the pinned OpenSpec CLI. The verification is
complete; the implementation is still partial and is not ready for archive.

## Requirement evidence and limits

Paths below are repository-relative. Each row maps an added requirement in the
four delta specs; task notes retain acceptance gaps instead of weakening specs.

| Delta requirement | Main implementation / merged PR evidence | Assessment |
| --- | --- | --- |
| Admin UI visual regressions fail CI | `admin-ui/tests/browser/visual/screens.spec.ts`, `fixtures.ts`, `playwright.config.ts`, `ci.yaml`; #252/#257/#263 | Three widths, strict Linux comparison, reports and local role/API fixtures implemented. Current inventory is documented; dedicated form/dialog visual captures are not evident (forms/dialogs have axe/functional coverage). |
| Admin UI accessibility violations fail CI | `admin-ui/tests/browser/a11y.spec.ts`, package/lockfile, browser job; #254/#260 | Serious/critical policy and forms/dialog/editor scans implemented; 768 px and retained full/lower-impact reports missing (2.1/2.4). |
| Pilot showcase visual regressions fail CI | `pilot-showcase/tests/e2e/visual/showcase.spec.ts`, config, browser job; #248/#260/#263 | Three widths, fixture panels/tours, strict comparisons and failure images implemented; WebGL/dynamic masking limits documented. |
| Customer finder and landing visual regressions fail CI | `web-quality/tests/pages.spec.mjs`, `fixtures.mjs`, config, job; #249 | Seven states/three widths, fixture data, strict comparison and artifacts implemented. |
| Public web baselines are reviewed before strict acceptance | #248 run `46056367534`, #249 bootstrap `46053635228` / strict `46054007303`; #257 workflow/helper; #263 reviewed refresh | Linux artifacts and reviewed references implemented; current commands and procedure documented in `docs/ui-quality-gates.md`. |
| Public web accessibility violations fail CI | `pilot-showcase/tests/a11y/accessibility.spec.ts`, `web-quality/tests/pages.spec.mjs`; #251/#249/#260 | Customer tagged scans/reporting at all widths implemented. Showcase only 390/1440 and CI does not select the axe project; lower-impact JSON exists when explicitly run (2.2/2.5). |
| Main iOS screens are audited for accessibility | `MCindooroAppUITests/AccessibilityAuditUITests.swift`, `UITestSupport.swift`, dedicated audit workflow, ios.yaml skip; #247 | Six states named by the updated spec implemented, nightly/manual with xcresult/summary and local mock. Recipe/active-tour states in task 2.6 are absent; passing audit/triage remains 2.8. No claims based on unmerged #261. |
| Shared design tokens have one typed source | `design-tokens/tokens.json`, `build.mjs`, `build-swift.mjs`, `build.test.mjs`, `INVENTORY.md`; #255/#253/#260 | Typed source/aliases/error checks implemented. Web inventory exists; complete iOS inventory and font/appearance conversions are missing. |
| Web applications consume generated CSS tokens | `design-tokens/dist/*`, entry-point imports and backend served copy; #255/#260 | Admin/showcase adoption and drift gate implemented. Customer/landing adoption missing (3.3). |
| Canonical iOS app consumes generated Swift tokens | `indooroApp/DesignSystem/IndooroTokens.swift`, migrated views, `MCindooroAppTests/IndooroTokensTests.swift`; #253 | Exact sRGB/alpha and px spacing/radii consumed, generated-file drift checked. Typography and dynamic light/dark mappings missing (3.5/3.6). |
| Token migration preserves approved rendering | #255 strict web run on `f80a0251` without PNG updates; #260 byte-identical original light CSS prefix test; #263 intentional theme selector updates | Web evidence exists. Same-simulator iOS light/dark/Dynamic Type before/after captures absent (3.7); no complete parity claim. |

## Execution evidence

- Latest successful main web run at review: [46139991535](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/actions/runs/46139991535),
  main SHA `4aa1b20a` (merged #263). `admin-ui-browser`,
  `pilot-showcase-browser`, `web-quality`, contract/backend/integration all
  concluded success. A green showcase browser job does not prove its unselected
  axe project ran. Docs-only main commits after this did not trigger web CI.
- Latest main iOS audit at review: [46175851635](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/actions/runs/46175851635)
  failed on main SHA `4aa1b20a`; task 2.8 remains open and no new audit was
  dispatched by this documentation task.
- Local `node design-tokens/build.mjs --check`: passed without generated changes.
- Local `node --test design-tokens/build.test.mjs`: 8 passed, including aliases,
  invalid input, determinism, stale/missing outputs and theme/app dependencies.
- `npx -y @fission-ai/openspec@1.3.1 validate add-ui-quality-gates --strict`: passed.
- `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`: 60 passed, 0 failed.
  An isolated writable npm cache was used; no repository dependency changes.

## Temporary CI controls

PR #265 was opened as a draft. Because draft PRs skip browser jobs, the
orchestrator explicitly approved marking it ready for the negative-control push,
then citing final docs-only green CI separately from the previous main browser
run. No workflow, thresholds, lint/security annotations or existing tests were
weakened. The one temporary commit is `1f3b04ab`:

- Remove admin `dashboard-390x844-visual-linux.png` to prove missing references fail.
- Invert the showcase landing screenshot via test-only CSS to prove excessive
  unmasked changes fail at the existing threshold.
- Add an unnamed button to the customer landing axe fixture; add a separate
  moderate multiple-label fixture, keeping the original tagged severity policy
  and attaching full results before asserting.

Negative-control run [46178181678](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/actions/runs/46178181678)
is on `1f3b04ab`:

- Customer `web-quality`, job `141081620811`: the existing landing severity
  assertion fails at all three widths on **critical `button-name`**, identifying
  `#negative-control-unnamed-button`. The downloaded `web-quality-playwright`
  report/trace includes the full axe results with rule/help/node diagnostics.
- The extra lower-impact probe is **not a successful lower-impact violation
  proof**: axe classifies `form-field-multiple-labels` as `incomplete` with
  `moderate` impact, retained in the attached JSON. Its extra assertion expecting
  that rule under `violations` also fails at each width (21 other customer tests
  pass). This limitation is explicit; task 2.5 stays open. The critical-button
  failure independently demonstrates the existing severity gate.

- Admin `admin-ui-browser`, job `141081620818`: visual step fails with
  `A snapshot doesn't exist` for `dashboard-390x844-visual-linux.png` under
  `--update-snapshots=none`. All 345 functional/axe tests and the other 50 visual
  tests pass. Downloaded `admin-ui-playwright` report confirms the missing path.
- Showcase `pilot-showcase-browser`, job `141081620799`: visual step fails on
  landing at 390/768/1440; differences are about 98%, far above 0.005. At 768,
  764,624 pixels differ; at 1440, 1,263,081 differ. Thirteen other visual tests
  pass. Downloaded `pilot-showcase-playwright` contains expected/actual/diff
  PNGs, including the inspected tablet diff. Transient capture protocol retries
  appear in the log, but the final assertions identify excessive pixel differences.
- The run's contract, backend and integration build jobs pass. `pr-wait 265
  --no-rerun --interval 30` records expected real failures; no intentional
  negative-control failures were rerun as flakes.

`git revert --no-commit 1f3b04ab` followed by revert commit `d4c53c7d` restores
the baseline byte-for-byte and removes all fixture edits. The final diff against
reviewed main contains only `docs/**` and this OpenSpec change. No workflow,
product code, threshold, lint/security rule or existing test changes remain.
No PNG refresh occurred. Final post-revert PR CI is documented in
[PR #265](https://github.com/htl-leo-itp-25-27-4-5BHITM/Indooro/pull/265);
its web jobs are expected to skip because the net diff is documentation-only.
The earlier green main run provides clean browser evidence; post-revert green
CI must not be presented as a new clean browser execution.
