## Why

The Positioning Lab (`tools/beacon-lab`) can only be used through the browser. Audit 02 section 6 states "No CLI, no batch runner, no benchmark harness" and "CI regression gates on quality: none". Concretely:

- The evaluation pipeline is pure TypeScript and already runs in Node: `runPositioning` (`src/positioning/pipeline.ts`), `runImport` (`src/data/import.ts`), `floorPlanFromIndooroLayout` (`src/data/layout.ts`), `buildResultsJson` and `buildLimitations` (`src/report/`). The Vitest suite runs it with `environment: "node"` (`vite.config.ts`). Only the glue that builds a `Campaign` and a `MeasurementRun` lives in React code (`src/ui/pages/CampaignListPage.tsx`, `src/ui/pages/workflow/importRun.ts`), so a script cannot reuse it without importing UI modules.
- A recording from a field day cannot be turned into metrics without opening a browser, importing the file by hand and exporting. That cannot be repeated, diffed or run by a cloud session or a CI job.
- `.github/workflows/beacon-lab.yaml` runs typecheck, unit tests, build and Playwright, but nothing that exercises the whole pipeline on a committed recording and compares the numbers. A change to `algorithms.ts`, `filters.ts` or `import.ts` that shifts the metrics is only caught if a unit test happens to pin that value.
- `package.json` has a dead script `generate:samples` (`tsx scripts/generate-samples.ts`, directory absent). `tsx` is already a devDependency (`^4.23.15`) and `tsconfig.json` already includes `scripts`, so a Node entry point needs no new dependency.

AD-6 keeps the Lab as "viewer and report tool" whose own algorithms are "lab approximations ... not used for decisions". The decision tool for the iOS estimators is the Swift replay CLI plus the benchmark harness (EP-09). A Lab CLI must therefore not look like a second decision tool. Its output has to say, in a field of its own, that the numbers come from the Lab's approximations and carry the origin and the unit of the data.

## What Changes

- New Node entry point `tools/beacon-lab/src/cli/main.ts` with the command `evaluate`: reads one recording (Indooro JSON Lines, Lab JSON or CSV, the formats `runImport` already accepts), an Indooro layout JSON (or `--demo-plan` for the built-in fictional market), optional calibration recordings for the fingerprint algorithm, an algorithm and optional config overrides; runs the unchanged `runPositioning`; writes machine-readable results as JSON (and optionally the one-row CSV of `resultsToCsv`) to a file or stdout.
- New pure module `src/cli/headless.ts` that builds `Campaign` and `MeasurementRun` without React, IndexedDB or the DOM (the headless counterpart of `CampaignListPage.save` and `buildRunFromOutcome`), with deterministic ids and an injectable clock (`--now`).
- Output keeps the existing results schema `indooro-positioning-lab-results/1` (`buildResultsJson`) and adds one additive top-level object `cli` (tool version, resolved arguments, `engine: "lab-approximation"`, gate outcome) and the report model's `limitations` list. Origin, unit (`LE` or `m`) and warnings of every result are kept as they are today; nothing is dropped to make a gate pass.
- Optional quality gates `--max-median`, `--max-p90`, `--min-within3`, `--max-failure-rate`, `--min-epochs` that make the process exit with code 4. A gate on a missing value (for example no reference points) fails. Gates compare in the unit the result reports.
- Fixed exit codes (0 ok, 1 usage, 2 data or import error, 3 leakage, 4 gate failed), diagnostics on stderr, results only on stdout or in `--out`.
- A golden-file test and one CI step in `.github/workflows/beacon-lab.yaml` that run the CLI on the committed synthetic sample recording and compare against `samples/cli/expected-weighted-centroid.json` with a numeric tolerance. The golden file changes only by an explicit command.
- Documentation `tools/beacon-lab/docs/CLI.md`, README table row, and a note in `docs/ALGORITHMS.md` boundary text (Lab CLI is not the benchmark).

## Capabilities

### New Capabilities
- none.

### Modified Capabilities
- `positioning-lab`: added requirements only (headless evaluation, output labelling, exit codes and gates, determinism, no browser dependencies). The capability is introduced into `openspec/specs/` when `add-positioning-lab` is archived; this change uses `## ADDED Requirements` with names that do not collide with that change or with `extend-positioning-lab-for-benchmarks`, so it applies in any order.

## Impact

- New: `tools/beacon-lab/src/cli/{main.ts,args.ts,headless.ts,gates.ts,output.ts}` with tests, `tools/beacon-lab/docs/CLI.md`, `tools/beacon-lab/samples/cli/expected-weighted-centroid.json`.
- Edited (small, additive): `tools/beacon-lab/package.json` (scripts `cli` and `cli:golden`; no dependency change), `tools/beacon-lab/README.md` (command table), `tools/beacon-lab/docs/TESTING.md` (CLI tests line, without hard-coded counts), `.github/workflows/beacon-lab.yaml` (one step in job `test`).
- No change to `src/positioning/**`, `src/data/**`, `src/report/**`, `src/core/**`, the UI, the backend, iOS, the OpenAPI contract or the database. The CLI imports them; it does not modify them.
- Dependencies by EP id: none hard. Soft EP-11 (`extend-positioning-lab-for-benchmarks`): EP-11 extends `DataOrigin` (`src/core/types.ts`) and the origin texts. The CLI treats the origin as an opaque value of `DataOrigin` and prints it unchanged, so it works before and after EP-11; only the `--origin` flag's accepted values come from one exported constant that EP-11 can extend. Not a precondition.
- Shared files that can conflict: `tools/beacon-lab/package.json` and `.github/workflows/beacon-lab.yaml` (EP-11 removes the dead `generate:samples` script and extends the workflow path filter; this change touches different lines), `tools/beacon-lab/README.md`. Lane `beaconlab` (`tools/beacon-lab/**`): one writing session at a time; the workflow file is outside the lane glob and is edited by this change only in one added step.
- Cloud class 1: everything runs on Linux with Node (`npm ci`, `npm test`, `npm run cli`).
- Not in this change: running the Swift estimators (that is `indooro-replay` of EP-09), benchmark result import (EP-11), path-loss calibration fitting from the CLI, report HTML or PDF, batch runs over many files, a published npm package or `bin` entry, any use of the CLI output as a decision (it states `lab-approximation`), reading from IndexedDB or campaign bundles, changing any estimator or metric.
