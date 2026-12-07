## 0. Preconditions

- [x] 0.1 Confirm EP-11, EP-29 and EP-101 are on `eng/integration`: `ls tools/beacon-lab/src/spatial/spatialModel.ts tools/beacon-lab/src/positioning/aisleMetrics.ts tools/beacon-lab/src/cli/headless.ts` and `grep -n usableContinuousTruth tools/beacon-lab/src/positioning/pipeline.ts`. If one is missing, stop.
- [x] 0.2 Check the merge freeze: `tools/beacon-lab/**` merges wait for the fix of the `ReportPage.test.tsx` flake (CLOUD-ROUTINE 3h). Read `routine/LOG.md` for its state. Implement and open the PR anyway; do not merge during the freeze and do not edit `ReportPage.test.tsx`.
- [x] 0.3 Boundary check (TD-18/TD-19): `grep -n -i "spread\|aisleProb\|confidence\|ECE" openspec/changes/add-lab-aisle-correctness-metric/specs/positioning-lab/spec.md` shows only the exclusion sentences. After implementing, `grep -n -i "spread\|aisleProb" tools/beacon-lab/src/positioning/aisleCorrectness.ts` gives 0 lines. If an acceptance needs the spread, stop and set the change `blocked-team`.
- [x] 0.4 Measure the size of `tools/beacon-lab/samples/*layout*` and the demo layout (`ls -l`); replace the 2 MB guess of design decision 5 with the measured maximum plus margin and write the number with command and date into design.md.
- [x] 0.5 Baseline: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/positioning src/cli src/report` passes. Write the result into the PR description.
- [x] 0.6 Create branch `eng/add-lab-aisle-correctness-metric` from `eng/integration`.

## 1. Types and pure metric (tests first)

- [x] 1.1 Add tests `tools/beacon-lab/src/positioning/aisleCorrectness.test.ts` for all scenarios of requirement "Evaluation results report aisle correctness from positions only" (8/1/1 split, failed in denominator, truth outside aisle, NaN position) on a two-aisle layout built in the test. Run `npx vitest run src/positioning/aisleCorrectness.test.ts`: fails.
- [x] 1.2 Add test for "Walking epochs are reported separately" (hold of 5 wrong epochs, 10 correct walking epochs) and for the "exploratory" scenario (30 epochs).
- [x] 1.3 Add types `AisleCorrectness`, `AisleShares4` and optional `EvaluationResult.aisle` and `Campaign.layoutDocument` to `tools/beacon-lab/src/core/types.ts`.
- [x] 1.4 Implement `tools/beacon-lab/src/positioning/aisleCorrectness.ts` with `computeAisleCorrectness(estimates, model, { holds, minEpochs })` using `aisleLabelAt` and `wilsonInterval`; no segmentation code. Tests 1.1 and 1.2 pass.
- [x] 1.5 Add an exported helper `unwrapLayoutDocument(json)` (accepts `{layout: {...}}`) in `src/data/layout.ts` or `src/spatial/spatialModel.ts` without changing any derivation rule; test "Wrapped layout documents are accepted".
- [x] 1.6 Consistency test: for the epochs of a fixture, `computeAisleCorrectness(...).all` equals `aisleShares(...)` of `aisleMetrics.ts` built from the same labels (same partition definition).

## 2. Pipeline

- [x] 2.1 Tests in `src/positioning/pipeline.test.ts`: with `aisleModel` the result has `aisle`; without it the result object has no `aisle` key (`"aisle" in result` is false) and `configHash` is unchanged (no model); layout without aisles gives zero epochs and the note; `metersPerUnit` 0.5 adds the cell-grid warning; a simulated run with a continuous track gets `aisle` with the origin note.
- [x] 2.2 Add optional `aisleModel` to `RunPositioningArgs`; compute `aisle` after step 6 from `estimates` and `runHolds(run)`; add the warnings; `configHash` does not include the model (the layout is an input like the floor plan, covered by `campaign`; if reproducibility needs it, add `layoutSha` only when a model is given).
- [x] 2.3 `npx vitest run src/positioning` passes.

## 3. Layout document and CLI

- [x] 3.1 Tests for the CLI in `src/cli/headless.test.ts`: `--layout` with a two-aisle layout and a simulated fixture gives `results[0].aisle.model.aisleCount` 2; without `--layout` the output has no `aisle` key and equals the output of the base commit for every other value (save it before the change in task 0.5 as `$TMPDIR/cli-before.json`). `src/cli/golden.test.ts` runs WITH `--layout`: after 3.2 regenerate the golden file with `npm run cli:golden` and check that the diff adds only the `aisle` block.
- [x] 3.2 `src/cli/headless.ts`: derive the model from `input.layout.json` (unwrapped) and pass it; no new flag, no gate in `gates.ts`.
- [x] 3.3 `src/ui/pages/CampaignListPage.tsx` and `src/ui/pages/PlanPage.tsx`: store the parsed layout JSON as `campaign.layoutDocument` (dropped with an info issue above the measured size limit of task 0.4). Add a test in `PlanningPage.test.tsx`-style (new file `src/ui/pages/layoutDocument.test.tsx`) that an imported layout is kept on the campaign.
- [x] 3.4 Update `docs/CLI.md` (one paragraph: aisle figure appears with `--layout`).
- [x] 3.5 `npx vitest run src/cli src/ui/pages` passes.

## 4. Display and exports

- [x] 4.1 Tests: `src/report/reportModel.ts` row "Im richtigen Gang" with share, interval and epoch count; CSV header unchanged without `aisle`; with `aisle` extra columns `aisle_correct_share`, `aisle_epochs`, `aisle_walking_correct_share`; JSON export contains `aisle`; a simulated run shows "SIMULIERT" and "Lab-Näherung" (`src/report/origins.test.ts` style); no pass/fail mark.
- [x] 4.2 Implement in `src/report/reportModel.ts`, `src/report/exports.ts` and one row in `src/ui/pages/PositioningPage.tsx` (test in `PositioningPage.test.tsx`).
- [x] 4.3 `npx vitest run src/report src/ui/pages/PositioningPage.test.tsx` passes. Do not edit `src/ui/pages/ReportPage.test.tsx`.

## 5. Parity with the Python metric and docs

- [x] 5.1 Fixture `tools/beacon-lab/src/positioning/fixtures/aisle-parity.json` (ticks, truth, layout with two 2 m aisles whose rectangles equal the spatial segments) with hand-computed counts. Test that the Lab gives these counts, and write the Python counts of `field_stats.py` for the same data as constants in the test file with the command used to obtain them (`python3 scripts/field/field_stats.py ...`, command and date in a comment). The test does not run Python.
- [x] 5.2 `tools/beacon-lab/docs/METRICS.md`: new section "Gang korrekt" with the definition, denominator, walking figure, units (cells), the differences to `field_stats.py`, the Lab-Näherung label, and the sentence that no spread or aisle probability is used. Remove nothing else (docs lane: one writer; rebase on EP-30 if it merged).
- [x] 5.3 Fill `routine/SCENARIO-MATRIX.md` rows only in the bookkeeping commit of `DONE` (CLOUD-ROUTINE 3h), not here.

## 6. Final verification

- [x] 6.1 `cd tools/beacon-lab && npm run typecheck && npm test` pass; paste the summary lines.
- [x] 6.2 `cd tools/beacon-lab && npm run build` passes.
- [x] 6.3 `git diff --stat origin/eng/integration -- tools/sim-lab spatial scripts/field` is empty.
- [x] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate add-lab-aisle-correctness-metric --strict` passes.
- [x] 6.5 PR text names: the merge freeze, the boundary to TD-18/TD-19 (task 0.3 output), and that all figures are `simulated` or Lab approximations.
