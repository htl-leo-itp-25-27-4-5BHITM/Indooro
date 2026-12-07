## 0. Preconditions

- [x] 0.1 Re-read the three narrowing sites: `grep -n 'r.origin !== "real"' tools/beacon-lab/src/data/export.ts` (one hit near line 103), `grep -n '"synthetisch"' tools/beacon-lab/src/data/import.ts` (line ~422), `grep -n '"real"' tools/beacon-lab/src/ui/pages/workflow/importRun.ts tools/beacon-lab/src/ui/pages/workflow/ImportWizard.tsx`. If the code differs, adjust the tasks, not the spec.
- [x] 0.2 Baseline: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm test && npm run typecheck` passes.
- [x] 0.3 Re-run the reproduction of proposal.md in a scratch copy (copy `tools/beacon-lab` plus sibling dirs `channel/`, `recording/`, `spatial/` to a folder outside the repo so that `../../../../channel/...` resolves): the table of five origins shows the three failing rows for `simulated`, `external`, `unknown`.
- [x] 0.4 Open question 1 of design.md (default `unknown`) is answered or the plan default is used. Do not implement D7 differently without a note in the PR.

## 1. Tests first

- [x] 1.1 `tools/beacon-lab/src/data/export.test.ts`: add `it.each(["real","synthetic","simulated","external","unknown"])` round trip through `campaignBundle` and `parseCampaignBundle` with `{ ...demo.runs[2], origin }`: `bundle.runs[0].origin` equals the origin, no issues. Add a test for missing origin and `"measured"` (issue code `bundle-run`, no bundle).
- [x] 1.2 Same file, `samplesToCsv / referencesToCsv`: `it.each` over five origins, `runImport` of `samplesToCsv`, expect `suggested.origin` equals the origin, and for the three non-measured ones the issue code `origin-column-not-measured`; `real` has no origin warning. `referencesToCsv` is not an import format (reproduced 2026-12-07: `runImport` of it gives `missing-column`, no suggestion), so only assert that it writes `run.origin` in its `origin` column; the re-import claim is limited to `samplesToCsv`. Add a long-format CSV with `origin` `simulated` and the columns `refX`, `refY` in every row: `suggested.origin` is `simulated`.
- [x] 1.3 `tools/beacon-lab/src/data/import.test.ts`: mixed `real`+`simulated` gives `simulated` and `mixed-origin-column`; `banana` gives `unknown` and `origin-column-unrecognised`; empty cells ignored; aliases `simuliert`, `extern`, `unbekannt`, `gemessen`; the existing JSON test (line ~272) stays, add JSON `"origin":"external"` (warning `origin-column-not-measured`), and JSON root `real` with row origin `simulated` gives `simulated` plus `mixed-origin-column`.
- [x] 1.4 `tools/beacon-lab/src/ui/pages/DataPage.test.tsx`: change `guessOrigin("lauf.csv")` expectation (line ~39) to `unknown`, add `guessOrigin("lauf.csv","simulated")` `simulated` and `guessOrigin("run.jsonl")` `unknown`; in the wizard test (line ~58) the preselected value for `feld-lauf.csv` is `unknown`, then `fireEvent.change` the `import-origin` select to `real` before accepting and expect the stored run `real`. Add a test that drops `samplesToCsv` of a `simulated` run and expects the select `simulated` after "check" and the stored run `simulated`; and one that the user's choice survives the check.
- [x] 1.5 `cd tools/beacon-lab && npx vitest run src/data/export.test.ts src/data/import.test.ts src/ui/pages/DataPage.test.tsx`: the new assertions fail for the expected reasons.

## 2. Implementation

- [ ] 2.1 `tools/beacon-lab/src/core/origin.ts`: move `DATA_ORIGINS` (with the `satisfies` and the exhaustiveness check) here from `src/cli/origins.ts`, add `isDataOrigin`; `src/cli/origins.ts` re-exports `DATA_ORIGINS` and keeps `CliOrigin`.
- [ ] 2.2 `src/data/export.ts`: replace the two-value check by `!isDataOrigin(r.origin)`; fix the docstring of `samplesToCsv`.
- [ ] 2.3 `src/data/import.ts`: add `parseOriginCell` and the least-measured resolution; rewrite `MetaCollector.add`/`finish` per design D3 to D5; JSON root (line ~712) via the same function (D6). Keep the text of `synthetic-origin-column`.
- [ ] 2.4 `src/ui/pages/workflow/importRun.ts`: `guessOrigin` falls back to `unknown`; update its docstring. `ImportWizard.tsx`: initial `useState<DataOrigin>("unknown")`, hint text of the origin field says that without a statement in the file the origin stays `unknown` and `Echtdaten` must be chosen on purpose.
- [ ] 2.5 `tools/beacon-lab/docs/IMPORT_FORMATS.md`: origin spellings, new issue codes in the table next to `synthetic-origin-column` (line ~136), wizard default. `tools/beacon-lab/docs/IMPORT_FORMATS.md` line ~65 (JSON `origin` is now one of five values and mixed with row origins) and `tools/beacon-lab/docs/CLI.md:35` (the file suggestion `file` now also carries `simulated`, `external`, `unknown` from a CSV/JSON `origin` column; the default stays `unknown`). `docs/engineering/routine/SCENARIO-MATRIX.md`: add a section `## EP-165 keep-all-run-origins-in-lab-export-and-reimport` and a Summary row (precedent: EP-137 task 2.4) with one row per spec scenario naming the test titles of tasks 1.1 to 1.4; do this after the tests exist.
- [ ] 2.6 Task 1.5 now passes.

## 3. Final verification

- [ ] 3.1 `cd tools/beacon-lab && npm run typecheck && npm test` (includes `src/cli/golden.test.ts`; `samples/cli/expected-weighted-centroid.json` must be unchanged: `git diff --stat -- tools/beacon-lab/samples` is empty).
- [ ] 3.2 `cd tools/beacon-lab && npm run build`.
- [ ] 3.3 `cd tools/beacon-lab && npm run test:load` (rule 3h: two parallel runs, both green).
- [ ] 3.4 `grep -rn "import-origin" tools/beacon-lab/e2e` and read the hits: every e2e import either selects the origin or takes it from a recording; if one relied on the old `real` default, give it an explicit `selectOption("real")` (Playwright itself runs in CI; locally only if browsers are installed).
- [ ] 3.5 `npx -y @fission-ai/openspec@1.3.1 validate keep-all-run-origins-in-lab-export-and-reimport --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [ ] 3.6 PR description: quote open question 1 (default `unknown`) and the behaviour note; no golden file changed.
- [ ] 3.7 (Mensch: archive order) `positioning-lab` is not archived yet; archive `add-positioning-lab`, `add-lab-aisle-correctness-metric` and the other earlier Lab changes first, then this one. Do not run `openspec archive` in this change.
