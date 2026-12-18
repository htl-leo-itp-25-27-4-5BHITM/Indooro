## Context

`qualify` already treats a missing figure as "nicht berechenbar" (`_figure` returns `None`), and `evaluate` turns a rejected run into an entry in `rejected`, with `EXPLORATIV` when nothing is accepted (`positioning_verdict.py:262-266`). A non-finite figure is the same situation: nothing was computed. `compare_positioning.py` and the Swift replay can emit `NaN` for an undefined median (no pairs), so the input is plausible, not only hostile.

## Goals / Non-goals

- Goal: a non-finite figure is handled exactly like a missing one. One place (`_figure`) plus one check on `delta`.
- Non-goal: change thresholds, schemas, texts of other reasons, or the producers of the comparison files.

## Decisions

1. Guard in `_figure` with `math.isfinite`, returning `None`. Alternative: guard only in `qualify`. Rejected: `_single_figures` (single-strategy output) also uses `_figure` and would print `nan`; with the guard it prints the existing "not computable" form for missing figures.
2. Reuse the existing reason text. Alternative: a new reason "nicht endlich". Rejected: the queue row and the rule say "nicht berechenbar"; one text keeps the report stable.
3. `epochsWithTruth` goes through the same helper, so NaN or infinity there gives the "weniger als 100 Epochen" reason. Alternative: separate message. Rejected: the count is not trustworthy, so "fewer than the minimum" is the safe reading; not worth a new string.
4. The `delta` check after `round` is a second line of defence (finite minus finite can overflow to inf for values near 1e308). Cheap, and keeps `judge` from ever seeing a non-finite number.

5. Convert first, then test: `number = float(value)` inside `try/except OverflowError`, then `math.isfinite(number)`. `math.isfinite` alone is not enough: `json.loads` returns an arbitrary-size `int` for `1` followed by 400 digits, and `float()` of it raises `OverflowError` (today an unhandled traceback, exit 1; reproduced 2026-12-07). A huge integer is also a figure that was not computed.

## Error cases

NaN, `Infinity`, `-Infinity` and integers above the float range in `median`, `p90`, `outageRate`, `jumpRate` or `epochsWithTruth` of either strategy: run rejected, exit code stays 0 (the exit code never states the verdict). Finite input: unchanged output.

## Risks

None for finite data. A run that was wrongly accepted before is now rejected, which can only move a verdict towards `EXPLORATIV` (the safe side: "Flag bleibt aus").

## Open questions for the team

None.
