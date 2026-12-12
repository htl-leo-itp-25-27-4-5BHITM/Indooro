## Why

`positioning_verdict.py` applies the pre-registered decision rule of `docs/pilot-readiness/hardware/POSITIONING_DECISION.md`. Its helper `_figure` (`scripts/field/positioning_verdict.py:65-69`) returns `float(value)` for every JSON number, and Python's `json.loads` accepts the tokens `NaN`, `Infinity` and `-Infinity`. Unlike `field_stats.py:196` and `check_recording_anonymized.py:120` there is no `math.isfinite` guard. So `qualify` (`:117-130`) never answers "nicht berechenbar" for a non-finite figure, and the run is accepted.

Reproduced 2026-12-07 on `eng/integration` (scratch dir, `python3 -I`): three `indooro-position-comparison/2` files, `origin` measured, `session.role` evaluation, `epochsWithTruth` 200, baseline median 2.0 and p90 4.0, candidate `median` and `p90` NaN, rates 0. `positioning_verdict.evaluate(paths)` returns `verdict='GLEICHWERTIG'`, `rejected=[]`, three accepted runs with `delta` median and p90 NaN, and the reason "Keine Kennzahl unterscheidet sich über die Toleranz". Cause: in `judge` (`:150-167`) every comparison with NaN is False, so no figure lands in `favor` or `against`. A decision gate reports "equal" for a figure that was never computed. A NaN or infinite `epochsWithTruth` is also accepted (`count < 100` is False for NaN and for +inf). Infinity does not stay unnoticed everywhere (candidate `p90` `Infinity` gives `SCHLECHTER`, baseline `median` `-Infinity` too, with an `inf` delta in the table), but it is still a run that was accepted on a figure that was not computed. A JSON integer above the float range (`10**400`) makes `float(value)` raise `OverflowError`, a traceback instead of a rejection.

## What Changes

- `_figure` returns `None` for a value that is not finite or does not fit a float (`OverflowError`). `qualify` then rejects the run with the existing reason "<key> nicht berechenbar (keine gültigen Schätzungen oder Paare)" (or the "weniger als 100 Epochen" reason for `epochsWithTruth`). With no accepted run the verdict is `EXPLORATIV`.
- `qualify` also rejects a run whose computed `delta` is not finite (defence in depth; cannot happen after the first point, but the rule must not depend on it). Same reason text.
- Tests first in `scripts/field/test_positioning_verdict.py`: NaN, `Infinity` and `-Infinity` in a candidate figure, in a baseline figure and in `epochsWithTruth`, for `/2` and `/1`.

## Capabilities

- Modified: `positioning-strategy` (ADDED requirement "Non-finite figures are never computed"). The capability is defined by the unarchived change `add-positioning-strategy-interface` (EP-05), which owns the `positioning_verdict.py` `/2` behaviour and the requirement "Pre-registered decision rule compares strategies". There is no `openspec/specs/positioning-strategy/` yet, so this change uses ADDED with a new name, to be merged after EP-05 is archived (same pattern as EP-131 for `positioning-lab`).
- Not modified: `field-recording-validation` (EP-64) covers recording validation, not the verdict.

## Impact

- Files: `scripts/field/positioning_verdict.py`, `scripts/field/test_positioning_verdict.py`. About 40 changed lines. Cloud class 1, lane `field`.
- Depends on EP-05 (merged, human tasks open), not on EP-06: the queue guess was wrong, the script and its `/2` handling belong to EP-05. Lane `field` takes one writing change at a time (`backlog.yaml` lanes).
- No API, schema, migration or dependency change. No threshold change: `POSITIONING_DECISION.md` stays as is (thresholds are pre-registered).
- NOT in the change: other scripts (`field_stats.py` and `check_recording_anonymized.py` already guard), the `/1` and `/2` schemas, `evaluate_field_day.py`, rendering of rejected runs.
