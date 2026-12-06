## 0. Preconditions

- [x] 0.1 Confirm `add-positioning-lab` is archived or at least merged to the implementation base: `ls openspec/specs/positioning-lab openspec/changes/archive | grep -i positioning-lab` and `cd tools/beacon-lab && npm ci && npm run typecheck && npm test` pass before any edit (record test and file counts in the PR; do not copy them into docs).
- [ ] 0.2 Confirm `define-spatial-store-model` is merged; it has no TypeScript runner, so task 3.2a ports the reference (D5): `ls spatial/vectors/*.json` and `grep -rn "aisle" tools/beacon-lab/src --include=*.ts -l`; write down the module path and function that return aisle segments and labels (design D5). If missing, stop and report BLOCKER.
- [x] 0.3 `extend-recording-format-provenance` is merged (union: `real`, `synthetic`, `simulated`, `external`, `unknown`): read `tools/beacon-lab/src/core/types.ts` for the final `DataOrigin` union and the v3 importer (`src/data/import.ts`); record the final names and adjust design D1 if they differ.
- [x] 0.4 Confirm `add-positioning-benchmark-harness` is merged: `ls tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json tools/sim-lab/benchmark/schema/samples/valid tools/sim-lab/benchmark/vectors/metrics`.
- [x] 0.5 Confirm `add-positioning-strategy-interface` is merged and read its `indooro-position-comparison/2` description; list the per-epoch field names in the PR description (design D4 assumes `t`, position or null, spread, confidence, aisle id, aisle probability, strategy id).
- [x] 0.6 Create branch `eng/extend-positioning-lab-for-benchmarks`; run `npx -y @fission-ai/openspec@1.3.1 validate extend-positioning-lab-for-benchmarks --strict`.

## 1. Provenance guarantee

- [x] 1.1 Write failing tests first: `src/ui/components/ProvenanceBadge.test.tsx` (exhaustive over the origin union, label and title per origin, dataset name for `external`), `src/ui/App.test.tsx` addition (bar present on `#/`, a campaign page and `#/benchmark`; neutral text without data; no dismiss control).
- [x] 1.2 Implement the single origin table (`ORIGIN_PRESENTATION`) in `src/ui/components/Badge.tsx` replacing `ORIGIN_LABEL`, add `ProvenanceBadge.tsx`, and make `OriginBadge` a thin wrapper so existing call sites keep compiling.
- [x] 1.3 Add the persistent provenance bar to `Shell` in `src/ui/App.tsx` (replaces the `hasSynthetic` banner logic, same test ids kept where e2e tests use them); derive the origin set from campaign floor plan, runs and loaded benchmark/comparison files.
- [x] 1.4 Carry the origin text into `RunSelect`, `PageHeader` users, metric tables, `src/report/reportModel.ts` / `renderHtml.ts` (text and dataset citation) and `src/report/exports.ts` (CSV column `origin`, JSON field `origin`); extend `report.test.tsx` and `reportModel.test.ts`.
- [x] 1.5 Add a statistics-page test that mixed origins never produce a pooled aggregate (`src/ui/pages/StatisticsPage.test.tsx`), and implement the guard in the aggregation call site.

## 2. Benchmark result import and pages

- [x] 2.1 Write `src/data/benchmarkResult.test.ts` reading `../sim-lab/benchmark/schema/samples/{valid,invalid}` with `fs` (clear failure when the directory is missing) plus hand-made cases for each issue code; expect failures.
- [x] 2.2 Implement `src/data/benchmarkResult.ts` (validator, issue codes `benchmark-json`, `benchmark-schema`, `benchmark-version`, `benchmark-origin-missing`, `benchmark-cell`) and add the benchmark state to `src/ui/state/LabContext` (not persisted).
- [x] 2.3 Extend `src/ui/router.ts` with the `benchmark` section (`#/benchmark`, `#/benchmark/<page>`), keep campaign routes unchanged, extend `router.test.ts`; add the sidebar group "Benchmark" in `App.tsx`.
- [x] 2.4 Implement `src/ui/pages/benchmark/BenchmarkOverviewPage.tsx` (file drop, label, suite, corpus, simulator, binary, audit table, warnings) with a Testing Library test using the sample result.
- [x] 2.5 Implement `src/ui/pages/benchmark/BenchmarkComparePage.tsx` (family/scenario selectors, metric table with interval and n, exploratory marker, paired difference, audit status, strategy labels "iOS-Kern (Swift)", fixed role callout, no recomputation) with tests.

## 3. Per-run inspection and aisle metrics

- [x] 3.1 Extend `src/data/positionComparison.ts` and its test for `indooro-position-comparison/2` (N strategies, optional spread/confidence/aisle fields, schema detection, recording pairing by base name and `recordingSha256`); keep `/1` tests green.
- [x] 3.2 Add `samples/position-comparison-v2-sample.json`, `.jsonl` and `.layout.json` by copying a kept run of the harness smoke suite (`simlab benchmark run --suite smoke --keep-replay DIR`, then pick one run with 3 strategies or the stub output of the harness tests); check their origin and label.
- [ ] 3.2a Port the aisle segmentation of `spatial/reference/spatial_model.py` to TypeScript in `tools/beacon-lab/src/spatial/` (pure module, no own rules, no entrance/target derivation) with a vector test that loads `spatial/vectors/*.json` and checks grid, blockedRows, components, aisles and `aisleAt`; skipped keys only with a stated reason. Implement the blind-copy hash rule of D4 in `src/data/recordingTruth.ts` with a test against a kept harness pair.
- [ ] 3.3 Write `src/positioning/benchmarkMetrics.test.ts` that loads every `../sim-lab/benchmark/vectors/metrics/*.json` and expects the documented values; implement `src/positioning/benchmarkMetrics.ts` (epoch grid, zero-order hold, interpolation, partition, jump, jitter, time to first fix, recovery) until green.
- [ ] 3.4 Implement `src/positioning/aisleMetrics.ts` on top of the spatial runner found in 0.2 (no own segmentation) with the confusion table builder; add the scan test "aisle segmentation defined only in the spatial module".
- [ ] 3.5 Implement `src/ui/pages/benchmark/BenchmarkRunsPage.tsx`: import of comparison file plus recording plus layout, error-over-time chart (failures as gaps, speed band), aisle confusion table, floor plan with wrong-aisle markers (reuse `src/map`), summary mismatch callout; Testing Library tests with the v2 sample.
- [x] 3.6 Show the recording's `source` (scenario and seed, or dataset citation and licence) on the run page and in its export.

## 4. Belief view

- [x] 4.1 Add `samples/estimator-debug-sample.jsonl` (header plus 5 belief epochs matching the v2 sample) and `src/data/estimatorDebug.test.ts` (valid, wrong hash, malformed lines, mass check).
- [x] 4.2 Implement `src/data/estimatorDebug.ts` and the optional "Belief" layer in `src/ui/pages/ReplayPage.tsx` / `src/map` (cell heat, aisle posterior bar, disabled state with "Keine Debug-Daten geladen"); test the enabled and disabled states.

## 5. Cleanup, docs, CI

- [x] 5.1 Remove `generate:samples` from `tools/beacon-lab/package.json` and add `src/data/packageScripts.test.ts` (every script naming a file under `scripts/` refers to an existing file).
- [x] 5.2 Update docs: `docs/ALGORITHMS.md` lead paragraph "Rolle" with the required sentence and link to `tools/sim-lab/docs/BENCHMARK.md`; `docs/TESTING.md` without numeric counts (commands only); `docs/ARCHITECTURE.md` new modules; `README.md` section "Benchmark-Ansicht" and the shared file locations; ComparePage title suffix "(Lab-Näherung)"; add a documentation test for the role sentence.
- [x] 5.3 Add the two path entries to both trigger lists of `.github/workflows/beacon-lab.yaml`; add a small test or workflow-lint step that parses the YAML and checks the paths.
- [x] 5.4 Add the Playwright spec `e2e/benchmark.spec.ts` (design D10) and run it locally against `vite preview`; update `e2e/helpers.ts` if needed. Check that all four aisle shares render together and the calibration counts are visible.

## 6. Verification and hand-over

- [x] 6.1 Run `cd tools/beacon-lab && npm run typecheck && npm test && npm run build && npm run test:e2e` and fix failures; confirm no existing test was deleted or weakened (compare test names with the base).
- [ ] 6.2 (Mensch: team member) Open the built Lab, import the sample result and the sample run, and check that the provenance bar and the callouts are understandable; note findings in the PR.
- [x] 6.3 Run `npx -y @fission-ai/openspec@1.3.1 validate extend-positioning-lab-for-benchmarks --strict` and `validate --all --strict`.
- [x] 6.4 Tick finished checkboxes; write the PR status note (confirmed interface names from 0.2, 0.3, 0.5, open questions on the debug-stream producer); small logical commits pushed often on branch `eng/extend-positioning-lab-for-benchmarks`.
