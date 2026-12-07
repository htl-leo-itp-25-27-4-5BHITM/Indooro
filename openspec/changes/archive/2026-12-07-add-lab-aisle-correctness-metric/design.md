## Context

Evidence is in `proposal.md` "Why". Short version: sim-lab bench and the Lab's benchmark-run view have the aisle partition; the Lab's `runPositioning` result has none. Units: the Lab evaluates in layout units (LE, one grid cell each), `scale.metersPerUnit` converts to metres only with a confirmed scale (`docs/METRICS.md` "Einheiten-Politik"). The spatial model is defined on the cell grid ("1 unit = 1 m" in `spatialModel.ts`, cell (i, j) covers [i, i+1) x [j, j+1)). Backend layouts use cells as metres (`field_stats.py` `read_layout_aisles`: "Zellen = Meter").

Names checked in code: `deriveAisleModel`, `aisleAt`, `aisleLabelAt`, `SpatialAisleModel` (`src/spatial/spatialModel.ts`); `Outcome = "correct" | "wrong" | "undecided" | "failed"`, `aisleShares` (`src/positioning/aisleMetrics.ts`, `benchmarkMetrics.ts`); `wilsonInterval` (`src/positioning/uncertainty.ts:41`); `runHolds` (`src/positioning/reference.ts`); `PositionEstimate.position/truth` (`src/core/types.ts`); `floorPlanFromIndooroLayout` unwraps `{layout: ...}` (`src/data/layout.ts:56`), `deriveAisleModel` does not.

## Goals / Non-Goals

Goals:
- One aisle-correctness figure for every Lab evaluation that has a layout document and truth, in the result, report, exports, CLI and Positioning page.
- The definition is the benchmark's partition on the shared spatial model. No second segmentation.
- Honest labels: origin of the run, "Lab-Näherung", unit note.

Non-goals: calibration (aisle ECE, spread coverage), thresholds, gates, verdicts, benchmark changes, Python changes, new estimators.

## Decisions

1. **Reuse the benchmark partition, not the Python rule.** Alternative: copy `field_stats.py` (rectangle table, "correct if any aisle containing truth contains the estimate", estimate outside = wrong). Rejected: the program has one definition (`benchmark/metrics.py`, vectors under `tools/sim-lab/benchmark/vectors/metrics/`), and `undecided` (estimate in no aisle) is information the Python rule hides. The differences to Python are written into `docs/METRICS.md` (Python: overlapping rectangles, excluded estimates counted as "not evaluated"; Lab: disjoint segments, `failed` counted).
2. **Denominator.** Epochs with a truth position inside an aisle segment. Failures (no estimate) count in the denominator as `failed`, like `within2/3/5` of `ErrorMetrics` ("failures count as not within"). Epochs with truth outside every aisle go to `truthOutsideAisle` (reported, not in the shares). Alternative: drop failed epochs (Python does when no estimate exists). Rejected: it flatters a failing algorithm.
3. **Walking and holds.** The figure is reported for all epochs with truth and for walking epochs (outside marker holds from `runHolds(run)`), because the Python metric is walking-only and holds are single points where one wrong cell dominates. Without holds both are equal. The shares are always the four together (sum 1).
4. **Where the figure is computed.** Inside `runPositioning` from `estimates` (already truth-resolved, so markers and continuous track need no second code path), only when `args.aisleModel` is given. Alternative: a post-step in each caller. Rejected: five callers (page, compare, report, aggregate, CLI) would drift.
5. **Where the layout document comes from.** `Campaign.layoutDocument?: unknown` (the raw layout JSON, already in memory at import; `FloorPlan` is lossy for the spatial rules: boundary and unknown types are dropped). Alternative: rebuild a layout from `FloorPlan.elements`. Rejected: it would be a second derivation of blocking rules. Size: layout files are small (demo layout < 50 kB, check in task 0.4); a guard drops a document above 256 kB with an info issue. Measured 2026-12-07 with `ls -l tools/beacon-lab/samples/*layout*.json tools/beacon-lab/src/data/fixtures/*layout*.json`: maximum 19194 bytes (`samples/position-comparison-v2-sample.layout.json`, `samples/simulated-straight-seed1.layout.json`); 256 kB is about 13 times that. These are sample layouts, not backend store layouts: a real store layout may be larger, then the guard drops it with the info issue and the aisle figure is absent.
6. **Units.** The estimate and truth are in LE and the model is on the cell grid, so no conversion happens. If `scale.metersPerUnit !== 1` a warning says the aisle model is on the cell grid and "Gang-Auswertung in Zellen, nicht in Metern". The unit is not claimed to be metres unless the scale is confirmed and equals 1.
7. **No threshold, no verdict.** The result carries `correctShare`, its Wilson interval and `exploratory` (fewer than `MIN_EPOCHS_FOR_CONFIDENCE` = 100 epochs with truth in an aisle, the constant of `pipeline.ts`). It never says good or bad. This is the boundary to TD-18/TD-19.
8. **Optional key.** `aisle` is added to the result only with a model, so results without a layout stay identical. The CLI golden file runs with a layout and gets the new block once (task 3.1).

## Data shape

```
AisleCorrectness {
  model: { aisleCount: number; cols: number; rows: number; aisleReach: number }
  unit: "cells"
  epochsWithTruth: number          // all epochs with truth
  truthOutsideAisle: number        // truth not in any aisle (not in shares)
  all:     AisleShares4            // epochs with truth in an aisle
  walking: AisleShares4            // same, outside marker holds
  exploratory: boolean
  note: string                     // "Lab-Näherung ..., Wahrheit: <origin>"
}
AisleShares4 {
  epochs: number
  correct: number; wrong: number; undecided: number; failed: number   // counts
  correctShare: number | null; wrongShare: ...; undecidedShare: ...; failedShare: ...
  correctCI: { low: number; high: number } | null                    // Wilson 95 %
}
```

## Algorithm

For each estimate `e` with `e.truth !== null`: `t = aisleLabelAt(model, e.truth.x, e.truth.y)`. `t === 0`: `truthOutsideAisle++`, continue. `e.position === null`: `failed`. Else `s = aisleLabelAt(model, e.position.x, e.position.y)`; `s === t` correct, `s === 0` undecided, else wrong. Walking: skip epochs with `e.t` inside a hold interval of `runHolds(run)` (same interval test as `makeBlocks`). Complexity O(n).

## Error cases

- Layout without walkable aisles (model has 0 aisles): `aisle` present with `epochs: 0`, shares `null`, note "Layout enthält keine Gänge".
- Layout document invalid or empty: `deriveAisleModel` returns an empty model (it never throws); treated as above plus the layout import issue.
- No truth: `epochsWithTruth: 0`, shares `null`.
- NaN or infinite coordinates: `aisleLabelAt` does NOT return 0 for NaN (measured 2026-12-07: the bounds test is false for NaN and the index lookup gives `undefined`, which would count as `wrong`). `computeAisleCorrectness` therefore treats a non-finite coordinate as "in no aisle" itself, without changing `spatialModel.ts`; the test covers it, so a NaN estimate counts as `undecided`, not as a crash and not as `wrong`.

## Risks

- `src/positioning/pipeline.ts`, `types.ts`, `reportModel.ts` are shared with EP-101 and EP-25 (merged, but later changes may touch them): small additive edits, rebase.
- Merge freeze on `tools/beacon-lab/**` (see proposal Impact).
- Aisle segments of the spatial model differ from the hand-drawn Python rectangles: documented, and the parity fixture uses a layout where they agree.

## Migration

None. Optional fields only; stored campaigns without `layoutDocument` keep working (no aisle figure, info text).

## Open questions for the team (not decided here)

1. Which share counts as "good" (P_target, TD-19 item 1): not decided and not needed here.
2. Should the walking-only figure become the primary figure in the Report, as in Python? This change shows both with equal weight.
3. Should the Lab figure get a gate in the headless CLI (like `--require`)? Not before a baseline exists (AD-1).
