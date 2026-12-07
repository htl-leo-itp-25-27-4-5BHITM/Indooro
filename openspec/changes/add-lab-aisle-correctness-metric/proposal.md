## Why

Aisle correctness ("Gang korrekt") is the primary acceptance metric of the program (AD-1), and audit 02 section 9 lists "aisle correctness exists only in Python" as a gap. The queue row says: add it to the Positioning Lab and to the benchmark output. Verified against the code (base `eng/integration` `1de8abe7`, 2026-12-07), the row is **half done already**:

- **Benchmark output has it.** `tools/sim-lab/indooro_sim/bench/metrics.py` (lines 163-208) computes the four-way partition `correct / wrong / undecided / failed` per epoch (`aisleCorrect`, `wrongAisle`, `aisleUndecided`, `aisleFailed`) with the aisle labels of the shared spatial model (`AisleLabels`). Nothing to add there.
- **The Lab shows it for kept benchmark runs.** EP-11 (`extend-positioning-lab-for-benchmarks`, merged) added `src/positioning/benchmarkMetrics.ts`, `src/positioning/aisleMetrics.ts` (confusion table, wrong-aisle epochs, `aisleShares`) and `src/spatial/spatialModel.ts` (TypeScript port of the aisle segmentation, `deriveAisleModel`, `aisleAt`). They are used only by `src/ui/pages/benchmark/BenchmarkRunsPage.tsx` and `runData.ts` (`buildAisleRunView`), which need an `indooro-position-comparison` file of the benchmark, the recording and a layout.
- **The Lab's own evaluation has none.** `runPositioning` (`src/positioning/pipeline.ts`) returns `EvaluationResult` with `metrics: ErrorMetrics` (mean, median, RMSE, P90, P95, `within2/3/5`) and `dynamic`, but no aisle figure (`grep -n -i aisle src/positioning/pipeline.ts src/core/types.ts` shows no match for aisle in the result types; `src/core/types.ts` mentions aisle only as a synthetic scenario id `aisle-walk`). So Positioning, Compare, Report, the exports and the headless CLI (`src/cli/headless.ts`) cannot answer "was the estimate in the right aisle" for a **field recording** (markers) or for a **simulated recording evaluated with the Lab's own algorithms**, although `PositionEstimate` already carries estimate and truth position for every epoch (`est.position`, `est.truth`).
- **The field metric is still Python only** (`scripts/field/field_stats.py`, `walking_counts` lines 454-487, "Gehzeit im richtigen Gang"): it needs a hand-written aisle table or `type: aisle` layout elements, which backend layouts do not have (audit 02 section 9). The Lab can derive the aisles from any layout through the spatial model (EP-02, EP-11), so no hand-written table is needed.

So this change narrows the row to the missing part: **aisle correctness for the evaluation pipeline of the Positioning Lab** (Lab estimates against truth from markers or from a continuous track, EP-101), reusing the EP-11 spatial port and partition definition. It adds no second aisle algorithm and does not touch the benchmark.

### Boundary to TD-18 and TD-19 (CLOUD-ROUTINE 3h)

TD-18 and TD-19 stop changes whose acceptance reads the **published position spread or the aisle probability** (`aisleProb`, confidence, spread, ECE, coverage). This change does not depend on them:

- Aisle correctness here is a function of two **positions** only: the aisle of the truth position and the aisle of the estimated position, both looked up in the spatial model. It reads no spread, no confidence, no `aisleId`/`aisleProb` published by an estimator (the Lab's `PositionEstimate` has none of these fields).
- No acceptance criterion, scenario or task of this change reads a spread or an aisle probability. `grep -n -i "spread\|aisleProb\|calibration\|ECE" openspec/changes/add-lab-aisle-correctness-metric/specs/positioning-lab/spec.md` must show only the explicit exclusion (task 0.3).
- Confidence calibration (aisle ECE, spread coverage) stays where it is: `benchmarkMetrics.ts` `Calibration` and the EP-11 view. It is **not** part of this change and is not added to `EvaluationResult`.
- The change sets **no threshold and no gate**: it reports counts and shares with a Wilson interval, labelled with the origin of the run. It does not decide what a good value is (that needs P_target, TD-19 item 1, AD-1 "only after the first baseline").

So the status is `ready` (not `blocked-team`).

## What Changes

- New pure module `src/positioning/aisleCorrectness.ts`: `computeAisleCorrectness(estimates, model, options)` using the partition definition of `benchmarkMetrics.ts` (epoch with truth inside an aisle: `correct` if the estimate is in the same aisle, `wrong` if in another aisle, `undecided` if the estimate is outside every aisle, `failed` if there is no estimate). Epochs whose truth is outside every aisle are counted separately (`truthOutsideAisle`), not in the denominator. Result: counts, the four shares (they sum to 1), `correctShare` with a Wilson interval (existing `wilsonInterval`), and the same figures for **walking epochs only** (epochs outside marker holds, like the Python metric which skips stationary windows).
- `EvaluationResult` gets an optional field `aisle?: AisleCorrectness`. The key is present only when an aisle model was supplied, so results without a layout document stay byte-identical (test against the output of the base commit).
- `runPositioning` gets an optional argument `aisleModel`. Warnings: scale of the layout is not 1 m per cell (the spatial model is on the cell grid), and the standing "Lab-Näherung" wording for simulator truth.
- The layout document reaches the pipeline: `Campaign` gets an optional `layoutDocument` (the imported layout JSON, set by the layout imports in `CampaignListPage.tsx` and `PlanPage.tsx`); the headless CLI derives the model from `--layout` (`input.layout.json`). No layout document: no `aisle` field, one info line "Gang-Auswertung: kein Layout mit Regalen".
- Output: Positioning page (one row "Im richtigen Gang"), Report table, results CSV/JSON export (`src/report/exports.ts`), headless CLI JSON (`results[0].aisle`; no new flag, no gate). `docs/METRICS.md` gets a section with the definition and the differences to the Python metric.
- A parity test with a hand-computed fixture that evaluates the same ticks with `field_stats.py` semantics (rectangles) and with the Lab (spatial model) on a layout where both aisle definitions agree.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `positioning-lab` (defined by the unarchived changes `add-positioning-lab`, `add-positioning-lab-headless-cli`, `extend-positioning-lab-for-benchmarks`, `evaluate-continuous-truth-in-positioning-lab`; there is no `openspec/specs/positioning-lab/` yet, so this change uses `## ADDED Requirements` with new names): aisle correctness in the evaluation result.

## Impact

- **Lane:** the row says `simlab`, but the files are in `tools/beacon-lab/**`, so the lane is `beaconlab` (planner correction, `backlog.yaml` uses `beaconlab`). No file in `tools/sim-lab/**` changes.
- **Merge freeze (CLOUD-ROUTINE 3h):** this change touches `tools/beacon-lab/**`. No merge that touches `tools/beacon-lab/**` happens until the `ReportPage.test.tsx` flake (`plan page requires a note to confirm the scale`) is fixed at the cause and has passed 20 repeated runs under load. The change can be implemented and reviewed meanwhile, but its pull request waits for the freeze to end. This change adds a Report table, so it must not touch `ReportPage.test.tsx`; if the flake fix is still open at merge time, the writer notes it in the PR and does not "fix" the test here.
- Files: new `src/positioning/aisleCorrectness.ts` (+ test); `src/positioning/pipeline.ts` (optional argument, optional result field); `src/core/types.ts` (`AisleCorrectness`, optional `EvaluationResult.aisle`, optional `Campaign.layoutDocument`); `src/spatial/spatialModel.ts` (read only; one exported helper to unwrap `{layout: ...}` documents may be added without changing any rule); `src/cli/headless.ts`; `src/ui/pages/CampaignListPage.tsx`, `PlanPage.tsx`, `PositioningPage.tsx`; `src/report/reportModel.ts`, `exports.ts`; `docs/METRICS.md`, `docs/CLI.md`, `samples/cli/expected-weighted-centroid.json` (regenerated, one new block).
- API / contract: none. Result format `indooro-positioning-lab-results/1` gets one optional key (additive). No backend, app, migration, dependency.
- Depends on (all merged): EP-11 (spatial port, partition definition), EP-29 (headless CLI), EP-101 (continuous truth, so a simulated recording has truth per estimate). Soft: EP-09 (definition source `benchmark/metrics.py`).
- Shared files that can conflict: `src/positioning/pipeline.ts`, `src/core/types.ts`, `src/report/reportModel.ts` (EP-101 and EP-25 edited them; rebase on whichever merges first), `tools/beacon-lab/docs/METRICS.md` (docs lane note: one writing change at a time, see EP-30).
- Shared gates named: beacon-lab unit tests, CLI golden file (`src/cli/golden.test.ts` runs with `--layout`, so the golden file gets exactly one new key `aisle` and is regenerated with `npm run cli:golden`, reviewed in the diff; all other values must stay equal), spatial conformance vectors (`spatial/vectors`, read only), `beacon-lab.yaml` path filter (unchanged; no schema or vector file is edited). admin-ui bundle budget, contract ledger, Flyway and visual baselines are not touched.
- Cloud class 1 (Vitest on Linux).
- **Not in the change:** the benchmark and `tools/sim-lab/**` (already has the metric), confidence calibration, spread or aisle probability (TD-18/TD-19), any threshold, gate or verdict, a second aisle segmentation, Python changes (`field_stats.py` stays as it is), changing the Lab's estimators, the iOS app, Android.
