## Why

`aisle_at(model, x, y)` is the lookup of the shared spatial spec ("returns the id of the aisle containing the cell of the point, or null"). Since EP-131 the TypeScript runner (`tools/beacon-lab/src/spatial/spatialModel.ts:306`) is total: a non-finite coordinate gives "no aisle". The other two runners are not. Verified 2026-12-07:

- `spatial/reference/spatial_model.py:399`: `int(math.floor(x))` raises `ValueError` for NaN and `OverflowError` for infinity.
- `tools/sim-lab/indooro_sim/spatial.py:407`: the same line, same errors.
- The spec text (`openspec/changes/define-spatial-store-model/specs/spatial-store-model/spec.md:156`, requirement "Aisle segments") says "or null" and says nothing about non-finite input, so the three runners disagree and the spec does not say who is right.
- A conformance vector cannot settle it: vectors are JSON, and JSON has no NaN or Infinity (`expected` holds only integers, strings, booleans and null; the `aisleAt` probes are cell indices). So the rule is proved by one unit test per runner, not by a vector.

Source: EP-131 `design.md` open question 1 and PR #532 "Found, not fixed".

## What Changes

- ADDED requirement in `spatial-store-model`: `aisle_at` is total. For a non-finite `x` or `y` it returns null (no exception). Finite input keeps its result.
- `spatial/reference/spatial_model.py` `aisle_at`: one guard `if not (math.isfinite(x) and math.isfinite(y)): return None`.
- `tools/sim-lab/indooro_sim/spatial.py` `aisle_at`: the same guard (it is a port of the reference).
- Tests first: `spatial/reference/test_spatial_model.py` (NaN, +inf, -inf, one finite control) and `tools/sim-lab/tests/test_spatial_vectors.py` (same cases against `indooro_sim.spatial`; or a new small test file next to it).
- `spatial/README.md` and `spatial/DIVERGENCES.md` section 7: one line each that non-finite input yields null, TypeScript conforms since EP-131.

## Capabilities

### Modified Capabilities
- `spatial-store-model`: one ADDED requirement. The capability itself is still inside the unarchived change `define-spatial-store-model` (EP-02), so it is not in `openspec/specs/` yet; archive EP-02 before this change (or archive both in order).

## Impact

- Files: `spatial/reference/spatial_model.py`, `spatial/reference/test_spatial_model.py`, `tools/sim-lab/indooro_sim/spatial.py`, `tools/sim-lab/tests/test_spatial_vectors.py`, `spatial/README.md`, `spatial/DIVERGENCES.md`. About 40 changed lines. Cloud class 1 (`python3 -I -m unittest discover -s spatial/reference`, `pytest tools/sim-lab/tests/test_spatial_vectors.py`).
- Lane `spatial` (spec, reference, vectors); the sim-lab port file is touched as a port of the reference, as in `add-simulation-lab-core` task 2.2.
- Depends on EP-131 (merged, the TypeScript rule) and EP-02 (the capability).
- Callers: `run_vectors.py:148`, `storegen/validate.py:320` and two sim-lab tests only pass finite cell centres; no caller changes behaviour.
- NOT in the change: vectors or the vector schema (cannot carry NaN), the Swift runner (it derives no aisles, `add-swift-spatial-conformance-runner`), the TypeScript runner (done in EP-131), `derive` (non-finite layout elements are covered by `spatial/DIVERGENCES.md` section 2), results for finite input.
- Status `blocked-team`: TD-27 (below). The change contradicts no spec and no AD (AD-x list has no rule on `aisle_at`; "or null" is consistent with the new text), but EP-131 recorded it as a cross-runner decision for the team and this planner does not take it.
