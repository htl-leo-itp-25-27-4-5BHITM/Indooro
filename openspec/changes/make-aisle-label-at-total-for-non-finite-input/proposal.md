## Why

`aisleLabelAt` (`tools/beacon-lab/src/spatial/spatialModel.ts:306-312`) promises a number ("0 = none, k = index + 1") but is not total. Verified 2026-12-07 on `eng/integration` (`e3c49674`): it floors both coordinates and tests only `cx < 0 || cy < 0 || cx >= cols || cy >= rows`. For `NaN` every comparison is false, the test passes, and the function returns `model.aisleIndex[NaN]`, which is `undefined`, not `0`. Infinite values are already safe (`Math.floor(±Infinity)` fails the bounds test), so `NaN` is the only bad input.

Callers today:

- `computeAisleCorrectness` (`src/positioning/aisleCorrectness.ts:51-55,80`, EP-87, PR #518) works around it with its own `labelOf` guard and a comment saying so.
- `benchmarkMetrics.ts:254` (truth) and `:267` (estimate) call it unguarded.
- `aisleAt` (`spatialModel.ts:301`) calls it unguarded; `undefined` is falsy there, so it returns `null` by luck.

Today no caller breaks, because `undefined` is falsy in each of them. The risk is latent: a caller that compares labels with `===` or `<` (as `eLabel === tLabel` at `benchmarkMetrics.ts:272` does when both are `undefined`) or stores the label gets a value outside the declared type. The guard must live in one place, not in every caller. Source: PR #518 deviation 1 and "Found, not fixed".

Other runners (checked): the spec (`define-spatial-store-model`, requirement "Aisle segments") says only that `aisle_at(x, y)` "SHALL return the id of the aisle containing the cell of the point, or null". It does not define non-finite input, and the vector schema cannot express it (`aisleAt` probes are integer cell coordinates, JSON has no NaN). Python `spatial/reference/spatial_model.py:397` and `tools/sim-lab/indooro_sim/spatial.py:430` call `int(math.floor(x))`, which raises `ValueError` for NaN and `OverflowError` for infinity. Swift has no aisle code (`SpatialGridVectorTests.swift`: `notDerivableInSwift=[entrances, aisles, aisleAt]`).

## What Changes

- `aisleLabelAt` returns `0` when `x` or `y` is not finite (one `Number.isFinite` check before the floor).
- New test in `src/spatial/spatialModel.test.ts`: NaN, `Infinity`, `-Infinity` in either coordinate give `0`, and `aisleAt` gives `null`.
- `computeAisleCorrectness` drops its duplicate guard (`labelOf`); its existing NaN test stays and must still pass.

## Capabilities

- Modified: `positioning-lab` (ADDED requirement "Aisle label lookup is total"; the capability lives in the unarchived change `add-lab-aisle-correctness-metric`, so this is an ADDED requirement, to be merged at archive time after that change).
- Not modified: `spatial-store-model`. The spec stays silent on non-finite input; see design decision 2.

## Impact

- Files: `tools/beacon-lab/src/spatial/spatialModel.ts`, `spatialModel.test.ts`, `src/positioning/aisleCorrectness.ts`. About 30 changed lines. Cloud class 1.
- No API, migration or dependency change. No change to `benchmarkMetrics.ts` (its outcomes are the same: `undefined` and `0` are both falsy there).
- Other runners: no change, no vector added. Python and sim-lab raise on NaN; this is recorded as an open question, not fixed here.
- Depends on EP-87 (merged, PR #518). Shared file that can conflict: `aisleCorrectness.ts` (any open EP-87 follow-up).
- NOT in the change: Python or Swift behaviour, the shared vectors, the spatial spec, any metric value on finite input.
