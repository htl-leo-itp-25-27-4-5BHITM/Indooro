## 0. Preconditions

- [ ] 0.1 TD-27 is answered by the team (yes: null for all runners). Without it, do not start.
- [ ] 0.2 EP-131 is merged (TypeScript rule). Check `grep -n "isFinite" tools/beacon-lab/src/spatial/spatialModel.ts`.
- [ ] 0.3 `grep -rn "aisle_at(" --include=*.py spatial tools scripts` lists only `run_vectors.py`, `storegen/validate.py` and tests; none passes a possibly non-finite value.

## 1. Tests first

- [ ] 1.1 In `spatial/reference/test_spatial_model.py` add `test_aisle_at_non_finite_is_none` using the model of `test_two_shelf_blocks_form_one_vertical_aisle`: NaN x, NaN y, +inf, -inf give None; `aisle_at(model, 1e300, 4.5)` gives None; `(3.5, 4.5)` still gives `V2_0`. Run `python3 -I -m unittest discover -s spatial/reference -p 'test_*.py' -v`: the new test fails (ValueError / OverflowError).
- [ ] 1.2 In `tools/sim-lab/tests/test_spatial_vectors.py` (or `tools/sim-lab/tests/test_spatial_aisle_at.py`) add the same cases against `indooro_sim.spatial.aisle_at` with `pytest.mark.parametrize`. Run (after `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]"`, as in `.github/workflows/sim-lab.yaml`) `pytest tools/sim-lab/tests/test_spatial_vectors.py -q`: new cases fail.

## 2. Implementation

- [ ] 2.1 `spatial/reference/spatial_model.py` `aisle_at`: first statement `if not (math.isfinite(x) and math.isfinite(y)): return None`.
- [ ] 2.2 `tools/sim-lab/indooro_sim/spatial.py` `aisle_at`: the same statement.
- [ ] 2.3 Update the docstrings ("... else None; None for a non-finite coordinate").
- [ ] 2.4 `spatial/README.md` (aisleAt row or API list) and `spatial/DIVERGENCES.md` section 7: one sentence each; TypeScript conforms since EP-131, no vector can carry it.

## 3. Verification

- [ ] 3.1 `python3 -I -m unittest discover -s spatial/reference -p 'test_*.py' -v` passes.
- [ ] 3.2 `python3 -I spatial/reference/run_vectors.py --check` passes (vectors unchanged).
- [ ] 3.3 `pytest tools/sim-lab/tests -q` passes (same install as 1.2; the full folder, as the CI job runs it).
- [ ] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate return-null-from-aisle-at-for-non-finite-input-in-python-and-sim-lab --strict` and `validate --all --strict` pass.

## 4. After merge

- [ ] 4.1 (Mensch: archive order) Archive `define-spatial-store-model` (EP-02) before this change, so that the ADDED requirement finds `spatial-store-model` in `openspec/specs/`; then archive this change. The routine does not run `openspec archive`.
