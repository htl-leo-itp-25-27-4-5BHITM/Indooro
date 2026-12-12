## Context

Verified state of `tools/beacon-lab` (React 19, TypeScript, Vite, Vitest, Playwright; CI `.github/workflows/beacon-lab.yaml` with path filter `tools/beacon-lab/**` and workflow file only):

- Routing: hash router `#/` and `#/c/<campaignId>/<page>` with `PageId` union and `PAGES` list in `src/ui/router.ts`; every page is campaign-scoped; `App.tsx` `Shell` computes `hasSynthetic` from `campaign.floorPlan.origin` and run origins and shows a banner.
- Origins: EP-03 is merged: `DataOrigin = "real" | "synthetic" | "simulated" | "external" | "unknown"` and `RecordingOrigin = "measured" | "external" | "simulated" | "unknown"` in `tools/beacon-lab/src/core/types.ts:26,29` (`measured` maps to `real`; `unknown` = format `/2`, no session line or no `origin`, never measured evidence); `OriginBadge` was `real | synthetic` before and `OriginBadge` and `ORIGIN_LABEL` ("SYNTHETISCH", "ECHTDATEN") in `src/ui/components/Badge.tsx`; pages pass `origin` to `PageHeader`; `RunSelect` appends " · SYNTHETISCH"; `src/report/*` carries the synthetic notice. `extend-recording-format-provenance` (EP-03) will extend the type and the importer; the union above is final; this change tests exhaustiveness at compile time.
- Position comparison: `src/data/positionComparison.ts` exports `POSITION_COMPARISON_SCHEMA = "indooro-position-comparison/1"`, `parsePositionComparison`, `PositionComparison { origin: "synthetic" | "field", methods[], warnings[], summaryMismatches[] }`; metrics are recomputed with `computeErrorMetrics` and `computeDynamicMetrics` and checked against the tool's summary; no UI page imports it. Sample `samples/synthetic-position-comparison.json` exists.
- Metrics in `src/positioning/metrics.ts` (type 7 percentiles, failures counted outside thresholds, `jumpRate` default 2 m/s), uncertainty in `uncertainty.ts`; no aisle metric; `src/planning/walkable.ts` has the lab's own blocking rule (`entrance`, `anchor`, `other` do not block), to be aligned by `define-spatial-store-model`.
- Replay: `src/ui/pages/ReplayPage.tsx` plus `src/map` shows truth, estimate and active beacons for one run.
- `package.json` line 18 `"generate:samples": "tsx scripts/generate-samples.ts"`: the file does not exist (`tools/beacon-lab/scripts/` absent).
- Lab docs: `docs/ALGORITHMS.md` states the algorithms are principle-level and not field calibrated; `docs/TESTING.md` hard-codes "521 Tests in 47 Dateien" and "23 Tests" for Playwright.
- The benchmark artefacts this change consumes are defined elsewhere: result schema and metric vectors by `add-positioning-benchmark-harness` (`tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json`, `schema/samples/{valid,invalid}`, `vectors/metrics/*.json`, `--keep-replay` outputs: `<base>.jsonl` with truth, `<base>.layout.json`, `<base>.comparison.json`), `indooro-position-comparison/2` by `add-positioning-strategy-interface`.

## Goals / Non-Goals

Goals:
- Make the Lab a reliable viewer and inspector for benchmark results and v3 recordings, with an origin label that cannot be missed.
- Show N-strategy comparisons, error over time and aisle errors without a second source of algorithm truth.
- Keep every existing Lab behaviour for measured campaigns.

Non-Goals:
- Re-implementing Swift estimators in TypeScript or letting Lab estimates feed decisions.
- Computing or storing baselines, gates or verdicts (the benchmark owns them).
- Defining the origin type, the recording parser or the debug-stream producer.

## Decisions

### D1 Provenance guarantee (AD-5, AD-6)
Component `ProvenanceBadge` (`src/ui/components/ProvenanceBadge.tsx`) renders one badge per origin present in the data shown on the page. One table `ORIGIN_PRESENTATION: Record<DataOrigin, {label, title, tone}>` is the only source of text: `measured` "GEMESSEN" (stored as `real`; EP-03 keeps `real` as the Lab value of `measured`, so "ECHTDATEN" is replaced), `unknown` "HERKUNFT UNBEKANNT, keine Messung" (new: `/2` recordings must not look measured), `external` "EXTERN: <Datensatz>" (dataset id from `source`), `simulated` "SIMULIERT", legacy `synthetic` "SYNTHETISCH". The union type makes the table exhaustive at compile time; a test enumerates every value. The `Shell` renders a provenance bar below the header on every route, including `#/` and the benchmark section, whenever the loaded data contains any origin other than `measured`, and a neutral "keine Daten geladen" otherwise; the bar cannot be dismissed. `PageHeader`, `RunSelect`, tables of metrics, charts, the report HTML and exports (CSV column `origin`, JSON field) take their text from the same table. A page that shows metrics from several origins shows one badge per row/series and never a pooled aggregate across origins.

### D2 Benchmark result import (`src/data/benchmarkResult.ts`)
`parseBenchmarkResult(text): {ok, result?, issues[]}` validates `indooro-benchmark-result/1` with a hand-written validator (the Lab has no JSON Schema library and gets none) and is tested against the shared samples read with `fs` from `../sim-lab/benchmark/schema/samples/{valid,invalid}` (paths relative to the Lab root; the test fails with a clear message when the sibling directory is missing). Issues use the Lab's `DataIssue` with codes `benchmark-json`, `benchmark-schema`, `benchmark-version` (unsupported major), `benchmark-origin-missing`, `benchmark-cell`. Unknown optional fields are kept untouched and ignored. Results are held in the app state (`LabContext`) and not persisted: importing again after reload is cheap and avoids an IndexedDB version bump.

### D3 Benchmark pages (`src/ui/pages/benchmark/`)
Route extension in `router.ts`: `#/benchmark`, `#/benchmark/<page>` with `BenchmarkPageId = "overview" | "compare" | "runs"`; `Route` gets `section: "campaign" | "benchmark"`, existing campaign routes unchanged (tests in `router.test.ts` extended). Sidebar gets a group "Benchmark".
- `overview`: file drop for result files, shows `label`, suite, corpus version and hash, simulator version, replay binary identity, audit checks table (passed/failed/`missing`), warnings, "exploratory" cells.
- `compare`: table of strategies by gated metric (aisle-correct, wrong-aisle, failure, jump, P50/P90/P95, standing jitter, time to first fix, recovery time) for a chosen scenario family and scenario, mean with 95 percent interval and `n`, paired differences between two chosen strategies from the file, worst-family headline as in the benchmark report. Strategy names come from the file and are displayed as "iOS-Kern (Swift): <id>". A fixed callout says "Lab-Algorithmen sind Näherungen und nicht Grundlage von Entscheidungen; Entscheidungen beruhen auf dem Benchmark." The page recomputes nothing statistical: it displays the numbers of the file.
- `runs`: import of one kept run (D4) for inspection.

### D4 Per-run inspection (`indooro-position-comparison/2` + recording)
`src/data/positionComparison.ts` is extended: schema detection `/1` or `/2`; `/2` yields `methods[]` for N strategies with per-epoch `{t, position|null, spreadM?, confidence?, aisleId?, aisleProb?, valid}`. Truth is taken from the file when present (as in `/1`) or from a loaded recording matched by file base name (`<base>.comparison.json` + `<base>.jsonl`) and cross-checked by `recordingSha256` when both give one; mismatch is an error. `simlab benchmark run --keep-replay` keeps the comparison file of the **blind copy** of the recording (truth lines removed, simulator `source` values replaced, see `replay_adapter.strip_for_estimator`), so its `recording.sha256` is the hash of that blind copy, not of the kept `<base>.jsonl`. The pairing therefore accepts a recording when the file's hash equals the SHA-256 of the recording itself **or** of the blind copy the Lab recomputes from it exactly as `strip_for_estimator` writes it (truth lines dropped, `source` reduced to `kind`, `generator`, `version` plus `seed` 0, `scenarioId` and `parameterHash` "blind", keys sorted, compact separators, ASCII escapes, one line per record, final newline); any other hash is refused. Layout from the recording's companion `<base>.layout.json` or the campaign's floor plan. The Lab recomputes the benchmark metrics of a run (`src/positioning/benchmarkMetrics.ts`: 1 Hz epoch grid, zero-order hold, validity and freshness, four-way aisle partition, jumps including outages, calibration, jitter, time to first fix) and must reproduce `tools/sim-lab/benchmark/vectors/metrics/*.json` exactly (tolerance 1e-9 on rates, 1e-6 on metres); a difference between the Lab's figures and the file's `summary` is shown as `summaryMismatches` (existing mechanism). Views: error over time per strategy (line chart, failures as gaps, truth speed band, outage windows when the recording declares them); aisle errors (confusion table truth aisle by estimated aisle, and the floor plan with wrong-aisle epochs as markers coloured by strategy); both show the provenance bar and the run's `source` (scenario, seed, or dataset citation). Show all four aisle shares together and display the harness’s aisle reliability, expected calibration error and radius coverage with counts. For aggregate percentiles display the pooled-epoch figures and run-level intervals from the result.

### D5 Aisle metrics without a second algorithm
`src/positioning/aisleMetrics.ts` imports the aisle segmentation from `src/spatial/spatialModel.ts` and implements only the metric on top of it. That module is a **TS port of the spatial reference aisle segmentation** (`spatial/reference/spatial_model.py`: footprint, outline, walkable cells, components, aisle segments, `aisle_at`), conformance-tested against the shared vectors `spatial/vectors/*.json` (grid, blocked rows, components, aisles, `aisleAt`); **no own labelling rules**. Entrance and target access derivation is not ported (not needed for the metrics); the vector test skips those keys with that stated reason. The port is a conforming adopter (as the Swift port of EP-04 is), not a fifth rule set; a change of the rule changes vectors, reference and all adopters together (AD-4). `admin-ui` is not touched (bundle budget).

### D6 Belief and aisle-posterior view
`src/data/estimatorDebug.ts` parses `indooro-estimator-debug/1` (JSON Lines, provisional contract owned by the producer change): `{"type":"header","schema":"indooro-estimator-debug/1","strategy":"gridBayes","cellSizeM":1,"recordingSha256":"..."}`, then per epoch `{"type":"belief","t":12.0,"cells":[[x,y,p],...],"aisles":[[id,p],...],"offsetDb":-3.0}` with the top cells covering at least 95 percent mass. The Replay page gains an optional layer "Belief" (cell heat at the replay time and an aisle posterior bar) when a debug file whose `recordingSha256` matches the run is loaded; without a file the layer is absent and the page text says "Keine Debug-Daten geladen". A sample file and a parser test fix the contract on the consumer side; the producer (`indooro-replay --debug-stream` or the strategy change) is out of scope and an Open Question.

### D7 Role of the Lab's own algorithms
No estimator code is added. `docs/ALGORITHMS.md` gets a lead paragraph "Rolle" (Lab-Näherungen, nicht iOS, nicht entscheidungsrelevant; Entscheidungen: Benchmark `tools/sim-lab/docs/BENCHMARK.md`), the `compare` page shows the callout of D3, and the Lab's `ComparePage` title gains the suffix "(Lab-Näherung)". Existing Lab pages and metrics for measured campaigns are not changed.

### D8 Cleanup and docs
Remove the `generate:samples` entry from `package.json`; add a test (`src/data/packageScripts.test.ts`) that every `package.json` script whose command names a file under `scripts/` refers to an existing file. Replace the hard-coded counts in `docs/TESTING.md` with the commands that produce them. Update `README.md` (new section "Benchmark-Ansicht") and `docs/ARCHITECTURE.md` (new modules). `docs/IOS_INTEGRATION_SPEC.md` is owned by `extend-recording-format-provenance` and not touched.

### D9 CI
`.github/workflows/beacon-lab.yaml`: add `tools/sim-lab/benchmark/schema/**` and `tools/sim-lab/benchmark/vectors/**` to both `paths` lists, so a schema or vector change runs the Lab's conformance tests. No other workflow change.

### D10 Samples and tests
Add `samples/benchmark-result-sample.json` (copy of one valid sample of the harness), `samples/position-comparison-v2-sample.json` with `samples/position-comparison-v2-sample.jsonl` and `.layout.json`, and `samples/estimator-debug-sample.jsonl`; each carries origin `simulated` and the label. Vitest: parsers, router, `ProvenanceBadge` exhaustiveness, benchmark metrics against vectors, aisle confusion, chart data builders (pure functions tested; charts themselves by Testing Library smoke). Playwright `e2e/benchmark.spec.ts`: import sample result and run, assert the provenance bar text on every visited page (`#/`, `#/benchmark`, `#/benchmark/compare`, `#/benchmark/runs`, one campaign page), the comparison table, the error-over-time chart and the aisle confusion table, and that no page shows a pooled aggregate across origins.

## Risks / Trade-offs

- Dependence on three unfinished interfaces (origin type, TS spatial runner, `/2` fields). Mitigation: preconditions with commands; parsers isolated in `src/data`.
- A permanent provenance bar uses screen space. Accepted: it is the point of AD-5.
- Duplicate metric code (Python and TypeScript). Mitigation: shared vectors are mandatory and fail CI on either side (D9).
- Users may read Lab approximations as decisions. Mitigation: fixed callouts, naming, docs.

## Migration Plan

Additive for data and routes; `real`/`synthetic` handling stays; EP-03 kept `real` as the Lab value of `measured` (no alias decision left). IndexedDB schema unchanged. Rollback: revert; no stored data depends on it.

## Test Strategy

- Linux cloud: `cd tools/beacon-lab && npm ci && npm run typecheck && npm test && npm run build`; `npx playwright install chromium` and `npm run test:e2e` as in `beacon-lab.yaml` (ubuntu-24.04).
- macOS/Xcode and devices: none.
- Human: a short usability check of the comparison page with a team member (Mensch).

## Definition of Done

- All Vitest tests and the new Playwright spec pass; `npm run build` passes.
- Metric vectors of the benchmark pass in the Lab; shared schema samples pass and fail as labelled.
- Provenance bar present on every route in the e2e test.
- `package.json` has no script that refers to a missing file; docs updated.
- `npx -y @fission-ai/openspec@1.3.1 validate extend-positioning-lab-for-benchmarks --strict` passes.

## Open Questions

- BLOCKER for the aisle part: location and API of the TypeScript spatial-model runner (from `define-spatial-store-model`) and the field names of `indooro-position-comparison/2`.
- Resolved by merged EP-03: `real` stays as the Lab value of `measured`; `unknown` is a fifth value that D1 must present.
- Who produces `indooro-estimator-debug/1` and in which flag? Proposed owner: `add-grid-bayes-position-estimator` (no change exists yet); non-blocking because the view degrades to "Keine Debug-Daten geladen".
- Should benchmark results be persisted in IndexedDB later? Not now.
