## Why

`tools/beacon-lab` is the team's viewer and report tool, but with the program's decisions it must change role (AD-6): its algorithms are independent TypeScript re-implementations that "do not mirror iOS" (`docs/ALGORITHMS.md`, audit 02 section 2.3), so numbers from the Lab cannot decide anything, while the real estimators now run in Swift and are scored by the benchmark harness. Concretely the Lab cannot yet show what the new tooling produces:

- Origins are only `real | synthetic` (`tools/beacon-lab/src/core/types.ts:18`, `OriginBadge` in `src/ui/components/Badge.tsx`); there is no `external` or `simulated` origin, no dataset or licence field, and the badge is a per-page decoration, not a guarantee that every number on screen is labelled.
- `src/data/positionComparison.ts` parses `indooro-position-comparison/1` (two methods of one recording) but no page uses it (grep shows only the data module and its test); there is no import of benchmark results, no N-strategy comparison, no error-over-time view.
- The only aisle metric lives in Python (`scripts/field/field_stats.py`); the Lab has none (audit 02 section 4), although AD-1 makes aisle correctness the primary metric.
- Replay shows ground truth and one estimate; there is no view of an estimator's belief or aisle posterior.
- `package.json` references a script that does not exist (`"generate:samples": "tsx scripts/generate-samples.ts"`, `tools/beacon-lab/scripts/` is absent), and docs have drifted (`docs/TESTING.md` says 521 tests in 47 files, the audit measured 530 in 48; `docs/IOS_INTEGRATION_SPEC.md` is owned by `extend-recording-format-provenance`).

## What Changes

- Provenance: one `ProvenanceBadge` component and a persistent provenance bar in the app shell that is visible on every page and in every report and export whenever loaded data is not `measured`; text for every origin (`measured`, `external` with dataset name, `simulated`, legacy `synthetic`) from one table, exhaustively tested.
- Benchmark section (`#/benchmark`): import of `indooro-benchmark-result/1` files; estimator comparison table with intervals, paired differences, audit status and limits; strategies labelled "iOS-Kern (Swift)", Lab algorithms labelled "Lab-Näherung".
- Per-run inspection: import of `indooro-position-comparison/2` (N strategies; `/1` stays supported) together with the original v3 recording and layout: error over time, aisle errors (confusion table and map of wrong-aisle epochs), metrics recomputed in the Lab and checked against the benchmark's metric vectors.
- Aisle metrics in the Lab using the TypeScript runner of the spatial model (`define-spatial-store-model`); no second aisle algorithm.
- Optional belief view in Replay from an estimator debug stream (`indooro-estimator-debug/1`, consumer contract only).
- Cleanup: remove the dead `generate:samples` script, document that Lab algorithms are approximations and that decisions use the benchmark, remove hard-coded test counts from docs, extend the CI path filter to the shared schema and vector files.

## Capabilities

### New Capabilities
- none.

### Modified Capabilities
- `positioning-lab`: added requirements only (provenance guarantee, benchmark import and comparison, per-run inspection, aisle metrics, belief view, role of Lab algorithms). The capability is introduced into `openspec/specs/` when `add-positioning-lab` is archived; this change uses `## ADDED Requirements` with names that do not collide with that change's requirements, so it applies in either order.

## Impact

- `tools/beacon-lab/src/core/types.ts` (origin union), `src/data/positionComparison.ts`, new `src/data/{benchmarkResult,estimatorDebug}.ts`, new `src/positioning/aisleMetrics.ts`, `src/ui/router.ts`, `src/ui/App.tsx`, `src/ui/components/Badge.tsx`, new `src/ui/pages/benchmark/*`, `src/ui/pages/ReplayPage.tsx`, `src/report/*` (origin text), docs, `package.json`, `samples/`, `e2e/`, `.github/workflows/beacon-lab.yaml` (path filter only).
- Adds `tools/beacon-lab/src/spatial/` (EP-11 decision after EP-04's Swift port): a TypeScript port of the aisle segmentation of `spatial/reference/spatial_model.py`, conformance-tested against the shared vectors in `spatial/vectors/*.json`; it defines no rules of its own. `admin-ui` is not touched.
- Depends on `extend-recording-format-provenance` (origin type in the Lab importer, `DataOrigin` extension, v3 parsing), `define-spatial-store-model` (TypeScript derivation and vectors), `add-positioning-benchmark-harness` (result schema, metric vectors, `--keep-replay` artefacts, sample files), `add-positioning-strategy-interface` (`indooro-position-comparison/2` fields), and `add-positioning-lab` being archived first. The origin type itself and the `shadow`/`exploration` handling stay owned by `extend-recording-format-provenance`; this change owns the UI guarantee and views.
- Cloud class 1: Vitest and Playwright on Linux. No change to the Lab's own estimators or metrics for measured campaigns.
- Out of scope: porting Swift estimators to TypeScript, decision or verdict UI, editing simulator or benchmark code, persisting benchmark results in IndexedDB (results are re-imported from files), the debug-stream producer.
- Coordination: `types.ts`, `router.ts`, `App.tsx` and `positionComparison.ts` are also touched by `extend-recording-format-provenance`; merge that change first.
