## Why

Seven finished changes (EP-19 #369, EP-22 #366, EP-23 #370, EP-44 #379, EP-48 #371, EP-52 #381, EP-55 #376) wait because the Admin UI bundle gate `cd admin-ui && npm run check:bundle` reports `totalJS.raw` above 635000. Owner decision D-12 (`docs/engineering/routine/ORCHESTRATOR-DECISIONS.md`, `CLOUD-ROUTINE.md` 3d): the budget is not raised; this change goes first in the `admin-ui` lane.

Evidence (measured 2026-12-06 on `eng/integration` a0e2645e, Node from the session, `cd admin-ui && npm ci --no-audit --no-fund && npm run build && npm run check:bundle`):

- Gate: `admin-ui/scripts/check-bundle-budget.mjs` with `admin-ui/scripts/bundle-budget.json` counts three groups: `initialJS` (entry chunk and its static imports from `dist/.vite/manifest.json`), `totalJS` (every emitted `.js` file once, including lazy chunks and the three workers), `css`. Budgets: initialJS 425814 raw / 125550 gzip, totalJS 635000 / 202000, css 94019 / 15448.
- Measured: initialJS 399851 raw / 118113 gzip, totalJS 634615 / 201666 (headroom 385 B raw, 334 B gzip), css 93831 / 14240.
- `admin-ui/src/main.tsx` lazy-loads only `EditorRoute`, `LegacyEditorRoute`, `RecipesPage`, `AnchorPrintPage`. Twelve route modules are still imported eagerly: `Dashboard`, `StoresPage`, `StoreDetailPage`, `ReadinessPage`, `RegionsPage`, `StoreCreatePage`, `BeaconsPage`, `DiagnosticsPage`, `ProductsPage`, `CategoriesPage`, `SearchIndexPage`, `AccessAssignmentsPage`. The entry chunk `index-*.js` is 177956 B raw (react-vendor 221779 B is separate but also initial).
- Splitting alone cannot pass `totalJS`: a throw-away experiment (not committed) that made all twelve pages lazy measured initialJS 243972 / 76532 (-155879 raw, -41581 gzip) but totalJS 640876 / 216170 (+6261 raw, +14504 gzip), because every chunk adds wrapper code and loses gzip context. Partial splits: only `ProductsPage` 635325 / 203459; `BeaconsPage` + `StoreDetailPage` + `ProductsPage` 636102 / 206514; six large pages 637781 / 210668. Every variant fails the unchanged `totalJS` budget, also on a branch that adds nothing else.
- The seven blocked PRs add roughly +36 kB raw (six reviewed ones, per `docs/engineering/routine/HUMAN-TODO.md`) plus about 2.7 kB (EP-44) and 6.3 kB (EP-66 #385). No code cut in the pages can absorb that.

## What Changes

- `admin-ui/src/main.tsx`: the twelve remaining route modules become `React.lazy` imports behind the existing `Suspense`; entry chunk shrinks to the shell (masthead, navigation, access check, route switch).
- Gate script: `check-bundle-budget.mjs` is split into a pure, testable module (`bundle-gate.mjs`) plus the CLI; it additionally reports and checks `chunkJS` (largest single non-entry chunk) and `routeJS` (entry plus the chunks one route needs, taken from the manifest). `bundle-budget.json` gets the new keys.
- `initialJS` is tightened to the new measured value plus a small stated margin (never raised): 251000 raw / 79000 gzip (measured 243972 / 76532, margin about 3 percent, a guess to be replaced by the first measurement on merge).
- New gate definition proposed and shipped in the PR: alternative A of `design.md` section 5 (`totalJS` reported only, entry, route, chunk and css limits hard). It is team decision TD-17 with task `(Mensch: Gate-Definition bestätigen)`; the PR stays draft and is not merged before the answer. B and C are the alternatives.
- Tests: unit tests for the gate module, a Playwright check that a deep link to a lazy route still renders, and the existing browser suites as regression.

## Capabilities

### New Capabilities

- `admin-ui-bundle-gate`: what the Admin UI size gate measures, which chunks must stay out of the entry chunk, and that budgets are not raised to let work through. No permanent spec covers the gate today (it exists only in `docs/ui-quality-gates.md` since PR #259).

### Modified Capabilities

- None. `ui-quality` and `admin-dashboard` do not mention bundle budgets (grep of `openspec/specs/`).

## Impact

- Files: `admin-ui/src/main.tsx`; `admin-ui/scripts/check-bundle-budget.mjs`, new `admin-ui/scripts/bundle-gate.mjs` and `bundle-gate.d.mts`, `admin-ui/scripts/bundle-budget.json`; new `admin-ui/src/bundleGate.test.ts`; new `admin-ui/tests/browser/lazy-routes.spec.ts`; `docs/ui-quality-gates.md` (gate paragraph). No page file is edited, so no conflict with lane `catalog` (`ProductsPage.tsx`, `CatalogImport.tsx`) or lane `layout` (`BeaconsPage.tsx`): they are only imported differently.
- Shared gates named: (1) bundle budget (`npm run check:bundle`, CI step in `.github/workflows/ci.yaml` line 220, unchanged); (2) visual baselines `admin-ui/tests/browser/visual/screens.spec.ts-snapshots` (D-10: no change expected; a changed baseline only in a PR with a task `(Mensch: Baselines prüfen)`); (3) Playwright suites under `admin-ui/tests/browser/**` (functional, a11y, visual projects): a Suspense fallback ("Seite wird geladen …") now appears for every route and can change timing of tests that read the page right after navigation, notably `page-states.spec.ts` (loading state), `a11y.spec.ts` (`networkidle`) and all specs that assert on a heading.
- Dependencies: none hard. Soft with EP-19, EP-22, EP-23, EP-44, EP-48, EP-52, EP-55 (and EP-66 #385): they are blocked by this gate; after this change and TD-17 they are rebased and merged in EP order (CLOUD-ROUTINE 3d). EP-82, EP-77 (lane `admin-ui`) come after. EP-93 (`stabilise-admin-ui-browser-tests`, lane `ci`) touches `page-states.spec.ts` timing; no overlap in files except that spec, which this change only reads.
- Backend, API, contract, Flyway, dependencies: none. Cloud class 1 (all tasks run on Linux; two tasks need a person: gate decision, baseline check if baselines change).
- Not in this change: editing any page, raising any budget, `manualChunks` tuning beyond what the experiment shows, prefetching, CSS splitting (the css budget also blocks EP-23 and EP-48: open question 4 in `design.md`), service workers, the editor internals (lane `editor`).
