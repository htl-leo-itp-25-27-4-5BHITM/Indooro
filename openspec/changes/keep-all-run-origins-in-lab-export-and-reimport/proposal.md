## Why

The Positioning Lab exports run origin faithfully (`DataOrigin`: `real`, `synthetic`, `simulated`, `external`, `unknown`, `tools/beacon-lab/src/core/types.ts:26`) but two of its re-import paths understand only two of the five values. Reproduced 2026-12-07 in a scratch copy (Vitest 3.2.4, demo campaign `createDemoCampaign()`, run `demo.runs[2]` with `origin` overwritten, `parseCampaignBundle(JSON.stringify(campaignBundle(camp,[run])))`, `runImport({fileName:"x.csv", text: samplesToCsv(run)})`, `guessOrigin("x.csv", suggested?.origin)`):

| run origin | bundle parses | CSV `suggested.origin` | wizard preselects |
|---|---|---|---|
| `real` | yes | `real` | `real` |
| `synthetic` | yes | `synthetic` | `synthetic` |
| `simulated` | NO: `Herkunft (origin) fehlt oder ist ungültig.` | `undefined` | `real` (GEMESSEN) |
| `external` | NO, same error | `undefined` | `real` (GEMESSEN) |
| `unknown` | NO, same error | `undefined` | `real` (GEMESSEN) |

- EP-165: `parseCampaignBundle` (`tools/beacon-lab/src/data/export.ts:103`) tests `r.origin !== "real" && r.origin !== "synthetic"`. A campaign that holds an imported simulated recording (`indooro-recording/3`), an external dataset or an undeclared recording exports through `OverviewPage.tsx:125` a bundle the Lab itself cannot load again. Data loss on the one backup/hand-over path.
- EP-166: `samplesToCsv` (`export.ts:146`, documented "Re-importable by runImport"; `referencesToCsv` at `:155` writes the column too but is not an import format, `runImport` gives `missing-column`) writes an `origin` column, but `MetaCollector.add` (`data/import.ts:420-423`) recognises only `synthetic` and `real`; the JSON reader (`import.ts:712`) likewise. The wizard (`ui/pages/workflow/ImportWizard.tsx:37`, `importRun.ts:39-45`) then falls back to `real` ("GEMESSEN"). A simulated or external CSV that was exported and re-imported is therefore stored as a measurement unless the user notices the select. Project rule (`CLOUD-ROUTINE.md` section 0, spec `positioning-lab` provenance requirements): simulated or external data is never presented as measured.
- The headless CLI already follows the honest rule: `docs/CLI.md:35` ("eine Herkunft ohne ausdrückliche Erklärung gilt nie als `real`", default `unknown`). Only the browser wizard still defaults to `real`.

EP-166 is folded into this change (same five-value set, same test matrix, same files `export.ts`/`import.ts`).

## What Changes

- `parseCampaignBundle` accepts every value of `DataOrigin`; a missing or any other value stays an error (`bundle-run`, message unchanged). One shared constant `DATA_ORIGINS` (today in `src/cli/origins.ts`) moves to `src/core/origin.ts` and is used by bundle parser, CSV/JSON import and CLI.
- CSV and JSON import map every origin spelling back: `real`/`echt`/`echtdaten`/`measured`/`gemessen`, `synthetic`/`synthetisch`, `simulated`/`simuliert`, `external`/`extern`, `unknown`/`unbekannt`. A non-empty value outside this set counts as `unknown` with a warning (the origin is never guessed). A file with several distinct values takes the least-measured one (order `unknown`, `synthetic`, `simulated`, `external`, `real`) and gets the warning `mixed-origin-column`. Every non-`real` result adds a warning (`synthetic-origin-column` stays as is for `synthetic`; new `origin-column-not-measured` for `simulated`, `external`, `unknown`; new `origin-column-unrecognised`).
- The wizard preselects the origin from the file when the file states one (all five values), and otherwise `unknown` instead of `real` (file-name heuristic `synthetic*`/`synthetisch*` stays, it only moves toward non-measured). `real` is chosen by the file (`origin` column `real`) or by the user.
- Tests: bundle round trip over five origins, CSV round trip over five origins (samples), JSON field, mixed and unrecognised values, wizard default (`DataPage.test.tsx`), docs `docs/IMPORT_FORMATS.md`.

## Capabilities

- `positioning-lab`: ADDED requirements (capability is not yet archived; its base requirements live in the unarchived change `add-positioning-lab`, so MODIFIED has nothing to copy from; same convention as EP-87, EP-101, EP-103, EP-137).

## Impact

- Files: `tools/beacon-lab/src/core/origin.ts`, `src/cli/origins.ts` (re-export), `src/data/export.ts`, `src/data/import.ts`, `src/ui/pages/workflow/importRun.ts`, `src/ui/pages/workflow/ImportWizard.tsx`; tests `src/data/export.test.ts`, `src/data/import.test.ts`, `src/ui/pages/DataPage.test.tsx`; docs `tools/beacon-lab/docs/IMPORT_FORMATS.md`. About 250 to 400 changed lines, cloud class 1, lane `beaconlab`.
- Dependencies: none hard. Soft: EP-101 (same `import.ts`, different hunks), EP-137 and EP-103 (merged; their gates are reused).
- Shared gates: beacon-lab golden files (`samples/cli/expected-weighted-centroid.json`, `src/cli/golden.test.ts`) must stay byte-identical (the golden run reads a `.jsonl` recording and passes `--origin synthetic`; no CSV/JSON path); rule 3h: `npm run test:load`.
- Behaviour change to note in the PR: importing a CSV or JSON file with no origin declaration now preselects `unknown` (was `real`). One click on the select gives `real`. Existing tests that pin the old default (`DataPage.test.tsx:39,58`) change.
- NOT in the change: the file-name suffix `-synthetisch` of exports, the `indooro-recording` origin path (`resolveRecordingOrigin`, already correct), the comparison-file importer (`positionComparison.ts`), a per-row origin inside one run, e2e specs (they select the origin explicitly or take it from the recording), Android.
