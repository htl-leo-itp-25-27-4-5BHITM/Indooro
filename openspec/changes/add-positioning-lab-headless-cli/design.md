## Context

- The Lab's computation is pure: `runPositioning({run, campaign, config, options, calibrationRuns})` returns an `EvaluationResult` (`src/positioning/pipeline.ts`). `runImport({fileName, text, mapping?, knownBeaconIds, timeFormat?})` returns an `ImportOutcome` with `samples`, `references`, `provenance` and `suggested` (`runName`, `kind`, `origin`, `role`, `deviceId`). It uses `crypto.subtle` through `sha256Hex` (`src/core/hash.ts`), available in Node 22 (package `engines` `^22.13.0 || ^24.0.0`).
- The UI glue that is not reusable from a script: `CampaignListPage.save` builds the `Campaign` (`floorPlan` with `scale ?? defaultScale()`, `beacons`, `pathLoss: {...DEFAULT_PATH_LOSS}`); `buildRunFromOutcome` and `guessOrigin` (`src/ui/pages/workflow/importRun.ts`) build the `MeasurementRun`. `newId` (`src/core/ids.ts`) is random, `runImport` stamps `importedAt` with `new Date()`, `runPositioning` stamps `computedAt` with `new Date()`.
- Result serialisation already exists: `buildResultsJson(ReportInput)` (`src/report/exports.ts`, format `indooro-positioning-lab-results/1`) and `resultsToCsv`. `buildLimitations(ReportInput)` (`src/report/reportModel.ts`) produces the facts-only limitation list used by the report.
- `tsx` is a devDependency, `tsconfig.json` has `"types": ["node", "vite/client"]`, Vitest runs `src/**/*.test.ts` in the `node` environment with `src/test/setup.ts` (fake IndexedDB). So code under `src/cli/` is typechecked by `npm run typecheck`, tested by `npm test`, and never bundled by Vite (the bundle starts at `index.html`).
- AD-6: the Lab's algorithms are approximations, not decision tools. AD-5 and `extend-positioning-lab-for-benchmarks` (EP-11) widen origin labelling (`measured|external|simulated`). Today `DataOrigin = "real" | "synthetic"` (`src/core/types.ts:18`).

## Goals / Non-Goals

Goals:
- One command that turns recording + layout into the same numbers the browser shows, as JSON, reproducibly.
- Usable in CI: stable exit codes, no prompts, no network, no browser, stdout carries only the result.
- Honest output: origin, unit, warnings and limitations are part of the result; the engine is named.
- No fork of the evaluation code: the CLI calls the existing functions.

Non-goals: see "What is NOT in the change" in the proposal. Additionally: no new metrics, no new algorithm parameters on the command line except an override file, no interactive column mapping (CSV/JSON files that need a manual mapping must be converted or use the automatic mapping; if the automatic mapping misses a required field the command fails with exit 2).

## Decisions

### 1. Location and runner

`tools/beacon-lab/src/cli/` run with `tsx` (`"cli": "tsx src/cli/main.ts"`). Alternatives: (a) `tools/beacon-lab/scripts/` (listed in `tsconfig` include but also home of the dead `generate:samples` reference; EP-11 removes that script and may add `scripts/`); (b) compile with `tsc` to `dist-cli/` and run with `node` (adds a build step and a second tsconfig); (c) a separate package (duplicates `package-lock.json`). `src/cli/` gives typecheck and Vitest for free and needs no config change; `tsx` is already pinned in `package-lock.json`. Cost: `src/` now contains Node-only code; guarded by decision 6.

### 2. Headless builders (`headless.ts`)

```ts
export interface HeadlessInput {
  recording: { fileName: string; text: string };
  layout?: { fileName: string; json: unknown };          // absent => demoFloorPlan()
  calibration?: { fileName: string; text: string }[];
  algorithm: AlgorithmId;
  configOverride?: DeepPartial<PositioningConfig>;       // from --config file
  options: EvaluationOptions;                            // matching + toleranceSec
  pathLoss?: { rssiAt1m: number; pathLossExponent: number };   // source "manual"
  scale?: { metersPerUnit: number; confirmedNote?: string };
  origin?: DataOrigin; kind?: RunKind;
  now: Date;
}
export interface HeadlessOutput { campaign: Campaign; runs: MeasurementRun[]; result: EvaluationResult; layoutIssues: DataIssue[]; importIssues: DataIssue[]; }
export async function evaluateHeadless(input: HeadlessInput): Promise<HeadlessOutput>;
```

Steps: (1) layout: `floorPlanFromIndooroLayout(json, fileName)`; any issue with `severity: "error"` stops with `CliDataError`. (2) Campaign: `id "cli-campaign"`, `name` from layout shop name or file name, `date = now.toISOString().slice(0,10)`, `device` from the run's `deviceId` or `""`, `pathLoss` `{...DEFAULT_PATH_LOSS}` unless `--rssi-at-1m` and `--exponent` are both given (then `source: "manual"`; the existing pipeline warning about manual models applies). (3) Scale: `floorPlan.scale ?? defaultScale()`; `--meters-per-unit` replaces `metersPerUnit` and `confirmed` stays `false` unless `--confirm-scale "<note>"` is given with a non-empty note (same rule as the UI: metres only after the scale was confirmed with a note; `MapScale` fields are `metersPerUnit`, `confirmed`, `note`). (4) Each file goes through `runImport` with `knownBeaconIds` from the campaign; a failed outcome (`ok === false`) throws `CliDataError` carrying `provenance.issues`. (5) Run construction mirrors `buildRunFromOutcome` but with id `run-<first 12 hex of sha256>`; the evaluation run has role `evaluation`, calibration runs role `calibration` and id `cal-<n>-<sha12>`. `kind` from `--kind`, else `outcome.suggested.kind`, else `walk` (the default of the Lab's import wizard is not reproduced; the choice is recorded in `cli.resolved.kindSource` as `flag|file|default`, and the result carries the existing interpolation warning). (6) Timestamps: `provenance.importedAt`, `createdAt` and `result.computedAt` are overwritten with `now` so that `--now` makes the whole JSON byte-identical between runs; without `--now` the real clock is used.

Origin resolution: `--origin` if given; else `outcome.suggested.origin`; else the same rule as `guessOrigin` (file name starting `synthetic`/`synthetisch` gives `synthetic`, otherwise `unknown`, following the rule of extend-recording-format-provenance that undeclared data is never `real`). An Indooro recording's session-line origin arrives as `outcome.suggested.origin`. The result records the source (`flag|file|filename|default`) in `cli.resolved.originSource`. The CLI does not invent `external` or `simulated`; if EP-11 widens `DataOrigin`, the flag accepts the values of the exported array `DATA_ORIGINS` from `headless.ts`, which EP-11 updates next to the type.

### 3. Output (`output.ts`)

`buildResultsJson(reportInput, {includeEstimates})` is called unchanged with `toolVersion = TOOL_VERSION` (`src/data/export.ts`), `gitCommit` from `--git-commit` or `null`, `generatedAt = now`. The returned string is parsed and two keys are added, then re-serialised with 2-space indentation and a trailing newline:

```json
{
  "format": "indooro-positioning-lab-results/1",
  "...": "all existing keys unchanged",
  "limitations": ["..."],
  "cli": {
    "name": "beacon-lab-cli", "version": 1,
    "engine": "lab-approximation",
    "engineNote": "Lab-Algorithmen sind Näherungen, keine Portierung der iOS-Schätzer; nicht als Entscheidungsgrundlage geeignet (AD-6).",
    "resolved": { "algorithm": "...", "origin": "...", "originSource": "...", "kind": "...", "kindSource": "...", "scaleConfirmed": false, "unit": "LE", "pathLossSource": "default", "referenceMatching": "...", "toleranceSec": 1 },
    "inputs": [{ "role": "evaluation", "fileName": "...", "sha256": "..." }],
    "gates": { "evaluated": [{ "metric": "median", "op": "<=", "limit": 3.5, "unit": "LE", "value": 2.9, "passed": true }], "passed": true }
  }
}
```

Adding keys to a JSON object is additive for existing consumers; `format` is not renamed. `--format csv` writes `resultsToCsv([result])`. `--include-estimates` passes through to `buildResultsJson`. File names in `inputs` are base names only (no directory paths, which can contain user names).

### 4. Gates (`gates.ts`)

Flags: `--max-median`, `--max-p90`, `--max-failure-rate` (0..1), `--min-within3` (0..1), `--min-epochs` (integer, `metrics.epochsWithTruth`). Metric names map to `ErrorMetrics` fields `median`, `p90`, `failureRate`, `within3`, `epochsWithTruth`. Rules: a threshold is compared in the metric's own unit (`metrics.unit`, `LE` or `m`); the gate entry records that unit so a reader sees "3.5 LE". A metric value that is `null`, `NaN` or absent fails the gate with `value: null` (no references must never pass a quality gate). All gates are evaluated and reported, not only the first failing one. Gates do not suppress or edit warnings. Rationale: AD-1 style metrics need all failures counted; a gate that skips epochs would hide failures.

Alternative considered: a baseline file with tolerance (regression gate, EP-61 `add-benchmark-regression-gate` for the Swift benchmark). Not here: absolute thresholds plus the golden file are enough for the Lab and avoid a second baseline mechanism.

### 5. Exit codes and streams

| Code | Meaning |
|---|---|
| 0 | evaluation done, all gates passed (or none given) |
| 1 | usage error (unknown flag, missing `--recording`, bad number); usage text on stderr |
| 2 | data error: unreadable file, blocking import issues, invalid layout, no samples, algorithm needs calibration runs but none was given |
| 3 | `LeakageError` from the pipeline (calibration/evaluation overlap) |
| 4 | at least one gate failed (result is still written) |

stdout contains only the result unless `--out` is given (then nothing). Human-readable warnings and issues go to stderr, one per line, German as in the Lab. `main.ts` is a thin wrapper around `runCli(argv, io): Promise<number>` where `io = {readFile, writeFile, stdout, stderr, now}` so tests inject fakes and never spawn a process except in one smoke test.

### 6. No browser dependencies

`src/cli/**` may import `src/core`, `src/data` (except `store.ts`; `export.ts` is imported only for `TOOL_VERSION`, `downloadText` is never called), `src/positioning`, `src/report/{reportModel,exports}.ts` and `node:` modules. It must not import React, `src/ui/**` (one exception: `src/report/reportModel.ts` imports the pure data module `src/ui/components/metricDefinitions.ts`, which only has a type import of `src/core/types`; the closure test allows exactly that file from `src/ui/`), `src/map/**`, `src/report/ReportPreview.tsx` (note: `src/report/index.ts` re-exports it, so the CLI imports the two files directly, not the barrel) or touch `window`, `document`, `indexedDB`. A Vitest test reads the source of every `src/cli/*.ts`, follows relative imports transitively and fails if `react`, `react-dom`, any `ui/` module other than `ui/components/metricDefinitions`, `../map/`, `ReportPreview` or `data/store` appear in the closure. This is a text check, not a bundler, and is documented as such.

### 7. Determinism and the golden file

With `--now 2026-01-01T00:00:00.000Z` the JSON is fully determined by inputs: ids come from content hashes, `runPositioning` is pure apart from `computedAt`, and `configHash` already excludes timestamps. The golden test runs `runCli` on `samples/synthetic-indooro-recording.jsonl` and `samples/layout-synthetic-testraum.json` (both committed, labelled synthetic) with `--algorithm weighted-centroid --now ...` and compares to `samples/cli/expected-weighted-centroid.json` with numbers compared to 1e-9 relative tolerance and everything else exact. `npm run cli:golden` regenerates the file (explicit, reviewable commit); the test never writes. Rationale for tolerance: `Math.hypot` and `Math.log10` are not guaranteed bit-identical across Node versions.

### 8. CI

One step in job `test` of `.github/workflows/beacon-lab.yaml` after `npm test`: run the CLI on the sample with gates (`--max-failure-rate 1 --min-epochs 1`, deliberately loose: the sample is synthetic and the step proves the plumbing, not accuracy) and `jq -e '.cli.engine == "lab-approximation"'`. `jq` is preinstalled on `ubuntu-latest`. No new job, no artefact upload, no baseline commit by CI.

## Data shapes

See decision 3 for output and decision 2 for the input record. Exported types: `CliOptions`, `GateSpec`, `GateResult`, `CliIo`.

## Error cases

- Recording unreadable or empty: exit 2, message with base file name.
- `runImport` returns `ok: false`: exit 2, issues listed on stderr with their `code` and message (for example `mixed-time-formats`).
- Layout JSON invalid: exit 2 (`layout-invalid`, `layout-json` as in the UI).
- Recording beacons unknown to the layout: not an error; the pipeline already adds a warning (`Beacon-ID(s) ... unbekannt`), which stays in `result.warnings`.
- `knn-fingerprint` without `--calibration`: exit 2 with a clear message (the pipeline would otherwise produce only failures with a warning); with calibration runs that overlap the evaluation file: exit 3.
- `--config` file with unknown keys: exit 1 (strict allow-list of the keys in `DEFAULT_POSITIONING_CONFIG`); values are merged with defaults and must pass a numeric/enum check; no silent clamping.
- Zero epochs with truth: result is written, `warnings` already say so, gates on missing values fail, exit 4 only if a gate was requested, else 0.

## Risks

- A CLI that prints Lab numbers invites quoting them as app accuracy. Mitigation: `cli.engine`, `engineNote`, `limitations`, origin and unit travel with the numbers; docs state that EP-09's benchmark is the decision tool.
- Source-level import closure test can drift; mitigated by testing from an explicit allow-list and by the smoke test that runs `tsx` in a clean environment without DOM globals (`environment: node`).
- `src/report/index.ts` pulls React through `ReportPreview`; importing the barrel by mistake would load React in Node and still work, hence the closure test.
- Golden file churn when EP-11 changes origin texts: the golden contains `origin`, not display text, so it is stable; if EP-11 widens `DataOrigin` the file still holds `real`/`synthetic` values of the sample.

## Migration

None. New files plus two scripts. No data migration, no change to stored campaigns or bundles.

## Open questions for the team

1. Should the CLI later accept a campaign bundle (`indooro-positioning-lab/campaign-bundle`, `src/data/export.ts`) so a browser campaign can be re-evaluated headless? Left out because it needs the leakage and path-loss fit state of a stored campaign.
2. Should `--fit-path-loss` (calibration from calibration runs with `calibrateFromRuns`) be added, or is a manual model enough until the first real campaign exists?
3. Which gate values, if any, should CI use on the committed synthetic sample once EP-61 defines the benchmark gate (to avoid two sets of thresholds)?
