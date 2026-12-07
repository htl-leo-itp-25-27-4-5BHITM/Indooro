## 0. Preconditions

- [x] 0.1 Confirm EP-87 is on `eng/integration`: `grep -n "aisle_walking_correct_share" tools/beacon-lab/src/report/exports.ts` finds the column; otherwise stop.
- [x] 0.2 Baseline: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/report src/cli` passes.
- [x] 0.3 Re-run the consumer check: `grep -rn "aisle_correct_share\|aisle_walking" scripts spatial tools/sim-lab swift --include=*.py --include=*.swift --include=*.ts` shows no reader of the beacon-lab CSV; if one appears, adapt it in this change. Also `grep -rn "resultsToCsv\|origin_label" tools/beacon-lab/src tools/beacon-lab/e2e tools/beacon-lab/docs`: the only assertions on CSV text are `report.test.tsx` (lines ~97-107), `origins.test.ts` (~37), `aisle.test.ts` and `cli/main.test.ts`; the first two use results without `aisle` and stay unchanged; the e2e specs only check the download file name.

## 1. Test first

- [x] 1.1 In `tools/beacon-lab/src/report/aisle.test.ts` change "CSV gets aisle_correct_share..." to expect the last four header cells `[aisle_correct_share, aisle_epochs, aisle_walking_correct_share, aisle_label]` and the last cell `SIMULIERT · Lab-Näherung`, with and without `runs`; cell count equals header count.
- [x] 1.2 Update the mixed-list test (the row without aisle now ends with `,,,,`) and add the `unknown` origin test (use `makeResult("a", "unknown", { aisle })`; the row contains the quoted cell `"HERKUNFT UNBEKANNT, keine Messung · Lab-Näherung"`, so do not use a naive `split(",")` for this row; assert the quoted text and that the unquoted row has header-count cells after a CSV-aware parse or by stripping the quoted cell first). Keep "CSV header is unchanged without `aisle`" untouched.
- [x] 1.3 In `tools/beacon-lab/src/cli/main.test.ts` (test "--format csv gets the aisle columns only with a layout") also assert that the data row with a layout contains `Lab-Näherung`, (the data row's last cell is exactly `SIMULIERT · Lab-Näherung`, the origin of the simulated sample), and that the demo-plan CSV does not.
- [x] 1.4 `npx vitest run src/report/aisle.test.ts src/cli/main.test.ts`: the new assertions fail.

## 2. Implementation

- [x] 2.1 In `tools/beacon-lab/src/report/exports.ts` add `const AISLE_LAB_LABEL = "Lab-Näherung"`, append `"aisle_label"` to the aisle header group and `r.aisle ? \`${runs ? resultOriginLabel(r, runs) : originLabel(r.origin)} · ${AISLE_LAB_LABEL}\` : null` to the row (`originLabel` and `runOriginLabel` are already imported from `../core/origin` on line 1, and `resultOriginLabel` is a private helper in the same file at line 10: no new import).
- [x] 2.2 Task 1.4 passes. `npx vitest run src/report src/cli` passes, including the golden test `src/cli/golden.test.ts` (unchanged).
- [x] 2.3 `tools/beacon-lab/docs/CLI.md`: in the aisle paragraph (line ~79) name the new column `aisle_label` and its content, and add to the `--format json|csv` row (line 40) that the CSV carries it whenever a layout gives an aisle figure.
- [x] 2.4 `docs/engineering/routine/SCENARIO-MATRIX.md`: change the EP-87 row "Simulated run is labelled" from `partial` to the covering tests (add `tools/beacon-lab/src/report/aisle.test.ts::CSV ... aisle_label`) and add rows for the four new scenarios. The matrix cites the test title "CSV gets aisle_correct_share, aisle_epochs and aisle_walking_correct_share with `aisle`" (also in the `partial` text): if task 1.1 renames the test, update every matrix citation to the new title.

## 3. Verification

- [x] 3.1 `cd tools/beacon-lab && npx tsc --noEmit && npm test`.
- [x] 3.2 `cd tools/beacon-lab && npm run test:load` (two parallel runs; the 3-hour rule: beacon-lab tests must stay stable under load).
- [x] 3.3 `npx -y @fission-ai/openspec@1.3.1 validate label-lab-aisle-figure-in-csv-export --strict` and `validate --all --strict`.
- [ ] 3.4 PR description: no golden file and no other runner changed; quote open question 1 of design.md.
- [ ] 3.5 (Mensch: archive order) `positioning-lab` exists only in the unarchived change `add-lab-aisle-correctness-metric`. Archive that change first, then this one. Do not run `openspec archive` in this change.
