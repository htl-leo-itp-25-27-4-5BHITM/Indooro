## Why

The unarchived change `add-lab-aisle-correctness-metric` (EP-87, PR #518) requires in `specs/positioning-lab/spec.md:82` that "every display and export of the aisle figure" shows the origin of the run and the label "Lab-Näherung", and its scenario "Simulated run is labelled" says that the Positioning page, the report and the **CSV export** each show "SIMULIERT" and "Lab-Näherung" next to the aisle figure. Verified 2026-12-07 against the code:

- `resultsToCsv` (`tools/beacon-lab/src/report/exports.ts:75-95`) appends only the numeric columns `aisle_correct_share`, `aisle_epochs`, `aisle_walking_correct_share`. The text "Lab-Näherung" appears nowhere in the CSV. The existing `origin` column holds the code (`simulated`), not the label "SIMULIERT"; `origin_label` carries the label but only when the caller passes `runs` (the UI), not in the headless CLI (`src/cli/output.ts:52` calls `resultsToCsv([out.result])`).
- `src/report/aisle.test.ts:59-66` checks the columns and values only; `docs/engineering/routine/SCENARIO-MATRIX.md` (EP-87, "Simulated run is labelled") is `partial` for exactly this reason.
- The JSON export already carries the label (the `aisle.note` starts with "Lab-Näherung", asserted in `aisle.test.ts`), and the Positioning page and report assert it. Only the CSV is short.

The spec scenario is right (a bare share in a CSV that is pasted into a thesis table loses its caveat); the code is incomplete. Source: PR #518 "Found, not fixed".

## What Changes

- `resultsToCsv` adds one column `aisle_label`, directly after `aisle_walking_correct_share`, only when some result has `aisle` (the existing rule: no empty columns otherwise). Cell value for a result with `aisle`: `<origin label> · Lab-Näherung` (for example `SIMULIERT · Lab-Näherung`); empty cell for a result without `aisle`. The origin label is `resultOriginLabel(r, runs)` when `runs` is given, else `originLabel(r.origin)` (so the CLI and the UI use the same words as the page).
- Without any `aisle` the header and the rows are byte-identical to today.
- `aisle.test.ts` asserts the new column and value, the unchanged header without `aisle`, the mixed list and the CLI path; `docs/CLI.md` and `SCENARIO-MATRIX.md` are updated.

## Capabilities

- Modified: `positioning-lab` (ADDED requirement "Results CSV labels the aisle figure"). The capability exists only in the unarchived change `add-lab-aisle-correctness-metric` (same situation as EP-131), so the delta is ADDED and merges at archive time, after that change.

## Impact

- Files: `tools/beacon-lab/src/report/exports.ts`, `tools/beacon-lab/src/report/aisle.test.ts`, `tools/beacon-lab/src/cli/main.test.ts` (one assertion), `tools/beacon-lab/docs/CLI.md`, `docs/engineering/routine/SCENARIO-MATRIX.md` (one row). About 60 changed lines. Cloud class 1.
- CSV consumers checked (grep over `scripts/`, `spatial/`, `tools/sim-lab/`, `swift/`, `tools/beacon-lab/src`): nothing parses the beacon-lab results CSV by position or by name. `scripts/field/*` read comparison JSON; sim-lab `aisle_epochs`/`aisle_correct` are unrelated Python metric keys; the only readers are the two callers (`ReportPage.tsx:117`, `cli/output.ts:52`) and the tests. Tests that assert on CSV text: `aisle.test.ts` and `cli/main.test.ts` (listed), `report.test.tsx` (~97-107) and `origins.test.ts` (~37), which use results without `aisle` and need no change; e2e specs (`workflow.spec.ts:240`, `planning.spec.ts:42`) only check the download file name. `docs/CLI.md:40` (the `--format csv` row) is also touched. The origin label source is `ORIGIN_PRESENTATION` in `src/core/origin.ts` (`simulated` is `SIMULIERT`, `unknown` is `HERKUNFT UNBEKANNT, keine Messung`). The CLI golden file `samples/cli/expected-weighted-centroid.json` is JSON and has no `aisle` (demo plan), so it does not change. Appending the column at the end keeps all existing column positions.
- Overlap: EP-131 (`make-aisle-label-at-total-for-non-finite-input`, merged) changes `aisleLabelAt` and `aisleCorrectness.ts` only; no overlap with `exports.ts`. EP-87 is the base; EP-29 (headless CLI) is merged and unaffected beyond the one CLI assertion.
- Shared gates: beacon-lab tests must stay stable under load (3-hour rule): `npm run test:load` in `tools/beacon-lab` is part of the verification.
- Not in the change: a comment header line in the CSV (breaks RFC 4180 readers), JSON, Positioning page, report text, thresholds, any change to `aisleCorrectness.ts`, Python or sim-lab.
