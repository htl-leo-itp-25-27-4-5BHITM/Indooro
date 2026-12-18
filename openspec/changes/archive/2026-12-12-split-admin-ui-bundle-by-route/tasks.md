## 0. Preconditions

- [x] 0.1 `git fetch origin && git switch -c eng/split-admin-ui-bundle-by-route origin/eng/integration`; confirm no other `admin-ui` lane change is `in-progress` (`docs/engineering/backlog.yaml`).
- [x] 0.2 Record the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run build && npm run check:bundle`; quote the three `**` lines in the PR (planner measured 399851 / 634615 / 93831 raw on 2026-12-06; the numbers on the current base replace them).
- [x] 0.3 TD-17 is closed by decision D-14 (`docs/engineering/CLOUD-ROUTINE.md` 3d): `initialJS` at most 300000 raw (never raised), `totalJS` and `css` = measured + 25 percent rounded up to 5000 until the last blocked change merges, lazy chunk above 150000 raw needs a PR note.

## 1. Tests first: gate module

- [x] 1.1 Create `admin-ui/src/bundleGate.test.ts` (node:test) with a synthetic manifest (one entry, two dynamic pages, one shared lazy chunk, one worker) and fixed sizes: expected `initialJS`, `routeJS` per page, `chunkJS`, `totalJS`; case "chunk imported only from a lazy chunk" (not a route); case "missing manifest import throws"; case "limit exceeded returns exit 1 verdict naming the metric". Expected to fail until 2.1.
- [x] 1.2 Add `admin-ui/scripts/bundle-gate.d.mts` with the exported types so `npm run typecheck` accepts the import from `src/`.

## 2. Gate script

- [x] 2.1 Create `admin-ui/scripts/bundle-gate.mjs` exporting `computeSets(manifest)`, `measure(manifest, sizes)`, `verdicts(measured, budgets)` (pure, no file access); `check-bundle-budget.mjs` keeps reading files, printing the existing table and calls these functions. Output format of the existing rows and `initialJS` / `totalJS` / `css` lines stays identical.
- [x] 2.2 Add `routeJS` (entry set plus page chunk plus static imports, each file once, one row per route) and `chunkJS` (largest non-initial, non-worker JS file, row names the file); both read from `bundle-budget.json` only when the key exists.
- [x] 2.3 Run `cd admin-ui && npm test` until `bundleGate.test.ts` is green; `npm run typecheck && npm run lint`.

## 3. Lazy routes

- [x] 3.1 Write `admin-ui/tests/browser/lazy-routes.spec.ts` (fixture API as in `beacons.spec.ts`): open `/admin/next/beacons/`, `/admin/next/products/`, `/admin/next/stores/detail?...` directly, expect exactly one `h1` with the page heading after load and no console errors. Expected to pass before and after (regression guard).
- [x] 3.2 In `admin-ui/src/main.tsx` replace the twelve eager imports (`Dashboard`, `StoresPage`, `StoreDetailPage`, `ReadinessPage`, `RegionsPage`, `StoreCreatePage`, `BeaconsPage`, `DiagnosticsPage`, `ProductsPage`, `CategoriesPage`, `SearchIndexPage`, `AccessAssignmentsPage`) by `lazy(...)` like the existing four. Keep `ForbiddenIdentity` and all CSS imports as they are. Do not edit any page file.
- [x] 3.3 `cd admin-ui && npm run build && npm run check:bundle`: record initial, route, chunk, total and css values in the PR (planner experiment: 243972 / 76532 initial, 640876 / 216170 total).
- [x] 3.4 `cd admin-ui && npm run test:browser` (functional and a11y projects). Fix timing only inside new code; a failing existing spec is reported in the PR with the reason ("Found, not fixed" if it is `page-states.spec.ts` timing, see EP-93), not weakened. _Independent review 2026-12-06: functional+a11y 402 passed, 0 failed (page-states fixed by waiting for the lazy page h1, assertions unchanged)._
- [x] 3.5 `cd admin-ui && npm run test:visual`. Expected: no baseline change. If a screenshot differs, do not regenerate; list the differing tests in the PR and tag the next task. _CI admin-ui-browser on 947114d2 (PR #413): functional 402 passed; visual 11 failed, exactly the 11 pre-existing failures on eng/integration (products, layout-editor; course check 2026-12-06, D-10), no new difference; no baseline regenerated._
- [ ] 3.6 `(Mensch: Baselines prüfen)` Only if 3.5 shows differences: review the new screenshots and approve or fix the cause. Not ticked by the routine.

## 4. Tighten the entry budget

- [x] 4.1 In `admin-ui/scripts/bundle-budget.json` set `initialJS` to 300000 raw (D-14; gzip 100000, below the former 125550), `totalJS` and `css` to the value measured in 3.3 plus 25 percent rounded up to 5000 (805000 / 275000 and 120000 / 20000). `routeJS` is reported per route, `chunkJS` warns above 150000 raw; neither has a limit key. Numbers, command and date are in the PR and in `design.md` "Decision D-14".
- [x] 4.2 Update the gate paragraph of `docs/ui-quality-gates.md`: per-route and per-chunk output, `initialJS` limit, D-14 rule for `totalJS` and `css`, "budgets are not raised" kept.

## 5. Gate definition (decision D-14, replaces the team question TD-17)

- [x] 5.1 Gate definition decided by D-14 (2026-12-06); recorded in `design.md` "Decision D-14".
- [x] 5.2 Apply the D-14 rule in `bundle-budget.json`, `bundle-gate.mjs` (chunk warning) and the tests; update `docs/ui-quality-gates.md`.
- [ ] 5.3 (Mensch: offen beim Abschluss) After this change is merged: on every one of the seven blocked branches (EP-19, EP-22, EP-23, EP-44, EP-48, EP-52, EP-55) record the rebased `check:bundle` result in the PR; EP-23 and EP-48 also state the `css` value (design open question 4). The PR that merges the last of the seven resets `totalJS` and `css` to measured + 10 percent rounded up to 5000 (D-14).

## 6. Verification

- [x] 6.1 `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm run lint && npm test && npm run build && npm run check:bundle`: exit 0.
- [x] 6.2 `cd admin-ui && npm run test:browser && npm run test:visual`. _See 3.5 (CI run on PR #413)._
- [x] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate split-admin-ui-bundle-by-route --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [x] 6.4 Run `/opsx:verify` equivalent: every requirement of `specs/admin-ui-bundle-gate/spec.md` has a test or a command above; list them in the PR. The scenario "Budget file is edited upwards" is a review rule without an automated test; state in the PR that `git diff origin/eng/integration -- admin-ui/scripts/bundle-budget.json` shows no raised `initialJS` value.
