# Audit 02: Positioning Lab, field tools, hardware facts, simulation gaps

Scope: `tools/beacon-lab/`, `scripts/field/*`, `docs/pilot-readiness/hardware/*`, `Beacons/`, OpenSpec changes `add-positioning-lab`, `establish-pilot-field-measurement`, `beacon-placement-planning`, open PR branches `origin/feat/messtag-debug-build` and `origin/docs/messtag`.
Baseline: worktree `docs/engineering-program` at `ea2a430e` (main `61a3ab4d`). Read-only on product code. All paths relative to repo root unless absolute.
Language of source docs is German; quoted terms are kept as in the source.

## 0. Executive summary

- The Lab is a well-tested, browser-first TypeScript tool. Its computational core (`src/core`, `src/data/synthetic.ts`, `src/positioning`, `src/planning`) is pure TS and **already runs headless in Node** (verified with `tsx`, see section 6). No CLI or batch runner exists.
- The Lab's algorithms are **independent TypeScript re-implementations that deliberately do not mirror iOS** (`docs/ALGORITHMS.md`: "Das Lab bildet die iOS-App also nicht 1:1 nach, sondern deren Prinzip"). There is no cross-language test vector between Lab and iOS.
- The only place where the **real iOS pipeline** is run on recorded data is the Swift tool `compare-positioning` (root `swift/indooro-EinkaeuferFinal/Package.swift`, `Positioning/CLI`, `Positioning/Compare`) driven by `scripts/field/compare_positioning.sh`. It is macOS-only, replays an `indooro-recording` JSONL, and writes `indooro-position-comparison/1` JSON that the Lab can read. It compares *two ways of calling the same `PositioningPipeline`* (current app path vs. `PositioningEngine`), not two algorithms.
- The synthetic signal model is simple: log-distance + static per-beacon bias + i.i.d. Gaussian noise + packet loss + sensitivity censoring (+ scenario specific bias fields). **No temporal correlation, no body shadowing, no wall/shelf attenuation in the generator, no device offset, no multipath beyond a sinusoidal bias field in one scenario.** Wall/shelf attenuation exists only in the placement simulator, as an optional constant (default 0 dB).
- Three more independent synthetic generators exist in Python (`make_synthetic_walk.py`, `make_synthetic_recordings.py`) with different parameters (-59 dBm @1 m, n = 2.2).
- No real recording exists anywhere. All accuracy numbers are synthetic.
- `indooro-recording/2` **is implemented** (Swift decoder/recorder on main, Python anonymization checker on main, Lab importer on main); `docs/IOS_INTEGRATION_SPEC.md` still says "Die App-Umsetzung erfolgt in einem separaten PR" and is stale. The recorder is DEBUG-only. The open branch adds a `shadow` line type, role `exploration` and `session.shadowMode`.
- No quality regression gate exists in CI. CI asserts only structural/behavioral properties and a few loose recovery bounds on synthetic data.
- Hardware: Accent Systems iBKS USB beacons (from the FSD Q&A), count 4 in the test room (documented as "vier vorhandene Beacons"), a slide says 5. TX power and advertising interval are **unknown**. A purchase of 12 Minew E8 is proposed but explicitly not placed.

## 1. Synthetic signal model (lab generator)

Source: `tools/beacon-lab/src/data/synthetic.ts` (509 lines), documented in `tools/beacon-lab/docs/SYNTHETIC_DATA.md`.

### 1.1 Formula (`generateSyntheticRun`, lines ~340-420)

Per beacon b, sample time t, walker position p(t):

```
d      = hypot(p(t) - pos_b) * metersPerUnit          (metersPerUnit from campaign.floorPlan.scale, default 1)
value  = trueRssiAt1m - 10 * n * log10(max(d, 0.1))
         + bias_b                                      static per beacon, ~ N(0, beaconBiasStdDb), drawn once
         + N(0, shadowingStdDb)                        i.i.d. per sample
         + spike                                       only if spikeProb > 0: with prob spikeProb: +-spikeDb*(0.6+0.4*U)
         + multipath field (if multipathAmplitudeDb>0) amp * sum_{3 comps} sin(k*(x*dirX+y*dirY)+phase) / sqrt(3/2)
         + toggle bias (only scenario jumping-between-beacons): +-toggleBiasDb, sign flips every togglePeriodSec, opposite sign on beacon B
if value < sensitivityDbm  -> sample not received (censoring)
rssi   = clamp(round(value), -105, -30)  (integer dBm, like iOS)
```

Packet loss: `rng() < packetLossProb` drops the sample (RNG draws happen before the drop, fixed order, so the stream is stable).

### 1.2 Parameters and defaults (`defaultScenarioConfig`)

| Parameter | Default | Where |
| --- | --- | --- |
| `trueRssiAt1m` (A) | -70 dBm | base |
| `truePathLossExponent` (n) | 2.6 | base |
| `shadowingStdDb` (sigma) | 3 dB | base |
| `sampleRateHz` | 2 Hz per beacon | base |
| `packetLossProb` | 0.05 | base |
| `extra.beaconBiasStdDb` | 1.5 dB | all scenarios |
| `extra.sensitivityDbm` | -100 dBm | all scenarios |
| stationary: `holdSec` / `transitSec` / `pointCount` / `pointSet` | 40 s / 5 s (no recording in transit) / 5 / "eval" | stationary |
| walk: `speedMps` / `refIntervalSec` | 1.1 m/s / 1 s | walk |
| multipath: `multipathAmplitudeDb` / `multipathWavelengthUnits` / `spikeProb` / `spikeDb` | 5 dB / 6 LE / 0.03 / 18 dB | multipath |
| jumping: `toggleBiasDb` / `togglePeriodSec` / `speedMps` / `durationSec` | 9 dB / 4 s / 0.4 / 60 s | jumping-between-beacons |
| dropout: `dropoutBeaconId` / `dropoutStart` / `dropoutEnd` | LAB-B08 / 60 s / 150 s | beacon-dropout |

Lab default *estimation* path-loss model (`src/core/defaults.ts` `DEFAULT_PATH_LOSS`): -72 dBm, n = 2.8 (mirrors iOS `StabilizedNavigationConfig`), flagged "unkalibriert". The generator truth (-70, 2.6) intentionally differs.

### 1.3 The eight scenarios (`SCENARIOS`, seeds in `DEFAULT_SEEDS`)

| id | kind | seed | key deviations from base |
| --- | --- | --- | --- |
| good-coverage | stationary | 1001 | base |
| poor-coverage | stationary | 1002 | sigma 5, 1 Hz, loss 0.55, only LAB-B01,B07,B09 active |
| high-noise | stationary | 1003 | sigma 8, loss 0.10 |
| beacon-dropout | stationary | 1004 | LAB-B08 silent 60-150 s |
| aisle-walk | walk | 1005 | route `WALK_ROUTE` ~61 LE, 1.1 m/s, ~55 s |
| jumping-between-beacons | walk | 1006 | only B03/B04, A=-66, n=2.4, sigma 2, 0.4 m/s, +-9 dB toggle |
| miscalibrated | stationary | 1007 | truth A=-62, n=2.0 vs lab default -72/2.8 |
| multipath | walk | 1008 | sigma 2, sinusoidal bias field amplitude 5 dB, spikes 3% x 18 dB |

### 1.4 Seeding and PRNG

`src/core/random.ts`: `mulberry32(seed)` + Box-Muller `gaussian`. One stream per run; per-beacon constants (bias, phase, field components) drawn first in beacon order, then samples drawn beacon by beacon. No clock, no `Math.random`. Timestamps/ids fixed (`SYNTHETIC_TIMESTAMP = 2026-01-01T00:00:00.000Z`); run id includes `fnv1aHex(campaign.id + stableStringify(config))`. Test asserts byte-identical output (`src/data/synthetic.test.ts`). Demo campaign seeds: 101, 102 (calibration), 201-204 (evaluation).

Caveat: one stream per run, drawn per beacon sequentially. Adding or removing a beacon changes all later draws, so layout variants do not share random numbers in the generator. (The placement simulator uses hashed per-(cell, epoch, beacon) noise, which does give common random numbers.)

### 1.5 Movement model

Piecewise-linear polyline `WALK_ROUTE` at constant speed, or back-and-forth segment (jumping scenario), or stationary holds at fixed point sets `EVAL_POINTS` / `CAL_POINTS` (8 aisle-centre points each, hardcoded to the fictional demo market). Ground truth is emitted in the iOS long-press protocol (two truth points per hold; one per second for walks). No pauses, turns, stops, human path planning or crowd model. Position is the phone position; no body, no orientation.

### 1.6 Sample rate and layout

2 Hz per beacon (1 Hz in poor-coverage), per-beacon random phase in [0, period). iOS delivers ranging ~1 Hz and RSSI via CoreBluetooth with its own timing; the generator does not model the advertising interval or iOS scan duty cycle. The scenario geometry is the built-in fictional demo market (`src/data/layout.ts` `demoFloorPlan`, 30 x 20 LE, 10 beacons `LAB-B01..B10`). Generation works for any campaign (`generateSyntheticRun(campaign, cfg, role)`), but the point sets and `WALK_ROUTE` are hardcoded for the demo market, so on another layout (for example a real Indooro layout) the walker would walk through shelves. **Walkers do not use the layout's walkable graph.**

### 1.7 Not modelled (documented in SYNTHETIC_DATA.md section 7 and confirmed in code)

Temporal correlation of fading; body shadowing; wall/shelf attenuation; per-device offsets; antenna orientation; advertising interval; iOS ranging vs. RSSI sources; beacon failures other than one scheduled dropout; interference; people density; beacon battery drift; multi-floor.

## 2. Algorithms, filters, temporal stabilizers, parity with iOS

### 2.1 Lab algorithms (`src/positioning/algorithms.ts`, `ALGORITHMS`, doc `docs/ALGORITHMS.md`)

| id | Method | Notes |
| --- | --- | --- |
| `strongest-beacon` | argmax RSSI, tie by smallest `beaconId` | no iOS counterpart |
| `weighted-centroid` | weights `10^(g*(rssi - rssi_max)/10)`, default g = 1 (`weightExponent`) | iOS uses a centroid only as the start value |
| `trilateration` | log-distance -> clamp 0.35-11 m -> robust LM/IRLS, Huber delta 0.85 m, weight 1/max(d,0.4), <= 100 iterations, start = inverse-distance centroid, rejects collinear geometry (ratio < 0.01), no clamp to floor plan | iOS: <= 10 damped Gauss-Newton steps (fixed damping 0.55 per docs), Huber 0.85 m, clamps to bounds, keeps centroid if it fits better, min 3 beacons, quality/freshness weights, confidence |
| `knn-fingerprint` | Euclidean in dBm over union of beacons, missing = -105 dBm, k = 3 (default), weights 1/(dist+1e-3) | fingerprints only from calibration runs; no iOS counterpart |

Filters (`filters.ts`): none, moving-average, EMA, median, trimmed-mean, scalar Kalman (Q 1, R 16 dB^2), optional Hampel (centred, offline). All causal except Hampel. These filter **RSSI in dB**. Temporal (`temporal.ts`): none, EMA (alpha 0.3), constant-velocity Kalman (accel std 0.5, meas std 3 m), speed gate (`maxSpeedMps`). Failures stay `null`, never held. Epochs (`epochs.ts`): `stepSec` 1, `windowSec` 2, `staleSec` 3 (iOS tick is 0.35 s, stale 2.0 s, warm-up 1.2 s).

### 2.2 iOS pipeline (read for comparison)

`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/`:
- `BeaconMeasurementStore.swift`: one Kalman filter per (beacon, source) on **distance** (`KalmanFilter(processNoise: 0.02, measurementNoise: 4.0)`), sources `ranging` (CoreLocation) and `rssi`, stale expiry.
- `PositioningPipeline.swift`: `rssiDistance = 10^((txPower - rssi)/(10 n))` clamped 0.35-11 m, quality = 0.42 stability + 0.33 sample count + 0.25 freshness, RSSI window of last 12 samples with min/max dropped (spec `mobile-positioning-navigation`).
- `BeaconPositionSolver.swift`: Float/`SIMD2<Float>`, weighted centroid start, <= 10 Gauss-Newton steps, bounds clamp.
- Imports: `Foundation`, `CoreGraphics`, `simd`, `IndooroModels`. Package platforms `.iOS("18.5")`, `.macOS(.v14)`; no Linux platform declared. Running it on Linux is **UNVERIFIED** and likely needs shims for `CoreGraphics`/`simd`. CI runs the package tests on `macos-latest` (`.github/workflows/ios.yaml`).

### 2.3 Parity verdict

- Lab algorithms are independent re-implementations; the filter space differs (dB-space vs. distance-space Kalman), solver differs (LM vs. fixed-damping GN, f64 vs. f32), weights/confidence absent, tick and window parameters differ. `docs/ALGORITHMS.md` states the differences explicitly (section 6 "iOS-Bezug", section 10 last bullet: Kalman parameters "nicht direkt vergleichbar"). The code has no iOS references beyond defaults (-72/2.8) and comments.
- `grep -i "parity|golden|test vector"` over Lab src/docs returns nothing. **No cross-language test vector between Lab and iOS exists.**
- Precedent for cross-language vectors exists elsewhere: the beacon placement planner mirrors Java (`StoreReadinessEvaluator`) and the editor overlay with shared vectors (`scripts/beacon-planner/export_vectors.py`, spec `beacon-placement-planning`: "same counts as the Python planner for shared test vectors"). That pattern is not applied to positioning.
- Real iOS code is exercised headlessly through `swift test` / `swift run compare-positioning` and the NavigationReplay tests, on macOS only.

## 3. Data formats

### 3.1 Campaign bundle (`src/data/export.ts`)

`schema: "indooro-positioning-lab/campaign-bundle"`, `schemaVersion: 1` (rejects higher). Contains campaign (floor plan, beacons, path-loss, scale) and raw runs with provenance. Error codes `bundle-json|shape|schema|version|campaign|floorplan|beacons|pathloss|runs|run|sample|sample-range|reference`. Exports also CSV (samples, references, estimates).

### 3.2 `indooro-jsonl` recording (what the iOS recorder writes; `src/data/import.ts`, `docs/IMPORT_FORMATS.md`)

One JSON object per line, `t` = Unix epoch seconds (float). Accepted `type` values (`JSONL_TYPES` at `import.ts:78`): `measurement`, `truth`, `layout`, `scan`, `step`, `heading`, `event`, `session`, `sync`.

| type | fields | Lab handling |
| --- | --- | --- |
| `measurement` | `t`, `source` (`rssi`/`ranging`), `beacon` (layout beaconId), `rssi` Int, optional `accuracy`, `proximity`, `txPower` | RSSI sample; **RSSI 0 discarded**; `accuracy`/`proximity` not carried; `source` kept per sample |
| `truth` | `t`, `x`, `y` (layout units), optional `marker` (`^M[0-9]{1,3}$`) | reference point; marker becomes label |
| `layout` | `t`, `revision`, optional `layoutId`, `shopName` | metadata only |
| `scan` | `t`, `major`, `minor`, `rssi` | counted `unmatched-ibeacon`, not a measurement |
| `step`, `heading`, `event` | - | ignored, counted |
| `session` | `t`, `schema` = `indooro-recording/2`, `app`, `deviceModel`, `os`, optional `scenario` S1-S4, `role` calibration/evaluation | suggested role/kind/device |
| `sync` | `t`, `label` `^sync-[0-9]{1,4}$` | counted, info `sync-markers` |

Other import formats: CSV long format (auto delimiter, German/English column synonyms, decimal comma only with `;`, `t,beaconId,rssi` required, optional `deviceId,refX,refY,refLabel,runName,kind`) and JSON (array of rows, or `indooro-lab-json` with `samples` + `references`). Time formats: epoch s/ms, ISO-8601 (UTC if no zone), relative s; mixed formats block the import. Every transformation is logged in `provenance.transformations`; issues carry German messages and up to 5 example line numbers.

### 3.3 `indooro-position-comparison/1`

Output of `compare-positioning` (Swift) and, on the open branch, of the shadow-line path in `scripts/field/compare_positioning.py`: positions per tick for two methods (`epochs[].current`, `epochs[].engine`, metres), `truth`, `summary`. Parsed by `src/data/positionComparison.ts` (pure function, **no UI yet**); the Lab recomputes metrics and flags `summary-mismatch`. Not a measurement format.

### 3.4 `indooro-recording/2`: status

Spec in `tools/beacon-lab/docs/IOS_INTEGRATION_SPEC.md` section 3 (session, `truth.marker`, `sync`; "Measured Power ... nicht Teil von Version 2").
- **Implemented on main:** Swift `SessionRecord`, `SyncRecord`, `RecordingMetadata` (`NavigationReplay.swift`), `NavigationRecorder.recordSync()`, `makeSessionRecord(...)`, marker label on truth (`NavigationRecorder.swift` lines ~208-246); anonymization allow-list `scripts/field/check_recording_anonymized.py` (`session`, `sync`, `marker`); Lab importer; `make_synthetic_recordings.py` emits it; `evaluate_field_day.py` reads `session`.
- **Not implemented:** measured power (iBeacon byte 24), clock sync to external references beyond `sync` labels, any per-device identity (deliberately none).
- **Stale doc:** `IOS_INTEGRATION_SPEC.md` header and openspec `add-positioning-lab` design ("iOS recorder indooro-recording/2 in a separate change") still describe it as future work; the archive `2026-11-27-extend-navigation-recording-metadata` delivered it.
- **Recorder is `#if DEBUG` only** (`NavigationRecorder.swift:1`), so TestFlight/Release builds record nothing.
- **Open branch `origin/feat/messtag-debug-build`** (28 files, +1343/-52, PR #226): adds line type `shadow` (`legacy`/`engine` position + status + confidence + source `t` per engine epoch), role `exploration`, `session.shadowMode`, DEBUG settings (marker quick picker M1-M8, live beacon list), `scripts/field/compare_positioning.py` reading `shadow` lines without Swift, `positioning_verdict.py` counts `origin: "shadow"` as field data. Lab importer does **not** know `shadow`/`exploration` (it logs unknown line types as info `unknown-line-type`; `exploration` role is not in the Lab's `RunRole`).
- **Open branch `origin/docs/messtag`** (10 files, PR #223): docs only plus `scripts/field/generate_marker_sheet.py` (marker sheet for SPAR-Leonding-002 from live layout), `MESSTAG.md`, `MESSTAG_CHECKLISTE.md`, fixture `layout-spar-leonding-002.json`. No format changes.

### 3.5 Provenance labels

`DataOrigin = "real" | "synthetic"` (`src/core/types.ts:18`), `ImportFormat = "csv" | "json" | "indooro-jsonl" | "synthetic"`. Synthetic runs carry `origin: "synthetic"`, `provenance.format: "synthetic"`, `provenance.synthetic` (full generator config), `provenance.sha256` (hash of canonical config, not a file) and "SYNTHETISCH" in the name; passed through tables, charts, report. Imports are labelled `real` unless the file name/`origin` column indicates synthetic (name containing SYNTHETISCH, `synthetic-origin-column`). **There is no `external` or `shadow` origin in the Lab**, no way to tag a public-dataset import as external, and no dataset/licence field. Python tooling uses a filename convention: `synthetic-*` => SYNTHETISCH box, `rehearsal-*` => PROBELAUF, everything else is field data.

## 4. Metrics, leakage protection, aggregation

Implemented (`src/positioning/metrics.ts`, `uncertainty.ts`, `aggregate.ts`, `trackError.ts`, `docs/METRICS.md`):
- Error: mean, median, RMSE, P90, P95 (Hyndman-Fan type 7), max, `within2/3/5` (denominator = epochs with truth; failures count as not within), `failureRate`, error CDF (ends at 1 - failureRate). Units are layout units (LE) unless `scale.confirmed`.
- Dynamic: `jumpRate` (> 2 m/s default between consecutive valid estimates <= 2 s apart), `meanStepDistance`, `lagSec` (tau in [-3, 3] s, step 0.1 s, walk with interpolated truth), `stationaryPrecision`, `stationaryBias`.
- Along/cross-track error for walks (`trackError.ts`).
- Uncertainty: Wilson interval for proportions; **block bootstrap** (default 2000 iterations, fixed seed, percentile CI, blocks = holds or 10 s segments; run-level blocks need >= 5 runs else falls back to within-run blocks) for mean/median/P90/P95.
- Multi-run: `aggregateRuns` gives per-run result + CI, pooled run-level and block-level CI, between-run spread (mean/median/std/min/max of per-run medians), `exploratory` flag if < 3 runs or < 100 epochs with truth; `configHash`.
- Comparison: `compareAlgorithms` on the common epoch subset; parameter sweep (`ui/pages/analysis/SweepPanel.tsx`, `presets.ts`, UI-bound).
- Beacon diagnostics (`diagnostics.ts`): leave-one-out, residuals, reception, health summary.
- **Not implemented in the Lab:** aisle correctness ("Gang korrekt"). It exists only in Python `scripts/field/field_stats.py` ("Gang-Anteil", needs an aisle table; backend layouts have no `aisle` elements). No time-to-first-fix, no correct-shelf-side/in-front-or-behind metric, no route-level metric (off-route / reroute rate), no latency except `lagSec`, no energy.
- Leakage: `LeakageError` if the evaluated run has role `calibration`, a calibration run has role `evaluation`, same id, same raw SHA-256, or a path-loss model fitted on the evaluated run (`fittedOnRunIds`). Calibration and fingerprints accept `calibration` runs only. All filters causal (test: changing the future does not change the past).
- Calibration: OLS fit of A and n (>= 10 pairs, >= 2 distances), global and per beacon, `detectCensoring` + `maxDistanceM` to counter sensitivity censoring (integration test shows A=-74.1/n=2.05 without limit vs -70.6/2.54 with limit 8 m for truth -70/2.6).

## 5. Placement simulation (`src/planning`, `docs/PLACEMENT_SIMULATION.md`)

- Model (`simulate.ts`): per walkable cell, K epochs (default 30), per active beacon `RSSI = A - 10 n log10(d_m) - P*c + N(0, sigma)`; defaults A -72 (or campaign model), n 2.8, sigma 3 dB, sensitivity -100, obstacle penalty P = 0 dB (off by default), c = number of blocking elements intersected by the straight line cell-beacon. Noise i.i.d. per (cell, epoch, beacon), drawn from `mulberry32(hash(seed, cell, epoch, beaconId))` -> common random numbers across layout variants.
- Estimation: runs the Lab's `ALGORITHMS[...]` (strongest, weighted centroid, trilateration; no kNN) on a **single epoch**: no RSSI filter, no temporal filter, assumes a correctly calibrated model.
- Walkable derivation (`walkable.ts`): 1 LE grid, cell centre inside plan and not inside a blocking element (`shelf, checkout, wall, cooler, freezer, counter`), rotated rectangles handled; `entrance`, `anchor`, `other` do not block. This is **not** the iOS walkable graph (`IndoorGraph.swift`, `WalkableProjector.swift`); the Python planner states it uses "the same blocking rule as the iOS walkable graph".
- Outputs per cell: median error, P90, failure rate, mean audible beacons, 2D HDOP (median over epochs with >= 3 audible; 99 cap for collinear). Summary: share of cells with median <= 2/3/5, cells with < 3 beacons, worst 10 %.
- Variants: A (campaign beacons) vs. editable B (`PLAN-n` beacons), delta map; greedy single-beacon suggestion over <= 24 candidates (next to blocking elements/edges, >= 1.5 LE from existing beacons) with reduced K = 12; export `minor,x_le,y_le,mount,notes`; apply to campaign only after confirmation.
- Limits (doc): no multipath, no body shadowing, constant obstacle penalty only, per-epoch independent shadowing (underestimates spatial correlation, overestimates averaging benefit), one model for all beacons, hard audibility threshold, no packet loss or advertising interval, static position, UI-thread chunked (no worker); 30x20 plan, 600 cells, K=30 about 0.1-0.2 s.
- Separate from the Python planner `scripts/beacon-planner/` (radius rule 8 m / k=3 / HDOP <= 2.5, shared rule file `backend/.../readiness/coverage-rule.json`, mirrors Java readiness evaluator with shared vectors). Placement is therefore modelled twice with different physics (radius rule vs. RSSI Monte-Carlo).
- Note: `docs/BEACON_STANDARD.md` still references `openspec/changes/add-beacon-placement-planner/` as "geplant"; it is archived as `archive/2026-10-18-add-beacon-placement-planner`, and the capability `beacon-placement-planning` is in `openspec/specs/`.

## 6. Headless use

- **Core modules are pure TS and Node-runnable.** `vite.config.ts` sets `test.environment: "node"` with setup `src/test/setup.ts` (loads `fake-indexeddb/auto`, only needed for `src/data/store.ts` and UI tests). Grep for `window|document|indexedDB|localStorage|navigator` in `src/positioning`, `src/planning`, `src/core`, `src/data/synthetic.ts`, `layout.ts`, `import.ts`, `validate.ts` found only `src/data/export.ts` (`downloadText`, guarded by `typeof document === "undefined"`). Persistence (`store.ts`) is the only IndexedDB user.
- **Verified** in `/private/tmp/claude-501/s/375198692349/scratchpad/headless.ts` with `npx tsx` (tsx already a devDependency): `createDemoCampaign()`, `aggregateRuns(...)` over the 4 evaluation runs for three algorithms, and `simulate(...)` on the demo layout all ran in ~2.3 s total (including cold TS transpile). Per-run median errors on synthetic data with the uncalibrated default model: strongest-beacon [6.08, 6.08, 5.10, 4.12] LE; weighted-centroid [1.72, 3.08, 2.17, 2.09] LE; trilateration [1.66, 3.23, 1.89, 1.84] LE (unit LE because scale is unconfirmed; synthetic, not citable).
- **No CLI, no batch runner, no benchmark harness.** `package.json` scripts: `dev, build, preview, typecheck, test, test:watch, test:e2e, generate:samples`. `generate:samples` points at `scripts/generate-samples.ts`, **which does not exist** (`tools/beacon-lab/scripts/` is absent): dead script.
- The `src/` tree mixes pure logic and React in sibling folders; `src/map` and `src/ui` are React. A headless entry would import only `core`, `data/{synthetic,layout,import,validate,export}`, `positioning`, `planning`, `report` (report model likely pure but UNVERIFIED; HTML rendering exists).
- **CI regression gates on quality: none.** `.github/workflows/beacon-lab.yaml` jobs: `test` (typecheck, `npm test`, `npm run build`) and `e2e` (Playwright, ubuntu-24.04). Path filter `tools/beacon-lab/**`. No metric thresholds, no stored baselines, no benchmark job. The Swift side has a different notion: `swift/.../NavigationFixtures/BASELINE.md` plus replay tests on the synthetic fixture, and the decision rule `POSITIONING_DECISION.md` (applied manually/by `positioning_verdict.py`, thresholds fixed in code: min 3 evaluation runs, 100 epochs, 0.3 m median/P90 tolerance, 1 pp rate tolerance).
- **What tests assert about accuracy:** `src/positioning/pipeline.test.ts` noiseless recovery (`metrics.max < 1e-3`); `algorithms.test.ts` geometric correctness; `src/integration/pipeline.integration.test.ts` calibration recovery on synthetic data (A within 1.5 dB, n within 0.2 with limit; n biased low without limit), `failureRate < 0.1` for trilateration with good coverage, finite medians for all algorithms, `epochsWithTruth` consistency, synthetic warning present. There is no assertion like "median error <= X on scenario Y" or any comparison between algorithms.

### 6.1 Local test run (item 10)

`cd tools/beacon-lab && npm ci && npx vitest run` (Node as installed locally; engines `^22.13 || ^24`): **48 test files, 530 tests passed, 0 failed**, duration 4.87 s (transform 2.18 s). Docs (`TESTING.md`) say 521 tests in 47 files and 23 Playwright e2e tests; counts differ slightly (docs stale). E2E not run. `npm ci` printed `allow-scripts` warnings for `fsevents` only. 55 `*.test.*` files exist under `src` and `e2e` combined (e2e specs are Playwright).

## 7. `scripts/field` (Python 3, stdlib only; CI `field-tools.yaml` runs `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` on ubuntu, 3.12)

| Script | Purpose | In -> Out |
| --- | --- | --- |
| `check_recording_anonymized.py` (421 lines) | strict allow-list validator for recordings (no device ids, names, free text; allows project UUID, `session`/`sync`/`marker`) | `.jsonl` -> violations `file:line: reason`, exit 1/2 |
| `anonymize_recording.py` | removes `shopName`, replaces stop titles with `stop-<id>`; writes only if check passes afterwards | jsonl -> jsonl |
| `import_recordings.py` | anonymize + check + copy to `NavigationFixtures/recordings/<site>-<date>-<n>.jsonl`, never overwrites | `incoming/` -> `recordings/` |
| `fetch_layout.py` | read-only fetch of active layout (two GETs, default API `https://it220209.cloud.htl-leonding.ac.at/api`) | store code -> layout JSON |
| `analyze_walk.py/.sh` | one-command analysis: anonymize, `swift test --filter FieldExportTests/testFieldReplayOfSingleRecording`, `field_stats`, report | jsonl + layout -> `exports/*-ticks.csv`, `*-report.md` |
| `field_stats.py` (763 lines) | position error per marker/stationary window, correct-aisle share, reroutes, stop changes from tick CSV | ticks CSV + site md/layout -> markdown tables |
| `walk_report.py` | audible beacons per position, jumps, foreign iBeacons | recording + ticks -> report parts |
| `compare_positioning.py/.sh` | one recording through the **real** app pipeline and `PositioningEngine` via `swift run compare-positioning` | jsonl + layout -> `*-comparison.csv/json/txt`, per-path tick CSV |
| `positioning_verdict.py` | applies `POSITIONING_DECISION.md` rule mechanically (BESSER/GLEICHWERTIG/SCHLECHTER/GEMISCHT/EXPLORATIV) | comparison JSONs -> verdict |
| `evaluate_field_day.py/.sh` (738 lines) | whole field day: anonymize all, per-recording analyze + compare, verdict, `BERICHT.md`, `KOMMENTAR_195.md`, optional Lab hand-over folder; hook `shadow_comparison()` | folder -> report folder |
| `check_testroom_beacons.py/.sh` | read-only check of backend beacon entries (layout/current, beacon-identities, readiness) vs. values read on site | -> blockers, exit 1 |
| `make_synthetic_walk.py` | synthetic test-room recording; seed 20261019, A = -59 dBm, n = 2.2, sigma 2.5 dB; room 12 x 10 m, 4 beacons | -> `NavigationFixtures/synthetic/` |
| `make_synthetic_recordings.py` | five `rehearsal-*` recordings in `indooro-recording/2` (room 5 x 9 m, `Indooro1..4`, A = -59, n = 2.2, sigma 2.5 or 7.0, one with beacon 4 silent) | -> jsonl + layout |
| `stub_swift.py` | replaces Swift steps in tests so CI runs on Linux | test helper |

Tests: 12 `test_*.py` files for the scripts (roughly 2400 lines). Swift steps (replay, compare) only run on macOS; the Linux CI uses the stub, so the **real replay and compare are not exercised in field-tools CI**. Branch-only additions (not on main): `generate_marker_sheet.py` (+test) on `docs/messtag`; shadow comparison (+`test_shadow_comparison.py`) on `feat/messtag-debug-build`.
Related but outside scope: `scripts/beacon-planner/`, `scripts/pilot-eval/` (user-study evaluation, `docs/pilot-readiness/evaluation/METHOD.md`, not positioning accuracy).

## 8. Beacon hardware facts found in the repo

Quotes are exact (German).

| Fact | Evidence |
| --- | --- |
| Vendor/model (owned) | `docs/archive/sprints/fsd_fragerunde1.md:73`: "[https://accent-systems.com/product/ibks-usb/](https://accent-systems.com/product/ibks-usb/), wir haben von accent systems usb beacons, also brauchen immer einen usb port". Accent Systems **iBKS USB** (spec text: "Accent Systems iBKS USB beacon setup", `openspec/specs/mobile-positioning-navigation/spec.md:20`, `docs/specs/FSD.md:74` "iBKS USB iBeacons"). |
| Protocol | `fsd_fragerunde1.md`: "sie können beides, aber aktuell machen wir ios app und sie sind nur auf ibeacon eingestellt"; "wir haben alle identifier" (UUID/Major/Minor/MAC) |
| Count owned | Test room: 4 beacons in the corners (`docs/pilot-readiness/05_PILOT_IMPLEMENTATION.md:55`: "ca. 5 m x 9 m mit 4 Beacons in den Ecken"; `establish-pilot-field-measurement` task 4.7: "den vier vorhandenen Beacons"). Conflicting: slide `docs/archive/presentations/präsi uml/index.html:449` "5 iBKS USB Beacons im Laden für Trilateration"; FSD Q: "fix **5**" answered "mehr oder weniger so viel wie nötig". |
| Test room layout | `docs/archive/sprints/Layoutplan-Testraum.pdf` (about 5 x 9 m, 4 beacons in corners); bundled `layout.json` says 4 x 7: "Größe in Layout und PDF passt nicht zusammen" (`01_PROJECT_AUDIT.md:156`). Store code `SPAR-Leonding-002`, grid 5 x 9, beacons `Indooro1..4` at cells (5,9), (5,0), (0,0), (0,9) (`TESTRAUM_BEACON_WERTE.md`, "Stand des Layouts vom 2026-11-19"). |
| Power | USB powered (no battery); "brauchen immer einen usb port". |
| TX power | **UNKNOWN.** `TESTRAUM_BEACON_WERTE.md`: TX-Leistung column empty, "`?` wenn unbekannt"; `BEACON_STANDARD.md` section 3: "So wählen, dass die gemessene Signalstärke in 1 m etwa -72 dBm beträgt ... Dry-Run bestätigt: **nein**". |
| Advertising interval | **UNKNOWN for the owned iBKS.** Standard target: "Sendeintervall 500 ms (Startwert, Dry-Run bestätigt: nein)"; `05_PILOT_IMPLEMENTATION.md:77`: "Sendeintervall einstellbar (100-300 ms für Ortung)" (a recommendation, unreconciled with 500 ms). |
| Measured power (iBeacon byte) | not parsed by the app; `txPower` in recordings usually empty (`IOS_INTEGRATION_SPEC.md` gap 4; `NavigationRecorder`/`MeasurementRecord.txPower`). |
| UUID scheme | Project UUID `B5CAA23B-BB89-4040-99D2-FCED3EA4A62B` (generated 2026-10-17); Major = site (1 = Testraum, 2 = großer Testraum, 10+ = Märkte), Minor = beacon number; label `IND-<major>-<minor>`; planner placeholder UUID `00000000-0000-0000-0000-000000000000`. Note: this scheme is a standard to be applied; the 4 existing beacons' real UUID/Major/Minor values are **not recorded** (values table empty). |
| `beacons.csv` | header only, **zero rows** (`minor,major,site,x_m,y_m,height_m,mount,tx_power_dbm,interval_ms,battery_date,notes`); task 2.4 open. |
| Planned purchase | `HARDWARE_SELECTION.md`: recommended 12 x Minew E8 Standard (DigiKey 6086-E8Standard-ND), 12 x 7.902 EUR = 94.82 EUR + 35.12 EUR shipping = 129.94 EUR net, "Diese Bestellung ist noch nicht ausgelöst"; configurability of UUID/Major/Minor/TX/interval "Teilweise belegt". Candidates: Minew E8, Minew i4, Feasycom FSC-BP104D, Blue Charm BC011. |
| Pilot hardware requirements | `05_PILOT_IMPLEMENTATION.md`: 6-8 m spacing target, "Empfehlung für Phase 2: 10-12 Beacons kaufen"; mounting above head height, no drilling. |
| Android | Android planned iBKS test: `android/openspec/changes/android-store-discovery/tasks.md:29` "4.4 Reale iBKS-Beacons auf zwei OEM-Geräten ..." (open). |
| `Beacons/` folder | Early experiments: `beacon_scanner.py` (bleak-style scan printing RSSI), `server.js`, `public/index.html`, `simpley_test.py`, `test_distance.js` with `RSSI_AT_1M = -58`, `PATH_LOSS_EXPONENT = 2.5`, distance clamp 0.1-50 m. Only evidence of an earlier model (-58 dBm @1 m, n = 2.5), no measurements stored. Not part of any pipeline. |
| Real measurements | None. `docs/pilot-readiness/hardware/RESULT_SUMMARY.md` status "Keine Messdaten"; `reports/` holds only `0000-synthetic-baseline.md`. |

UNKNOWN: iBKS USB exact variant, firmware, configured TX power level, advertising interval, whether Eddystone is also enabled, actual Major/Minor values in the 4 deployed beacons, whether a fifth beacon exists, antenna pattern, RSSI @ 1 m of the real units.

## 9. Gap analysis against the target

Target: reproducible simulation + benchmark environment that (a) uses existing Indooro layouts, (b) simulates virtual walkers with realistic BLE observations incl. time-correlated shadowing, body/shelf obstruction, device offsets, beacon failures, (c) runs the REAL iOS positioning algorithms, (d) has seeded multi-run benchmarks with regression thresholds in CI, (e) replays real and external recordings in one versioned format.

| Req | Exists | Partial | Missing |
| --- | --- | --- | --- |
| (a) existing Indooro layouts | Layout JSON parser `floorPlanFromIndooroLayout` (`src/data/layout.ts`; element types shelf/checkout/entrance/cooler/freezer/counter/anchor/wall; beacons from layout; scale unconfirmed); sample `layout-synthetic-testraum.json`; marker-sheet fixture for SPAR-Leonding-002 on `docs/messtag`; Swift test resources `layout-demosupermarkt.json`; planner reads same JSON | Walkable grid in `src/planning/walkable.ts` (cell-centre rule, differs from iOS `IndoorGraph`); Python planner states same blocking rule as iOS | Walkers on arbitrary layouts: generator routes and hold points are hardcoded for the demo market; no route/stop generation from layout graph or tour planner; no layout import in headless mode other than via the same pure function (works, but not wired) |
| (b) realistic virtual walkers | Seeded deterministic generator, 8 scenarios, static per-beacon bias, i.i.d. noise, packet loss, sensitivity censoring, scheduled dropout of one beacon, multipath sinusoidal bias field and spikes (one scenario), obstacle-penalty option in placement sim | Obstruction: straight-line segment/rect intersection count exists in `planning/simulate.ts` but not reused by the walker generator; "beacon failures" is one hard-coded interval | Time-correlated shadowing (AR(1)/OU), spatially correlated shadowing field tied to walker position, body shadowing (heading-dependent), shelf/wall attenuation in generator, device offsets/gain and per-device RSSI quantisation, advertising interval and iOS scan/ranging duty cycle (`ranging` vs `rssi` sources), battery/TX drift, random beacon failures and recoveries, people density, human motion model (stops, speed variation, turns, pause at shelves), orientation, phone-in-hand vs pocket |
| (c) real iOS algorithms | Swift `compare-positioning` runs the real `PositioningPipeline` + `PositioningEngine` on JSONL (macOS, `swift run`); `NavigationReplay` in `IndooroNavigation` is the replay core with `FieldExportTests`; SwiftPM tests run on macOS CI | The same recording could be replayed through iOS pipeline and the Lab in parallel (comparison JSON importable into the Lab, `positionComparison.ts`) | A Linux-runnable or cross-platform way to execute the iOS algorithms (Swift code needs `simd`/`CoreGraphics`; Linux build UNVERIFIED), a Lab-to-Swift bridge for generated synthetic walks (recording writer that emits `indooro-recording/2` from `generateSyntheticRun`; Python `make_synthetic_recordings.py` is a separate generator), cross-language golden vectors, a decision whether to port iOS algorithms to TS or call Swift from the benchmark |
| (d) seeded multi-run benchmarks + CI thresholds | Seeded PRNG everywhere, `aggregateRuns` with block bootstrap (seeded), between-run spread, `configHash`, Wilson CI, parameter sweep (UI), placement sim with common random numbers | `positioning_verdict.py` is a rule-based gate on comparison JSONs (fixed thresholds), but inputs are real recordings only | Headless runner, scenario x seed matrix, baseline store (JSON), thresholds file, CI job with regression comparison, trend reports, runtime budget; current CI has no metric assertions; the generator uses one RNG stream so layout/beacon changes change all draws |
| (e) replay real and external recordings in one versioned format | Versioned JSONL `indooro-recording/2` (session/sync/marker) importable in Lab and checkable by Python; campaign bundle schema v1; CSV/JSON import; comparison schema `indooro-position-comparison/1` | `DataOrigin` only `real|synthetic`; `RunRole` calibration/evaluation (branch adds `exploration`, `origin: "shadow"` in a different place); ground-truth formats limited to layout-unit points; the Lab ignores `shadow` lines and `accuracy`/`proximity` | A neutral external-dataset format and adapters (for example public BLE RSSI datasets with per-sample position), `origin: external` + dataset/licence/provenance fields, time-sync protocol beyond `sync` labels, device calibration metadata (deviceModel is in `session` but not used in Lab calibration), a single canonical writer/reader shared between Swift, TS and Python (three separate parsers today: Swift `NavigationRecordLine`, TS `import.ts`, Python `check_recording_anonymized.py`) |

Other noteworthy gaps:
- Four different synthetic generators with different physics (TS lab generator A -70 / n 2.6; Python walk/recordings A -59 / n 2.2; planning sim A -72 / n 2.8; Node `Beacons/test_distance.js` A -58 / n 2.5). No single source of truth for a "BLE channel model".
- Aisle correctness exists only in Python on tick CSV; the Lab has none; backend layouts have no `aisle` elements.
- Metrics are in LE unless scale confirmed; the program should decide the scale for simulated layouts (Indooro convention 1 cell = 1 m).
- Lab docs and status drift: `IOS_INTEGRATION_SPEC.md` stale on v2, `TESTING.md` test counts stale (521/47 vs. 530/48), `BEACON_STANDARD.md` references planner as planned, dead script `generate:samples`.
- Lab only exists as app + docs; `openspec/changes/archive/2026-12-12-add-positioning-lab` is 35/38 (open: 9.1 first real campaign, 9.2 scale confirmation, 9.4 archive).

## 10. Relevant paths

- Lab: `/Users/erikbergi/Documents/htl/Indooro/.claude/worktrees/engineering-program/tools/beacon-lab/` (`src/data/synthetic.ts`, `src/core/{random,defaults,types}.ts`, `src/positioning/{algorithms,pipeline,filters,temporal,epochs,metrics,uncertainty,aggregate,trackError,pathloss,diagnostics}.ts`, `src/planning/{simulate,walkable,variants}.ts`, `docs/*.md`)
- CI: `.github/workflows/beacon-lab.yaml`, `.github/workflows/field-tools.yaml`, `.github/workflows/ios.yaml`
- Field tools: `scripts/field/`, `scripts/beacon-planner/`
- iOS reference: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/{BeaconMeasurementStore,BeaconPositionSolver,PositioningPipeline,NavigationReplay,IndoorGraph,WalkableProjector}.swift`; `swift/indooro-EinkaeuferFinal/Package.swift`; `swift/indooro-EinkaeuferFinal/Positioning/{Engine,Compare,CLI}`; `swift/indooro-EinkaeuferFinal/indooroApp/Utilities/NavigationRecorder.swift`; `swift/indooro-EinkaeuferFinal/NavigationFixtures/`
- Hardware docs: `docs/pilot-readiness/hardware/{BEACON_STANDARD,HARDWARE_SELECTION,MEASUREMENT_PROTOCOL,POSITIONING_DECISION,TESTRAUM_BEACON_WERTE,PLANNER,RESULT_SUMMARY}.md`, `beacons.csv`, `planner/`; `docs/archive/sprints/fsd_fragerunde1.md`, `docs/archive/sprints/Layoutplan-Testraum.pdf`
- OpenSpec: `openspec/changes/archive/2026-12-12-add-positioning-lab/`, `openspec/changes/establish-pilot-field-measurement/`, `openspec/specs/beacon-placement-planning/spec.md`, `openspec/changes/archive/2026-10-18-add-beacon-placement-planner/`, `openspec/changes/archive/2026-11-27-extend-navigation-recording-metadata/`
- Branches: `origin/feat/messtag-debug-build` (PR #226, `openspec/changes/add-messtag-debug-build`), `origin/docs/messtag` (PR #223)
- Temporary evidence script (outside repo): `/private/tmp/claude-501/s/375198692349/scratchpad/headless.ts`
