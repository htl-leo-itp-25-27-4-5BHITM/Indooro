## 0. Preconditions

- [ ] 0.1 `git fetch origin && git switch -c eng/split-admin-ui-bundle-by-route origin/eng/integration`; confirm no other `admin-ui` lane change is `in-progress` (`docs/engineering/backlog.yaml`).
- [ ] 0.2 Record the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run build && npm run check:bundle`; quote the three `**` lines in the PR (planners measured 399851 / 634615 / 93831 raw on 2026-12-06, twice; the numbers on the current base replace them).
- [ ] 0.3 Read `docs/engineering/backlog.yaml` `team_decisions` TD-17. If an answer exists, the "Decision TD-17" section of `design.md` names it; use it in group 5. If not, groups 1 to 4 are done and group 5 stays open.

## 1. Tests first: gate module

- [ ] 1.1 Create `admin-ui/src/bundleGate.test.ts` (node:test) with a synthetic manifest (one entry, two dynamic pages, one shared lazy chunk, one worker) and fixed sizes: expected `initialJS`, `routeJS` per page, `chunkJS`, `totalJS`; case "chunk imported only from a lazy chunk" (not a route); case "missing manifest import throws"; case "limit exceeded returns exit 1 verdict naming the metric". Expected to fail until 2.1.
- [ ] 1.2 Add `admin-ui/scripts/bundle-gate.d.mts` with the exported types so `npm run typecheck` accepts the import from `src/`.

## 2. Gate script

- [ ] 2.1 Create `admin-ui/scripts/bundle-gate.mjs` exporting `computeSets(manifest)`, `measure(manifest, sizes)`, `verdicts(measured, budgets)` (pure, no file access); `check-bundle-budget.mjs` keeps reading files, printing the existing table and calls these functions. Output format of the existing rows and `initialJS` / `totalJS` / `css` lines stays identical.
- [ ] 2.2 Add `routeJS` (entry set plus page chunk plus static imports, each file once, one row per route) and `chunkJS` (largest non-initial, non-worker JS file, row names the file); both read from `bundle-budget.json` only when the key exists.
- [ ] 2.3 Run `cd admin-ui && npm test` until `bundleGate.test.ts` is green; `npm run typecheck && npm run lint`.

## 3. Lazy routes

- [ ] 3.1 Write `admin-ui/tests/browser/lazy-routes.spec.ts` (fixture API as in `beacons.spec.ts`): open `/admin/next/beacons/`, `/admin/next/products/`, `/admin/next/stores/detail?...` directly, expect exactly one `h1` with the page heading after load and no console errors. Expected to pass before and after (regression guard).
- [ ] 3.2 In `admin-ui/src/main.tsx` replace the twelve eager imports (`Dashboard`, `StoresPage`, `StoreDetailPage`, `ReadinessPage`, `RegionsPage`, `StoreCreatePage`, `BeaconsPage`, `DiagnosticsPage`, `ProductsPage`, `CategoriesPage`, `SearchIndexPage`, `AccessAssignmentsPage`) by `lazy(...)` like the existing four. Keep `ForbiddenIdentity` and all CSS imports as they are. Do not edit any page file.
- [ ] 3.3 `cd admin-ui && npm run build && npm run check:bundle`: record initial, route, chunk, total and css values in the PR (planner experiment: 243972 / 76532 initial, 640876 / 216170 total).
- [ ] 3.4 `cd admin-ui && npm run test:browser` (functional and a11y projects). Fix timing only inside new code; a failing existing spec is reported in the PR with the reason ("Found, not fixed" if it is `page-states.spec.ts` timing, see EP-93), not weakened.
- [ ] 3.5 `cd admin-ui && npm run test:visual`. Expected: no baseline change. If a screenshot differs, do not regenerate; list the differing tests in the PR and tag the next task.
- [ ] 3.6 `(Mensch: Baselines prüfen)` Only if 3.5 shows differences: review the new screenshots and approve or fix the cause. Not ticked by the routine.

## 4. Tighten the entry budget

- [ ] 4.1 In `admin-ui/scripts/bundle-budget.json` set `initialJS` to the value measured in 3.3 plus at most 5 percent (planner proposal 251000 / 79000); add `routeJS` and `chunkJS` with measured value plus at most 5 percent (proposal 410000 / 135000 and 125000 / 44000); leave `css` untouched; `totalJS` is handled in 5.1. Write the measured numbers, command and date into the PR and into `design.md` section 2 and 3.
- [ ] 4.2 Update the gate paragraph of `docs/ui-quality-gates.md`: three new metrics, `initialJS` tightened, "budgets are not raised" kept, pointer to TD-17.

## 5. Gate definition (team decision TD-17)

- [ ] 5.1 Apply the proposed definition (alternative A): in `bundle-gate.mjs` and `check-bundle-budget.mjs` `totalJS` is printed without verdict; remove `totalJS` from `bundle-budget.json` limits (key optional); extend `bundleGate.test.ts` ("total grows, entry and routes within limits: exit 0"); update `docs/ui-quality-gates.md`.
- [ ] 5.2 `(Mensch: Gate-Definition bestätigen)` The team confirms alternative A or chooses B or C of `design.md` section 5 and writes answer, numbers and measurement under "Decision TD-17". Not ticked by the routine; the PR is not merged before it. If B or C: a follow-up commit changes 5.1 accordingly.
- [ ] 5.3 After 5.2: on every one of the seven blocked branches (EP-19, EP-22, EP-23, EP-44, EP-48, EP-52, EP-55, in this order) merge `origin/eng/integration` (no rebase), record the `check:bundle` result in its PR; EP-23 and EP-48 also state the `css` value (design open question 4).

## 6. Verification

- [ ] 6.1 `cd admin-ui && npm ci --no-audit --no-fund && npm run typecheck && npm run lint && npm test && npm run build && npm run check:bundle`: exit 0 with alternative A (5.1); the PR stays draft until 5.2.
- [ ] 6.2 `cd admin-ui && npm run test:browser && npm run test:visual`.
- [ ] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate split-admin-ui-bundle-by-route --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 6.4 Run `/opsx:verify` equivalent: every requirement of `specs/admin-ui-bundle-gate/spec.md` has a test or a command above; list them in the PR. The scenario "Budget file is edited upwards" is a review rule without an automated test; state in the PR that `git diff origin/eng/integration -- admin-ui/scripts/bundle-budget.json` shows no raised `initialJS` value.
