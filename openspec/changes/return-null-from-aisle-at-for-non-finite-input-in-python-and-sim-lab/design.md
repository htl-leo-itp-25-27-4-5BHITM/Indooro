## Context

Three runners implement `aisle_at`: Python reference, sim-lab port, TypeScript (beacon-lab). Swift has none. Only TypeScript is total (EP-131). The shared spec says "or null" and is silent on non-finite input. Python raises, so a replay with a bad tick (NaN position) would crash a Python tool, which is the situation EP-131 fixed in TypeScript.

## Goals / Non-goals

- Goal: one rule for all runners: a non-finite coordinate is not inside any aisle, so the answer is null.
- Goal: the rule is in the shared spec, and each runner has a unit test.
- Non-goal: vectors (JSON cannot hold NaN), a new `aisleAt` field in the vector schema, changing finite results, validating other inputs (`derive`).

## Decisions

1. **Return null, do not raise.** Same as EP-131 decision 1 for `aisleLabelAt`. Alternative: keep raising and document it; rejected, it leaves three runners with two behaviours and the docstring already says "else None". Alternative: raise a typed error in all three; rejected, TypeScript is already total and the benchmark replays real recordings.
2. **Guard first, one line, in the function.** `math.isfinite(x) and math.isfinite(y)`; it covers NaN, +inf and -inf, and avoids relying on `int(math.floor(...))` errors. Huge finite values (1e300) already work in Python (`int` has no overflow) and give null by the run test; a test pins this.
3. **Proof by unit tests per runner, not by a vector.** The vector check (`run_vectors.py --check`, `test_spatial_vectors.py`) stays unchanged. The tests build `float("nan")`, `float("inf")`, `float("-inf")` in Python, the same way `spatialModel.test.ts` does with `NaN`. A runner-level test is the right proof because the input cannot be written in a vector file; the cost is that a new runner must copy the test (stated in the spec requirement and in `spatial/README.md`).
4. **ADDED, not MODIFIED.** The base requirement is not in `openspec/specs/` yet (EP-02 unarchived), so a MODIFIED copy would have no target. The new requirement stands alone and says "the function `aisle_at` of the requirement 'Aisle segments'".

## Error cases and risks

- A caller that relied on the exception: grep of `aisle_at(` shows only `run_vectors.py`, `storegen/validate.py` and tests, all with finite values. Task 2.1 repeats the grep.
- Python `bool`/non-number input (string): still raises `TypeError`; out of scope (the rule is about non-finite floats).

## Migration

None. No data, no contract.

## Open questions for the team

1. TD-27: confirm that all runners return null for non-finite input and that the shared spec says so. If the team prefers "raise", EP-131 must be reverted instead and this change is dropped.
