## Why

`npm run check:bundle` gates `initialJS`, `totalJS`, `css` and `chunkJS` (`admin-ui/scripts/bundle-budget.json`), but not `routeJS`. The gate logic supports it (`admin-ui/scripts/bundle-gate.mjs`: `OPTIONAL = ["routeJS", "chunkJS"]`, check in `verdicts`, spec requirement "Lazy chunks and routes have their own limits" of EP-100), and `check-bundle-budget.mjs` prints one `routeJS` line per page. The committed budget file has no `routeJS` key, so the check is skipped and growth of a whole route never fails the gate. Two scenario-matrix rows are `partial` for this reason (`docs/engineering/routine/SCENARIO-MATRIX.md`: EP-100 "One route grows", EP-111 "Route sizes are compared", which was a one-time measurement in a PR).

Cloud measurement 2026-12-07 (not a team measurement; `cd admin-ui && npm ci && npm run build && npm run check:bundle` on `eng/integration`): `initialJS` 244935 raw / 77113 gzip, `totalJS` 750965 / 259086, `css` 100915 / 15108, largest lazy chunk `assets/editor-import-*.js` 57697 / 20962. Per route (initial set plus the page chunk and its static imports): 17 routes from 249613 raw (`StoreCreatePage`) to 363773 raw (`EditorRoute`), 301968 for `ProductsPage`. Most routes sit 5 to 30 KB above the initial set; today a page can grow by the whole room up to `totalJS` (805000) without any gate noticing.

The other half of the idea, "no lazy chunk above 150000 bytes raw" (D-14, `CLOUD-ROUTINE.md` 3d), is already enforced harder: `chunkJS` is 120000 raw / 25000 gzip (EP-111) and fails, and `CHUNK_WARN_RAW` 150000 only warns above that. That part is out of this change.

## What Changes

- Add `routeJS` to `admin-ui/scripts/bundle-budget.json`: a ceiling `raw`/`gzip` for every route, plus a table `routes` with one limit per page module (manifest key, e.g. `src/ProductsPage.tsx`). Each number is the measured value plus 10 percent, rounded up to the next 5000 bytes (D-14 rule for totals, also used for EP-88's group); the numbers are re-measured when the change is implemented.
- Extend `verdicts` in `admin-ui/scripts/bundle-gate.mjs` so that a per-route entry overrides the ceiling for that route, a route without an entry is checked against the ceiling and produces a warning ("no own limit"), and an entry for a route that is not in the build produces a warning (never a failure). Violations keep the existing message `routeJS.<metric>: <size> exceeds budget <limit> bytes (route <key>)`.
- Tests: `admin-ui/src/bundleGate.test.ts` gets cases for the override, the fallback and the stale entry, and a real-file case that reads the committed `bundle-budget.json` and fails when one route key of a synthetic measurement exceeds its committed limit by one byte; `admin-ui/src/bundleGateCli.test.ts` guard test learns the nested `routes` object and pins the ceiling so that a raise fails until a TD id is named.
- Update the two `SCENARIO-MATRIX.md` rows only if the matrix support agent has not (not part of the code tasks; listed as a follow-up in the PR).
- `initialJS` is not touched (D-14). `totalJS`, `css` and `chunkJS` are not touched.

## Capabilities

### New Capabilities
- (none)

### Modified Capabilities
- `admin-ui-bundle-gate`: defined by the unarchived change `split-admin-ui-bundle-by-route` (EP-100) and extended by `split-editor-shared-contracts-chunk` (EP-111); it is not yet in `openspec/specs/`, so this change ADDS one requirement to it (same practice as EP-111).

## Impact

- Files: `admin-ui/scripts/bundle-budget.json`, `admin-ui/scripts/bundle-gate.mjs`, `admin-ui/scripts/bundle-gate.d.mts` (only if the verdict type changes; it does not), `admin-ui/src/bundleGate.test.ts`, `admin-ui/src/bundleGateCli.test.ts`. No page source, no Vite config, no workflow file (CI already runs `npm run check:bundle`: `.github/workflows/ci.yaml`).
- Shared gate: `bundle-budget.json` is read by every admin-ui change (every page or editor PR runs `check:bundle`). After this change a PR that grows one route beyond its limit fails CI. A legitimate growth is a team decision under D-14 / `CLOUD-ROUTINE.md` 3d: the PR names a TD id and raises exactly the one route entry (never the ceiling above the pinned value, never `initialJS`); the routine does not raise a number on its own. A new page adds its own entry in the PR that adds the page, at its measured size plus 10 percent.
- Dependencies: EP-100 and EP-111 (merged, `routeJS` logic and chunk groups exist). Soft: EP-112 (merged). Open admin-ui and editor changes (for example EP-23, EP-44, EP-48, EP-52, EP-55) can move route sizes before this merges; the implementer re-measures and uses the larger value.
- Cloud class 1 (build, unit and CLI tests run on Linux).
- NOT in this change: `pilot-showcase/scripts/check-bundle-budget.mjs` (a separate gate with its own budget), a per-chunk gate (exists as `chunkJS`), the 150000 warning (stays a warning), a limit on the page's own bytes without the initial set (open question 1 of the design), `totalJS`/`css` values, visual baselines, any change to what a route loads.
