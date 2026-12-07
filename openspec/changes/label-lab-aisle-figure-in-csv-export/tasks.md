## 0. Preconditions

- [ ] 0.1 Confirm EP-87 is on `eng/integration`: `grep -n "aisle_walking_correct_share" tools/beacon-lab/src/report/exports.ts` finds the column; otherwise stop.
- [ ] 0.2 Baseline: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/report src/cli` passes.
- [ ] 0.3 Re-run the consumer check: `grep -rn "aisle_correct_share\|aisle_walking" scripts spatial tools/sim-lab swift --include=*.py --include=*.swift --include=*.ts` shows no reader of the beacon-lab CSV; if one appears, adapt it in this change.

## 1. Test first

- [ ] 1.1 In `tools/beacon-lab/src/report/aisle.test.ts` change "CSV gets aisle_correct_share..." to expect the last four header cells `[aisle_correct_share, aisle_epochs, aisle_walking_correct_share, aisle_label]` and the last cell `SIMULIERT · Lab-Näherung`, with and without `runs`; cell count equals header count.
- [ ] 1.2 Update the mixed-list test (the row without aisle now ends with `,,,,`) and add the `unknown` origin test (quoted cell parses back, contains "Lab-Näherung"). Keep "CSV header is unchanged without `aisle`" untouched.
- [ ] 1.3 In `tools/beacon-lab/src/cli/main.test.ts` (test "--format csv gets the aisle columns only with a layout") also assert that the data row with a layout contains `Lab-Näherung`, and that the demo-plan CSV does not.
- [ ] 1.4 `npx vitest run src/report/aisle.test.ts src/cli/main.test.ts`: the new assertions fail.

## 2. Implementation

- [ ] 2.1 In `tools/beacon-lab/src/report/exports.ts` add `const AISLE_LAB_LABEL = "Lab-Näherung"`, append `"aisle_label"` to the aisle header group and `r.aisle ? \`${runs ? resultOriginLabel(r, runs) : originLabel(r.origin)} · ${AISLE_LAB_LABEL}\` : null` to the row (import `originLabel` from `../core/origin`).
- [ ] 2.2 Task 1.4 passes. `npx vitest run src/report src/cli` passes, including the golden test `src/cli/golden.test.ts` (unchanged).
- [ ] 2.3 `tools/beacon-lab/docs/CLI.md`: in the aisle paragraph (line ~79) name the new column `aisle_label` and its content.
- [ ] 2.4 `docs/engineering/routine/SCENARIO-MATRIX.md`: change the EP-87 row "Simulated run is labelled" from `partial` to the covering tests (add `tools/beacon-lab/src/report/aisle.test.ts::CSV ... aisle_label`) and add rows for the four new scenarios.

## 3. Verification

- [ ] 3.1 `cd tools/beacon-lab && npx tsc --noEmit && npm test`.
- [ ] 3.2 `cd tools/beacon-lab && npm run test:load` (two parallel runs; the 3-hour rule: beacon-lab tests must stay stable under load).
- [ ] 3.3 `npx -y @fission-ai/openspec@1.3.1 validate label-lab-aisle-figure-in-csv-export --strict` and `validate --all --strict`.
- [ ] 3.4 PR description: no golden file and no other runner changed; quote open question 1 of design.md.
- [ ] 3.5 (Mensch: archive order) `positioning-lab` exists only in the unarchived change `add-lab-aisle-correctness-metric`. Archive that change first, then this one. Do not run `openspec archive` in this change.
