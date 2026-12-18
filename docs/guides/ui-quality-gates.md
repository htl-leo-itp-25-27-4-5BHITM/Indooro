# UI quality gates

This is the contributor reference for `add-ui-quality-gates`, verified against
main `31be5ae6` (PR #264). Automated checks supplement manual review; outstanding
acceptance criteria remain unchecked in the change's `tasks.md`.

## Web capture and audit inventory

All visual suites use Chromium, deterministic local data, German locale
`de-AT`, timezone `Europe/Vienna`, reduced motion, disabled screenshot animations,
and a `maxDiffPixelRatio` of 0.005. The standard viewports are **390×844,
768×1024 and 1440×900**. Ubuntu 24.04 CI images are authoritative; macOS captures
are useful locally but must never replace Linux references.

| Surface / source | Exact visual inventory | Themes and axe coverage |
| --- | --- | --- |
| Admin: `admin-ui/tests/browser/visual/screens.spec.ts` | Dashboard; stores; store detail; beacons; categories; products; recipes; layout editor; empty stores/beacons/categories/products/recipes; session-expired login, at all three sizes. At 1440 only: stores server error and cropped stores empty state. | Light at all three sizes. Dark dashboard/stores/editor at 390 and 1440. Axe: 16 route variants plus menu, forms/dialogs, beacon actions, editor controls/preview and stacktrace details, light/dark at **390 and 1440 only** (`tests/browser/a11y.spec.ts`). |
| Showcase: `pilot-showcase/tests/e2e/visual/showcase.spec.ts` | At all three sizes: landing viewport; sections `top`, `problem`, `demo`, `so-funktionierts`, `betreiber`, `projektstand`, `pilot`, `kontakt`; footer; search, empty list, populated list and route for both DEMO-NORD/DEMO-SUED; all 17 tour steps; 3D controls/legend. At 1440 only: cropped unavailable-3D error and empty list. | Light at all three sizes. Dark landing/demo at 390 and 1440. Axe: eight sections, search/list/navigation, second market, seven operator stages/fixes, 3D, tour dialog and mobile menu, light/dark at **390 and 1440 only** (`tests/a11y/accessibility.spec.ts`). |
| Customer/landing: `web-quality/tests/pages.spec.mjs` | Landing; stores; finder/map; results; shopping list; empty search; connection error, full-page at all three sizes. | Light visual references only. Axe scans each state in light/dark at all three sizes; separate keyboard map panning/reset check. |

Showcase tour snapshot names are `willkommen`, `problem`, `demo-markt`,
`demo-suche`, `demo-treffer`, `demo-liste`, `demo-beispiel`, `demo-route`,
`demo-simulation`, `demo-markt-suche`, `so-funktionierts`, `betreiber-intro`,
`betreiber-demo`, `projektstand`, `pilot-ablauf`, `pilot-kontakt`, `ende`.
The WebGL pixels/projected labels are hidden while controls/legend remain visible.
Live simulation/operator content under three tour overlays is hidden. Section
crops hide fixed header/chapter/tour chrome; landing/tour captures retain it.
Admin captures retain the deterministic SVG editor. Readiness and font waits
prevent approving intermediate loading states.

All axe suites use `wcag2a`, `wcag2aa`, `wcag21a`, `wcag21aa` and fail for
serious/critical findings without disabled rules. Showcase and customer attach
complete JSON, including lower impacts, affected nodes and remediation help.
**Admin currently filters before asserting and does not attach full JSON.**
Showcase's separate axe project must currently be run explicitly: CI's
`test:e2e` selects desktop/mobile and does **not** select `a11y`.

## Commands and CI

Use Node from each package's `.nvmrc`, locked dependencies and that package's
Playwright Chromium. From each package directory, first run:

```sh
npm ci --no-audit --no-fund
npx playwright install --with-deps chromium
```

Then run the relevant commands in that directory:

| Package | Functional/accessibility | Strict visuals |
| --- | --- | --- |
| `admin-ui` | `npm run test:browser -- --reporter=list,html --trace=retain-on-failure` (pretest packages and verifies candidate; functional + axe) | `npm run test:visual -- --update-snapshots=none --reporter=list,html --trace=retain-on-failure` |
| `pilot-showcase` | `npm run build`, then `npm run test:e2e -- --reporter=list,html`; explicitly `npx playwright test --project=a11y --reporter=list,html` for axe | `npm run test:visual -- --update-snapshots=none --workers=1 --reporter=list,html` |
| `web-quality` | `npm run test:a11y` (local static server and fixture API) | `npm run test:visual -- --update-snapshots=none` |

`.github/workflows/ci.yaml` runs `admin-ui-browser`, `pilot-showcase-browser`
and `web-quality` on Ubuntu 24.04. Admin also runs lint/typecheck and bundle
budgets; showcase builds/typechecks and checks bundle budgets. Existing
functional, contract, backend and security checks remain in place.
Admin's script already forces strict comparison; showcase CI uses its normal
comparison mode without an update flag; customer CI explicitly sets `none`.
The `changes` job filters source/fixtures, generated token inputs and the workflow
itself. Heavy PR jobs skip drafts; ready-for-review triggers a new run. A new push
cancels the previous PR run. A docs-only PR can be green with web jobs skipped;
that is not evidence of a new browser execution.

| Job | Always-uploaded baseline artifact → repository destination | Failure report artifact |
| --- | --- | --- |
| `admin-ui-browser` | `admin-ui-visual-baselines` → `admin-ui/tests/browser/visual/screens.spec.ts-snapshots/` | `admin-ui-playwright` |
| `pilot-showcase-browser` | `pilot-showcase-visual-baselines` → `pilot-showcase/tests/e2e/visual/snapshots/` (nested `visual/showcase.spec.ts/`) | `pilot-showcase-playwright` |
| `web-quality` | `web-quality-linux-snapshots` → `web-quality/tests/snapshots/` (per `chromium-WIDTH/`) | `web-quality-playwright` |

Failure artifacts include package `playwright-report/` and `test-results/`, with
expected/actual/diff images where available, traces and attached axe JSON.
Missing baselines have no expected/diff image. Download with
`gh run download RUN_ID -n ARTIFACT -D /tmp/ui-quality-report`; use
`npx playwright show-report /path/to/playwright-report` to inspect the report.
Full axe attachments are generated by showcase/customer tests; normal CI uploads
reports only on failure. A green run does not retain those reports as artifacts.

## State, theme and bundle checks

PR #258 adds functional loading/empty/error checks in admin
`tests/browser/page-states.spec.ts`, `editor-states.spec.ts`, showcase
`tests/e2e/page-states.spec.ts` and customer state scenarios above. The adjacent
`page-states-audit.md` inventories explain coverage. These run through the
functional commands above; screenshots cover representative settled empty/error
states, not every loading transition.

PRs #260/#263 add `theme.spec.ts` functional checks for theme selection,
persistence, system preference and responsive access. They complement the
specific dark screenshots/axe widths listed above; they do not establish every
screen at every theme/width.

PR #259 adds `admin-ui/scripts/check-bundle-budget.mjs` and `admin-ui/scripts/bundle-budget.json`
(admin) and `pilot-showcase/scripts/check-bundle-budget.mjs` and
`pilot-showcase/scripts/bundle-budget.json` (showcase). After `npm run build` (or admin `npm run package:candidate`),
run `npm run check:bundle` in each package. CI uses the same command and checks
the packaged showcase directory during integration packaging. Logs show per-chunk
and aggregate raw/gzip initial JS (entry chunk and its static imports), total JS
(including lazy chunks/workers) and CSS, plus the load of every lazy route (`routeJS`)
and the largest lazy chunk (`chunkJS`, warning above 150000 bytes raw: explain it in
the PR). Admin limits (decision D-14): initial JS at most 300000 bytes raw, never
raised; total JS and CSS are measured value plus 25 percent until the last blocked
change merges, then plus 10 percent. An exceeded budget or missing build
manifest/assets fails. These are size
gates, not measured load-time/Core Web Vitals guarantees, and need no viewport
or theme matrix. Do not raise budgets to conceal a regression.

## Linux baseline bootstrap and intentional refresh

See [Linux visual baselines](visual-baselines.md) for the read-only workflow and
helper. Never increase thresholds or refresh images to conceal token drift.

Historical first bootstrap used, in the matching Ubuntu job, only the new visual
suite with `npm run test:visual -- --update-snapshots=missing`; downloaded the
baseline artifact, reviewed/committed PNGs and restored strict comparison before
acceptance. This is not a fallback for a removed baseline in normal CI.

For an intentional rendering change:

1. Push the intended source change and dispatch the Linux refresh:
   `scripts/visual-baselines.sh admin-ui BRANCH` (or `pilot-showcase`,
   `web-quality`, `all`). Alternatively:
   `gh workflow run visual-baselines.yaml --ref BRANCH -f ref=BRANCH -f project=admin-ui`.
2. Wait for the exact run. The workflow uses `--update-snapshots=all` and uploads
   `visual-baselines-PROJECT` with repository-relative paths; normal CI stays strict.
   Manual download: `gh run download RUN_ID -n visual-baselines-admin-ui -D /tmp/visual-baselines`.
   Copy only the relevant repository-relative PNGs into this checkout.
3. Inspect before/after images and `git diff --stat`; retain only the affected
   references. Restore unrelated updates and remove obsolete references only
   when their capture was intentionally removed. Record the run ID and concrete
   before/after reasoning in the PR.
4. Commit Linux PNGs with the intended change, then obtain a strict passing run
   at every covered width. Do not commit local macOS PNGs.

Original bootstrap/strict evidence is recorded in PRs #252 (admin), #248
(showcase), #249 (customer), #257 (editor stabilization), #260/#263 (themes).

## Shared token generation, delivery and rollback

Source: `design-tokens/tokens.json`; inventory and supported subset:
`design-tokens/INVENTORY.md`, `design-tokens/README.md`. From the repository root:

```sh
node design-tokens/build.mjs
node design-tokens/build.mjs --check
node --test design-tokens/build.test.mjs
```

Commit the source and all generated outputs together:

- `design-tokens/dist/tokens.css` and `design-tokens/dist/tokens.ts`;
- `design-tokens/dist/admin-ui.css` and `design-tokens/dist/pilot-showcase.css`;
- `backend/indooro_server/src/main/resources/META-INF/resources/design-tokens/tokens.css`;
- `swift/indooro-EinkaeuferFinal/indooroApp/DesignSystem/IndooroTokens.swift`.

DTCG leaves use explicit `$type`/`$value`, whole-token aliases, typed sRGB
components/alpha, px/rem dimensions, font-family arrays and shadow composites.
Token path `color.brand.primary` becomes `--ind-color-brand-primary`. CSS retains
aliases; TypeScript resolves CSS strings for consumers such as Three.js. Units
remain px/rem to preserve browser root-font behavior. App stylesheets contain
referenced tokens and their dependency closure; regenerate after changing token
references, too. Missing references, cycles, invalid values/types and flattened
name collisions fail generation before replacing outputs. `--check` compares
all outputs without modifying them; CI's `contract` runs generator tests/check.

Web dark values use `$extensions["indooro.dark"]`; CSS generates explicit
`[data-theme=dark]` and system dark overrides for roots without explicit light.
`indooro.web-only` excludes new web aliases from Swift. Admin/showcase import
their generated CSS in their entry points, using existing application variables
as adapters. **Customer/landing only have the served CSS copy available; their
HTML/CSS has not adopted it.**

Swift emits `IndooroTokens.Color`, `.Spacing`, `.Radius`: sRGB and alpha are
preserved; px maps 1:1 to points for the exact migrated values. Hyphen-separated
path segments become camelCase; leading numbers receive `value` (for example
`space.8px` → `IndooroTokens.Spacing.value8px`). Swift collisions fail generation.
Browser-relative rem values, fonts, shadows and z-index are omitted. Swift has
no generated dynamic light/dark mapping. Canonical views use selected constants;
`MCindooroAppTests/IndooroTokensTests.swift` checks source parity. Token changes trigger
`ios.yaml` compilation/tests; audits remain nightly/on demand, not token PR gates.

Deliver changes through normal web packaging and the canonical iOS application
build. **No production infrastructure deployment is required for tokens.** This
verification task requires no production deployment. To roll back, revert the
source/consumer change, regenerate and commit every affected output together,
run `--check`, consumer builds and strict gates. Do not edit generated files
manually or replace approved references to hide conversion errors. iOS parity
still needs same-simulator before/after captures in light/dark and representative
Dynamic Type sizes (task 3.7).

## iOS audit workflow and manual verification

The dedicated `.github/workflows/ios-a11y-audit.yaml` runs nightly at 02:30 UTC
and on demand:

```sh
gh workflow run ios-a11y-audit.yaml -f ref=BRANCH
gh run list --workflow ios-a11y-audit.yaml
gh run view RUN_ID
gh run download RUN_ID -n ios-a11y-audit -D /tmp/ios-a11y-audit
```

The workflow selects an available iPhone simulator on `macos-latest`, starts
`scripts/dev/mock_mobile_api.py` with `MOCK_DATASET=ui-test-store` on port 18090,
and runs the following command (substitute an installed simulator name):

```sh
xcodebuild test \
  -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj \
  -scheme MCindooroApp \
  -destination 'platform=iOS Simulator,name=AVAILABLE_IPHONE' \
  -only-testing:MCindooroAppUITests/AccessibilityAuditUITests \
  -resultBundlePath /tmp/a11y-audit.xcresult \
  -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO
```

Locally start the same mock first;
use an installed audit-capable simulator/runtime. `UITestSupport` launches with
`-uiTesting`, empty lists and a deterministic onboarding state, avoiding live
services, BLE and location prompts.

Current audit methods cover Start, store map, product search in Planung,
shopping list in Einkaufen, settings dialog and onboarding. They do not audit
Rezepte or an active shopping tour. Audit findings fail the run; `.xcresult`
and logs are retained as `ios-a11y-audit` for 14 days with a step summary.
Inspect results in Xcode and record the actual runtime/destination before
comparing cycles. `ios.yaml` skips only `AccessibilityAuditUITests` in PR
swift-tests, retaining other tests. Task 2.8 remains separate audit triage;
PR #261 was still unmerged when main was verified, despite the handoff table.

Manual checks remain necessary:

- Keyboard: traverse menus, tabs, dialogs and editor; verify visible focus,
  logical order, Escape/return focus, and map operation without a pointer.
- VoiceOver: verify German names, roles, announcements, dialog focus, search
  results, list updates and map alternatives on web and the canonical iOS app.
- Dynamic Type: inspect default and accessibility sizes on the same simulator,
  light/dark, including search, settings, onboarding and map overlays; check
  wrapping, clipping, reachability and intentional map label caps.

Fixtures cannot establish production-data behavior, live authorization,
permission/BLE handling, canvas semantics, full WCAG conformance or native
screen-reader usability. Automated green results do not close those checks.
