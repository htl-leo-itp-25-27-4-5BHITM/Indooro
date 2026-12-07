## 0. Preconditions

- [ ] 0.1 Confirm EP-87 is on `eng/integration`: `grep -n "labelOf" tools/beacon-lab/src/positioning/aisleCorrectness.ts` shows the guard; if the file is missing, stop.
- [ ] 0.2 Merge freeze: `tools/beacon-lab/**` merges wait for the `ReportPage.test.tsx` flake fix (CLOUD-ROUTINE 3h). Read `routine/LOG.md`; open the PR anyway, do not merge during the freeze.
- [ ] 0.3 Baseline: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/spatial src/positioning` passes.

## 1. Test first

- [ ] 1.1 In `tools/beacon-lab/src/spatial/spatialModel.test.ts` add a describe "aisleLabelAt is total" with the three scenarios of requirement "Aisle label lookup is total" on a small layout built in the test (one vertical aisle). Cases: NaN x, NaN y, `Infinity`, `-Infinity`, finite point in the aisle (non-zero), finite point on a shelf (0), point outside the grid (0). Use `toBe(0)` so `undefined` fails.
- [ ] 1.2 Run `npx vitest run src/spatial/spatialModel.test.ts`: the NaN cases fail.

## 2. Fix

- [ ] 2.1 In `tools/beacon-lab/src/spatial/spatialModel.ts` add `if (!Number.isFinite(x) || !Number.isFinite(y)) return 0;` at the start of `aisleLabelAt` and extend its doc comment ("non-finite coordinate: 0"). Task 1.1 passes.
- [ ] 2.2 In `tools/beacon-lab/src/positioning/aisleCorrectness.ts` delete `labelOf` and the "does NOT return 0 for NaN" comment; call `aisleLabelAt` directly (lines 51-55, 69, 80).
- [ ] 2.3 `npx vitest run` in `tools/beacon-lab` passes, including `aisleCorrectness.test.ts:77` (unchanged) and the benchmark tests. `grep -n "labelOf" tools/beacon-lab/src -r` is empty.

## 3. Verification

- [ ] 3.1 `cd tools/beacon-lab && npx tsc --noEmit && npm test`.
- [ ] 3.2 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 3.3 PR description: state that no vector and no other runner changed, and quote open question 1 of design.md.
