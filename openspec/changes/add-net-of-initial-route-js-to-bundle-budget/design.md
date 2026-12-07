## Context

`admin-ui/scripts/bundle-gate.mjs` has pure functions: `computeSets(manifest)` returns `{ initial, routes }` (`routes[key]` is a Set of files that already contains `initial`), `measure(manifest, sizes)` sums them into `initialJS`, `totalJS`, `css`, `routeJS`, `chunkJS`, `verdicts(measured, budgets)` compares with `bundle-budget.json`. EP-142 (PR #564, open) adds `routeJS.routes` (one limit per manifest key), a warning for a route without entry, a warning for a stale entry, and `Invalid budget: routeJS.routes.<key>.<metric>`. This change builds on that code; the implementer reads the merged version first.

### Cloud measurement 2026-12-07 (not a team measurement)

Command: `cd admin-ui && npm ci && npm run build && npm run check:bundle` in a scratch worktree of `origin/eng/limit-admin-ui-route-js-in-bundle-budget` (EP-142 branch; it changes only the budget file, the gate and tests, so the bundle equals `eng/integration`), 2026-12-07. Initial set: 244935 raw / 77113 gzip. Own = route value minus initial set, per metric (gzip is the sum of per-file gzip sizes, the same unit as `routeJS`). Limit = own plus 10 percent, rounded up to the next 1000 below 50000, to the next 5000 from 50000 (proposed rule, D1). "Old rule" is the D-14 5000 rounding applied to the same own value, shown only to justify D1.

| Route (manifest key) | own raw | own gzip | limit raw | limit gzip | old rule raw | old rule gzip |
|---|---:|---:|---:|---:|---:|---:|
| src/StoreCreatePage.tsx | 4678 | 2082 | 6000 | 3000 | 10000 | 5000 |
| src/DiagnosticsPage.tsx | 5239 | 2256 | 6000 | 3000 | 10000 | 5000 |
| src/Dashboard.tsx | 5413 | 2038 | 6000 | 3000 | 10000 | 5000 |
| src/StoresPage.tsx | 7583 | 3033 | 9000 | 4000 | 10000 | 5000 |
| src/SearchIndexPage.tsx | 9457 | 3638 | 11000 | 5000 | 15000 | 5000 |
| src/RegionsPage.tsx | 10265 | 3851 | 12000 | 5000 | 15000 | 5000 |
| src/CategoriesPage.tsx | 10537 | 4233 | 12000 | 5000 | 15000 | 5000 |
| src/AccessAssignmentsPage.tsx | 11535 | 4814 | 13000 | 6000 | 15000 | 10000 |
| src/ReadinessPage.tsx | 15765 | 5767 | 18000 | 7000 | 20000 | 10000 |
| src/OffersPage.tsx | 17161 | 6850 | 19000 | 8000 | 20000 | 10000 |
| src/BeaconsPage.tsx | 25715 | 8693 | 29000 | 10000 | 30000 | 10000 |
| src/StoreDetailPage.tsx | 29234 | 9826 | 33000 | 11000 | 35000 | 15000 |
| src/RecipesPage.tsx | 32501 | 10281 | 36000 | 12000 | 40000 | 15000 |
| src/AnchorPrintPage.tsx | 41941 | 15947 | 47000 | 18000 | 50000 | 20000 |
| src/ProductsPage.tsx | 57033 | 18799 | 65000 | 21000 | 65000 | 25000 |
| src/LegacyEditorRoute.tsx | 108471 | 38534 | 120000 | 43000 | 120000 | 45000 |
| src/EditorRoute.tsx | 118838 | 42018 | 135000 | 47000 | 135000 | 50000 |

Ceiling for a route without an entry: the largest limit, 135000 raw / 47000 gzip. If the implementer's re-measurement gives a larger maximum, ceiling, pin test and spec number change together and the PR says so. Headroom with the proposed rule is 587 to 16162 bytes raw (smallest: `Dashboard` 587, `DiagnosticsPage` 761); with the D-14 rounding (5000) `Dashboard` would get 4587 bytes, 85 percent of its own size, and the nine smallest pages 4600 to 9000. The new group catches a 30 KB import into any page up to `RecipesPage` and a 15 KB import into any page up to `BeaconsPage`.

## Goals / Non-Goals

Goals: growth of the own bytes of one route beyond measured plus 10 percent fails `npm run check:bundle` and names the route and the group; growth of the initial set alone fails only `initialJS` and the whole-route `routeJS`, never `routeOwnJS`; no raise of any existing number; every number names its measurement (lesson 11).

Non-Goals: removing or changing `routeJS`; changing the D-14 numbers or formula for `initialJS`, `totalJS`, `css`; a gate on the gzip of the real concatenated route (sum of file gzip is the unit used everywhere here); automatic generation of limits.

## Decisions

### D1. Rounding rule for small numbers (delegated, taken, to confirm)

`limit = ceil(measured * 1.1)` rounded up to the next 1000 when measured is below 50000, to the next 5000 when measured is 50000 or more. Alternative A: D-14 as is (5000): limits 10000 to 20000 for the nine smallest routes, 4600 to 9000 bytes of headroom, the group would hardly be tighter than needed to hide a 5 KB growth. Alternative B: a percentage only, no rounding: limits change with every rebuild by a few bytes and PRs would fight over numbers; rounding exists to make a limit stable. Alternative C: block until the team answers (status `blocked-team`): rejected under lesson 12; the rule changes only the numbers of a new optional group and raises nothing. Chosen: 1000 below 50000, 5000 above; the switch at 50000 keeps the big editor numbers on the D-14 grid. The rule is a function of the measured value only, stated in the spec, and the implementer computes it with the helper in task 3.1 (not by hand).

### D2. A second group, `routeJS` unchanged

`routeJS` stays the whole-route figure (what a user downloads when opening the page cold; EP-142). `routeOwnJS` is added beside it: `routeOwnJS: { raw, gzip, routes?: { "<manifest key>": { raw, gzip } } }`, same shape, same verdict rules as `routeJS` (EP-142 D2: entry overrides ceiling, missing entry warns, stale entry warns, invalid entry throws `Invalid budget: routeOwnJS.routes.<key>.<metric>`). The group is optional, so the existing test "routeJS and chunkJS limits are optional" stays valid. Alternative: replace `routeJS` by `routeOwnJS`: rejected, the whole-route figure is what the matrix rows (EP-100 "One route grows", EP-111) are written against and a cold load does download the initial set.

### D3. Computation

In `measure()`: for each route key, `own = sum([...files].filter((file) => !initial.has(file)), sizes)`. `computeSets` is unchanged; `initial` and `routes[key]` are already there. A route whose page chunk is already initial is not a route (existing `continue` in `computeSets`). Invariant used in a test: `routeOwnJS[key] + initialJS == routeJS[key]` for raw and gzip.

### D4. Output

`check-bundle-budget.mjs` prints one line per route `| routeOwnJS <key> (<n> own files) | raw | gzip | |` after the `routeJS` lines. Violations: `routeOwnJS.raw: <size> exceeds budget <limit> bytes (route <key>)`.

### D5. Raising later and the pin

A raise of one `routeOwnJS.routes` entry is a team decision (D-14: every later raise is a team decision); the PR names a TD id. The ceiling is pinned in `bundleGateCli.test.ts` like `initialJS` and EP-142's ceiling: raw at most 135000, gzip at most 47000, a raise fails the test until a TD id is cited. A new page adds its own entry in the PR that adds the page, measured plus 10 percent by the D1 rule.

## Risks

- Tight limits (587 bytes headroom for `Dashboard`) cause a failing PR for a legitimate 1 KB change. That is the purpose; the PR then names a TD id. Mitigation: D1 gives at least 587 bytes and the failure message names the route and the limit.
- Build noise: the same source gives the same bytes only for the same dependency lockfile and Node/Vite version. `npm ci` and the pinned CI image make it stable; if a dependency bump moves a small page by a few hundred bytes the 10 percent plus rounding absorbs it for pages above about 6 KB, not for `Dashboard`. Accepted and listed under open questions.
- Two similar groups: a reader may confuse them. Mitigation: header comment in `bundle-gate.mjs` and distinct message prefixes.
- EP-142 not merged: tasks 0.1 stops if `routeJS.routes` handling is absent.

## Migration

None. Optional JSON key; only `check-bundle-budget.mjs`, `bundle-gate.mjs` and the two test files read the file (`grep -rn bundle-budget admin-ui` to confirm).

## Decisions to confirm by the team

1. Rounding rule for small numbers (D1): plus 10 percent, rounded up to the next 1000 below 50000 and to the next 5000 from 50000. Taken by the planner under lesson 12 (the owner delegated bundle numbers on 2026-12-06); listed for confirmation before `main`. If the team prefers 5000 everywhere or another step, only the table and the helper change.
2. Whether `routeOwnJS` becomes a second hard gate beside `routeJS` (this change) or later replaces it once the team trusts it.
3. Whether a page without an entry should fail instead of warn (carried over from EP-142 open question 2).
4. Whether a lockfile or Vite bump may re-measure and lower or re-round small limits in one PR without a TD id when no number rises.
