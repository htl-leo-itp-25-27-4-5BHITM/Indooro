## Context

See proposal "Why". The function is a pure lookup on a grid; the only wrong input is `NaN`.

## Goals / Non-goals

- Goal: `aisleLabelAt` returns a number for every input, `0` for any non-finite coordinate.
- Goal: one guard, in the function, not in callers.
- Non-goal: changing Python, sim-lab or the vectors; changing results for finite input.

## Decisions

1. **Guard in `aisleLabelAt`.** `if (!Number.isFinite(x) || !Number.isFinite(y)) return 0;` first. Alternative: guard in each caller (what EP-87 did); rejected, three callers remain unguarded and a new one would repeat the bug. Alternative: throw on NaN; rejected, the benchmark replays real recordings with bad ticks and must not crash.
2. **No spec or vector change for `spatial-store-model`.** The spec says "or null" and does not mention non-finite input. A vector cannot carry NaN (JSON). Adding "non-finite input returns null" to the shared spec would oblige Python and sim-lab, which raise today. That is a cross-runner decision for the team (open question 1), outside a TypeScript fix. The TypeScript behaviour is pinned by a unit test and by a requirement of `positioning-lab`.
3. **Infinity is covered by the same check.** It is already safe through the bounds test, but one explicit check is clearer than relying on `Math.floor(Infinity)` and costs nothing.
4. **Remove `labelOf` in `aisleCorrectness.ts`.** Replace its calls by `aisleLabelAt`. The existing test with `NaN` and `Infinity` positions (`aisleCorrectness.test.ts:77`) is the regression test for the removal and must stay unchanged.

## Risks

- Behaviour for NaN in `benchmarkMetrics.ts` is unchanged in outcome (`undefined` and `0` are falsy; `aisleId` returns null for both). Task 2.3 runs the benchmark tests to prove it.

## Open questions for the team

1. Should the shared spec say what `aisle_at` does for non-finite input (null), and should Python (`spatial/reference/spatial_model.py:397`) and sim-lab (`spatial.py:430`) return null instead of raising? Needs a spec delta, a unit test in each runner and no vector (JSON cannot carry NaN).
