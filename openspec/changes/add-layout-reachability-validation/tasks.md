## 0. Preconditions

- [x] 0.1 Confirm `define-spatial-store-model` (EP-02) is merged: `ls spatial/vectors/` lists vector files, `openspec/specs/spatial-store-model/spec.md` exists or the change is archived, and Java (`StoreReadinessEvaluator`), TypeScript (`admin-ui/src/editor`) and Swift derivations pass the vectors. If not merged, stop; do not re-implement the blocking rule here. — entfällt beim Abschluss: Vorbedingung erfüllt, EP-02 ist gemergt
  - [x] 0.1a EP-02 merged into `eng/integration` (vectors under `spatial/vectors/`); Java (`SpatialModelVectorTest`) and TypeScript (`spatialModel.test.ts`) derivations added by this change pass all 46 vectors.
  - [ ] 0.1b (Lokal: macOS/Xcode) Swift derivation passes the vectors (Swift adoption of the spatial model is owned by EP-04/EP-06, see backlog lane notes).
- [x] 0.2 Record the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreReadinessEvaluatorTest,StoreReadinessResourceTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass; note results in the PR description.
- [x] 0.3 Reconcile the interface of design decision 1 (blocked mask, `anyAccessCells`, `accessCell`, entrance footprint cells) with the real EP-02 API; adapt names in this change's design and specs, not in EP-02.
- [x] 0.4 Check that `spatial/**` changes trigger the backend and admin-ui CI jobs (`.github/workflows/ci.yaml` path filters list `backend/`, `admin-ui/`, `openspec/`, not `spatial/`); if EP-02 has not added it, add `spatial/**` to the filter.
- [x] 0.5 Create branch `eng/add-layout-reachability-validation` from `main`; commit small and push often.
- [ ] 0.6 (Lokal: macOS/Xcode) Record the iOS entrance-to-shelf results on the shared vectors and require the new validator to agree. Report any mismatch before enabling enforcement.

## 1. Vectors and rule resource first

- [x] 1.1 Create `backend/indooro_server/src/main/resources/readiness/reachability-rule.json` with `minIsolatedRegionCells` 9, `minAisleWidthM` 1.0, `aisleCorridorMinLengthM` 2.0, `aisleMinGroupSubCells` 16, `subCellSizeM` 0.25, `maxCells` 1000000, `maxAisleGridAreaM2` 250000; load it with a small class next to `CoverageRule` (same pattern, fail fast on missing keys). Test: `ReachabilityRuleTest`.
- [x] 1.2 Write `spatial/vectors/reachability.json` with the 12 cases of design decision 7 (hand-built layouts of at most 30 elements, each with a one-line description), `rule` block identical to 1.1. (Note: 15 cases; the rotated-gap case was found by brute force over the EP-02 reference.)
- [x] 1.3 Java vector test `LayoutReachabilityVectorTest` reading `../../spatial/vectors/reachability.json` relative to `backend/indooro_server` (override with system property `spatial.vectors.dir`); asserts the rule block equals the resource from 1.1. Expected to fail until section 2.
- [x] 1.4 TypeScript vector test `admin-ui/src/editor/reachability.test.ts` (flat file; the `npm test` glob is `src/editor/*.test.ts`) reading the same file via `new URL("../../../spatial/vectors/reachability.json", import.meta.url)`. Expected to fail until section 3.

## 2. Backend analyzer

- [x] 2.1 Add `admin/readiness/LayoutReachabilityAnalyzer.java` (pure): component labelling by BFS (decision 2), reference set, limits, `REACHABILITY_NOT_COMPUTED`. Unit tests with the vector cases that do not need the aisle pass.
- [x] 2.2 Implement `SHELF_UNREACHABLE`, `SHELF_ACCESS_BLOCKED`, `ENTRANCE_NOT_CONNECTED`, `CHECKOUT_NOT_CONNECTED`, `WALKABLE_DISCONNECTED` exactly per design decision 3 including target-shelf severity and ordering.
- [x] 2.3 Implement the aisle-width pass (decision 4) with run-length arrays (two linear sweeps per axis, no per-cell scans) and group labelling; test the 0.6 m gap, the 2 m aisle and the rotated-polygon case.
- [x] 2.4 Property test `LayoutReachabilityPropertyTest`: 200 seeded random layouts (grid 10..60 m, 5..120 elements) compare analyzer components with a naive recursive-free flood fill written in the test; assert order independence by shuffling `elements`. (Note: implemented as `LayoutReachabilityAnalyzerTest` (random layouts vs naive flood fill, shuffling, performance, failure path), not as a class named `LayoutReachabilityPropertyTest`.)
- [x] 2.5 Performance test: generated 1000 × 1000 layout with 5000 elements finishes within the recorded budget; the 1001 × 1000 case returns `computed=false` immediately.
- [x] 2.6 Extend `ReadinessDtos`: `ReadinessFinding.location` (nullable record `FindingLocation(Double x, Double y, Bounds bounds, List<String> elementIds, String componentId)`), keep the 7-argument constructor; `ReadinessReport.reachability` (new record) with a constructor overload that keeps existing call sites compiling. Update `StoreReadinessEvaluator.evaluate` to call the analyzer, passing `targetShelfIds` from `hit[]`.
- [x] 2.7 Run `LayoutReachabilityVectorTest` until green; run the whole `mvn -B test`.

## 3. Save and activation responses

- [x] 3.1 Add `reachability` to `LayoutDtos.StoreLayoutResponse` as an optional trailing field with a secondary constructor (existing 7-argument calls keep working); fill it in `StoreLayoutAdminService.saveLayoutVersion` and `activateLayoutVersion` with an empty target set; never throw because of findings.
- [x] 3.2 Tests in `StoreLayoutDraftLifecycleTest` style: draft with isolated region returns findings and persists; activation with enclosed shelf returns 200 and findings; GET endpoints return `reachability` null.
- [x] 3.3 Update `openspec/specs/shared-api/openapi.yaml` (`ReadinessFinding.location`, `ReadinessReport.reachability`, `StoreLayoutResponse.reachability`, new finding codes in the description) and run `npm run contract:types` and `npm run contract:check` at the repo root.

## 4. Fixtures and false-positive review

- [x] 4.1 Add a script test (JUnit, no I/O beyond reading files) that runs the analyzer over every layout listed in audit 03 section 7 that exists in the repo and prints findings per file; commit the expected summary as `backend/indooro_server/src/test/resources/readiness/reachability-repo-layouts.json`.
- [x] 4.2 Review each result: for real layout defects fix the fixture and note it in the PR; for rule false positives adjust the rule only with a vector case that documents why.
- [x] 4.3 Run `scripts/ops/full_run/run_full_local.sh` locally (needs Docker; (Lokal: Docker)) or the equivalent test slice; the synthetic market must stay GREEN or the PR must explain the new findings. Adjust `StoreOnboardingFullRunIT` expectations only for confirmed, fixed layout issues. — lokal ausgeführt 2026-12-07: `scripts/ops/full_run/run_full_local.sh`: StoreOnboardingFullRunIT 1 Test grün, Readiness nach Import GREEN, BUILD SUCCESS

## 5. Admin UI

- [x] 5.1 Implement `admin-ui/src/editor/reachability.ts` (pure, same algorithm, uses EP-02 TS derivation) and make `reachability.test.ts` green against the vectors. (Note: the TypeScript derivation lives in `reachability.ts` itself, checked against all 46 EP-02 vectors by `spatialModel.test.ts` and against `reachability.json` by `reachability.test.ts`; it does not reuse a separate EP-02 TS module because none exists.)
- [x] 5.2 Add `reachability.worker.ts` and `useReachability.ts` following `coverage.worker.ts` / `useCoverageOverlay.ts` (debounce, cancel stale runs, same limits, "nicht berechnet" state).
- [x] 5.3 Add `ReachabilityPanel.tsx` and overlay layers in `LayoutEditor.tsx` (pattern plus label, toggle, keyboard accessible, German texts); keep `routing-access` heuristic but mark it as superseded in its message.
- [x] 5.4 Make the editor read `elementId` from the URL on load, select and centre the element; unit test the parsing in `editor.test.ts`.
- [x] 5.5 Update `src/api/readiness.ts` types (`location`, `reachability`), `src/readiness.ts` grouping ("Erreichbarkeit"), `ReadinessPage.tsx` rendering and Markdown export; unit tests in `readiness.test.ts`.
- [x] 5.6 Playwright: `tests/browser/editor-reachability.spec.ts` (aisle closing scenario, overlay toggle, not-computed state, axe accessibility) and extend `readiness.spec.ts`; run `npm run test:browser`; update visual baselines only via the documented `visual-baselines` workflow if screenshots change.
- [x] 5.7 `npm run lint`, `npm run typecheck`, `npm run build`, `npm run package:candidate`, `npm run check:bundle`.

## 6. iOS (Lokal: macOS/Xcode)

- [ ] 6.1 (Lokal: macOS/Xcode) Locate the target/stop card view with `grep -rn "Regal" swift/indooro-EinkaeuferFinal/indooroApp/Views` and the code path that clears the route target in `NavigationSessionCore.swift`; record the exact files in the PR.
- [ ] 6.2 (Lokal: macOS/Xcode) Remove the `#if DEBUG` guard around `unreachableShelves` in `BeaconManager.rebuildNavigationPipeline`; store the unreachable ids in the session state; keep the debug log line in DEBUG only.
- [ ] 6.3 (Lokal: macOS/Xcode) Show "Kein Weg zu diesem Regal" and clear the route for such targets; add a unit test in `UnreachableShelfTests.swift` style and a SwiftUI preview or UI test with the enclosed-shelf fixture.
- [ ] 6.4 (Lokal: macOS/Xcode) `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and the Xcode scheme tests; confirm no new strict-concurrency warnings.

## 7. Documentation

- [x] 7.1 Update `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md` (German): what the new findings mean and how to fix them (open an aisle, move a shelf, crop the grid to the building).
- [x] 7.2 Update `docs/pilot-readiness/operations/LAYOUT_CONVENTIONS.md` with the 1 m minimum aisle recommendation, marked provisional.
- [x] 7.3 Add a "Readiness" paragraph to the PR description listing the 7 new codes and that no activation is blocked.

## 8. Verification and hand-over

- [x] 8.1 Run `cd backend/indooro_server && ./mvnw -B verify` (set `STORE_ISOLATION_OPENSEARCH_PORT=9200` with an OpenSearch container as in CI).
- [x] 8.2 Run `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run test:browser`.
- [x] 8.3 Run `npm run contract:check` and `npx -y @fission-ai/openspec@1.3.1 validate add-layout-reachability-validation --strict`, then `validate --all --strict`.
- [x] 8.4 Tick all completed checkboxes; leave the (Lokal) items unchecked with a note if not done.
- [x] 8.5 Write the status note in the PR description (what is done, what the vectors cover, open decisions from design "Open Questions") and push on branch `eng/add-layout-reachability-validation`.
