## Context

Recording format `indooro-recording/3` (`recording/README.md`, "Truth") has two kinds of `truth` line: `marker` (discrete reference position, the default when `kind` is absent) and `continuous` (one position per time step written by a simulator or a dataset converter, `t`, `x`, `y` only). Three readers exist (AD-5): Swift (`NavigationReplay`, `IndooroReplay/TruthTrack.swift`), TypeScript (`tools/beacon-lab/src/data`) and Python (`scripts/field`, `tools/sim-lab`). Swift and the Python benchmark use continuous truth for accuracy. The Lab does not (AD-6: the Lab is the viewing and research tool, its algorithms are approximations, decisions rest on the benchmark).

What the Lab has today:

- `src/data/import.ts`, case `"truth"`: a line with `kind: continuous` is counted and dropped with the info issue `continuous-truth`. Only marker lines become `ReferencePoint`s (`label` = marker name).
- `src/positioning/reference.ts`: `makeTruthResolver(refs, opts, holds?)` gives truth at an estimate time from references only: holds, then `hold-or-nearest` (tolerance) or `interpolate`.
- `src/positioning/pipeline.ts` step 5: `truthOf(r.t)` for every epoch, `errorUnits`, then `computeErrorMetrics` and `computeDynamicMetrics`.
- `src/data/recordingTruth.ts` (EP-11): separate reader for the per-run benchmark view with its own `truthAtTime`. It is the only Lab code that reads continuous truth.
- `src/cli/headless.ts` (EP-29): `runImport` -> `buildRun` -> `runPositioning`. No own truth logic, so it inherits the gap.

### Reproduction (2026-12-06, Linux, numbers are `simulated`)

Commands run from a fresh worktree of `eng/integration` (sim-lab installed in a venv with `pip install -c constraints.txt -e .`, Lab with `npm ci`):

```
$ simlab generate straight --seed 1 --out rec
$ ls rec
straight-seed1.jsonl  straight-seed1.layout.json  straight-seed1.world.json
$ grep -c '"kind":"continuous"' rec/straight-seed1.jsonl
21
$ python3 scripts/field/validate_recording.py rec/straight-seed1.jsonl
...: Warnung [no-truth] keine Wahrheitsmarke (truth ausser kind continuous); ohne sie gibt es keinen Positionsfehler
...: Warnung [short-recording] Aufnahme dauert nur 20.0 s (unter 30 s)
...: in Ordnung, 2 Warnung(en) (79 Zeilen, 20 s, 56 Messungen)
$ cd tools/beacon-lab
$ npm run -s cli -- evaluate --recording rec/straight-seed1.jsonl --layout rec/straight-seed1.layout.json \
    --matching interpolate --now 2026-12-06T00:00:00.000Z --out out.json
Hinweis: info [continuous-truth] 21 kontinuierliche Referenzpositionen (kind continuous) werden nicht als Referenzpunkte oder Marker übernommen ...
Hinweis: info [recording-origin] Herkunft laut session-Zeile: SIMULIERT, nicht von echten Messungen.
Hinweis: warning [no-references] Keine Referenzpositionen vorhanden - keine Ground Truth, Fehlermetriken nicht berechenbar. ...
Warnung: Keine Referenzpunkte: Genauigkeit kann nicht bestimmt werden (nur Verfuegbarkeit und Dynamik).
exit 0
$ jq '.results[0].metrics' out.json     # keys shown, rest null
{"unit":"LE","epochsWithTruth":0,"validEstimates":0,"failedEstimates":0,"failureRate":0,"mean":null,"median":null,"rmse":null,"p90":null,"p95":null,"max":null,"within2":null,"within3":null,"within5":null}
$ jq '.cli.resolved | {origin, simulated, referenceMatching}' out.json
{"origin":"simulated","simulated":true,"referenceMatching":"interpolate"}
```

The same with the default `--matching hold-or-nearest` gives the same empty metrics. Result: **reproduced**. The recording is valid, the Lab reads it, recognises `simulated`, and computes nothing, silently with exit 0. `indooro-replay` was not run (no Swift toolchain in this session); the replay step of the chain is not part of the defect (Swift already reads the track, test `ReplayOutputTests.swift` "continuous lines are used by position").

Verified against EP-11 and EP-29: `rg continuous tools/beacon-lab/src` finds only `import.ts` (dropping), `recordingTruth.ts` (benchmark per-run view), a comment in `ui/charts/math.ts` ("right-continuous ECDF", unrelated), and tests. EP-11's spec (`extend-positioning-lab-for-benchmarks/specs/positioning-lab/spec.md`) and EP-29's spec do not mention continuous truth. The idea stands.

## Goals / Non-Goals

Goals:

- A simulated or external recording with continuous truth gives error metrics in every Lab evaluation path (UI, report, CLI) with the same truth value the Swift replay and the Python benchmark use at the same time stamp.
- No change to marker semantics: marker counts, holds, hold-or-nearest, the golden file of the CLI stay identical.
- Honest labels: origin is never upgraded; the output says what the truth is and how it was sampled; simulated numbers stay `simulated`, external stay `external`.
- One truth-at-time definition for three languages, with shared vectors.

Non-goals:

- Reproducing benchmark numbers in the Lab. Lab estimators are approximations (AD-6) and the Lab epoch grid differs (see decision 3), so Lab figures are not benchmark figures and the output says so.
- Continuous truth for `measured` recordings, a clock offset between truth and measurement, writing continuous tracks, new estimators, benchmark integration.
- Changing sim-lab, the format schema, `validate_recording.py` or any Swift source.

## Decisions

### 1. Keep the track separate from references (alternative: import points as references)

`MeasurementRun` gets an optional field `continuousTruth?: ReferencePoint[]` (sorted by `t`, stable for equal `t`, finite values only, `label` always absent). `references` keeps meaning "marker references".

Alternative rejected: push continuous points into `references`. It would make a 20 s simulated walk look like 21 markers: `stationaryHolds` would turn every standing stretch into a "hold", the reference count in the quality assessment (`validate.ts`, `few-references`), report tables (`reportModel.ts` line 385) and `referencesToCsv` would count simulator steps as field markers, and the format rule "readers never count continuous lines as markers" (spec `recording-format` "Truth kind", scenario "Marker count": 60 continuous plus 2 markers give 2) would be broken in the Lab. The existing test `recordingConformance.test.ts` ("scenario Marker count") keeps passing unchanged.

Alternative rejected: reuse `recordingTruth.ts` as the pipeline source. It parses the recording a second time and returns its own types for a view; the pipeline works on `MeasurementRun`s created by `runImport` (also for CSV, JSON, bundles), so the track belongs on the run. `recordingTruth.ts` is changed to call the shared interpolation function (decision 2) so the Lab has one implementation.

### 2. Truth at time t (one definition, three languages)

Source of the rule: Swift `TruthTrack.position(at:)` / `interpolate` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplay/TruthTrack.swift`), stated in the spec `positioning-strategy`, requirement "Truth reference and figures of the replay"; numerically equal to `np.interp` on the track in `tools/sim-lab/indooro_sim/bench/metrics.py` (truth of an epoch, strictly increasing `t`). The Lab adopts it; it does not define a new one.

```
trackAt(track, t):            // track sorted by t, finite
  if track empty or t < track[0].t or t > track[last].t: return null      // no extrapolation, no clamping
  low = first index with track[low].t >= t                              // lower bound
  next = track[low]
  if next.t == t or low == 0: return next.position
  prev = track[low-1]; span = next.t - prev.t
  if span <= 0: return next.position                                      // only for equal times
  f = (t - prev.t) / span
  return prev + f * (next - prev)                                         // linear in x and y

truthAt(t) = trackAt(track, t) ?? markerTruth(t)    // markerTruth = today's makeTruthResolver rules
```

- Inside the track's time range the track takes precedence over markers, whatever `referenceMatching` is set to. Reason: the track is dense (sim-lab writes one point per second, `generate.py`), so `hold-or-nearest` with the default 1 s tolerance would pick the nearest second and add a truth error of up to 0.5 s of walking (about 0.7 m at 1.4 m/s) that the benchmark does not have. The pipeline warning states "Referenz: kontinuierliche Wahrheit, linear interpolierte Positionen zwischen Spurpunkten" independent of the matching mode.
- Outside the range the marker rules apply (which may give null). A recording with both markers and a track therefore gets track truth inside and marker truth outside, as in Swift.
- Equal times in the track are kept (not deduplicated) and resolved exactly by the algorithm above (the same as Swift); the import adds the info issue `continuous-truth-duplicate-time` with the count. sim-lab never writes equal times.
- Equivalence note: for strictly increasing `t` this equals `np.interp(t, tt, tx|ty)` inside the range. The Python vector test checks this with numpy when it is installed (`unittest.skipUnless`).

### 3. Sampling against estimate timestamps (what is the same, what is not)

The Lab evaluates truth at `epoch.t`, the time of the estimate (`pipeline.ts`: `truthOf(r.t)`, epochs from `positioning/epochs.ts`). The benchmark (`metrics.py`) evaluates on a 1 Hz grid `t_start + k*period` after a 5 s warm-up (`warmupS`), takes the latest estimate at or before the grid time (zero-order hold) and counts an estimate as failed when no beacon was heard within `freshnessSeconds` (2 s). The truth value is the same function of time in both; the epoch sets are not. Consequences, all stated in `docs/METRICS.md` and in the result warning:

- Lab figures use the Lab's own epochs, no warm-up exclusion and no freshness rule. They are not comparable to benchmark figures and are never merged with them.
- No resampling, smoothing or shifting of the track by the Lab. Truth at `epoch.t` only, null outside the range.
- Lag estimation (`estimateLag`) uses `truth(t - tau)` from the same resolver.

Alternative rejected: let the Lab reproduce the benchmark grid. That would duplicate `metrics.py` and the replay adapter inside a tool whose rule (AD-6) is "approximations, decisions on the benchmark"; the epoch rule is a metric definition owned by EP-09.

### 4. When a track is accepted (honesty gate)

`import.ts` collects continuous lines separately. At the end of the parse it keeps the track only when the declared recording origin is `simulated` or `external` (`resolveRecordingOrigin`, the existing single origin resolution: `/3` session with `origin`). Otherwise (`measured`, `unknown`, `/2`, no session) the lines are dropped as today with the issue `continuous-truth-ignored` (info for `unknown`, warning for `measured`: "a measured walk has no continuous truth; the lines are not used"). The pipeline applies the same rule once more on the run origin (`usableContinuousTruth(run)` in `reference.ts` returns the track only for `run.origin` `simulated` or `external`), so a CLI flag `--origin real` on a simulated file cannot turn simulator truth into a field reference: the track is then unused and the warning `continuous-truth-unused-origin` appears. Result origin is always the run origin; `hasSyntheticData` and the provenance bar logic are unchanged (EP-11 requirement "Provenance of loaded data is visible on every page"); aggregates continue not to pool origins.

### 5. Data shapes

```ts
// core/types.ts (additions, all optional)
interface MeasurementRun { /* ... */ continuousTruth?: ReferencePoint[]; }
interface ReferenceInfo {            // EvaluationResult.reference, present only when a track exists
  source: "continuous-track" | "markers+continuous-track";
  trackPoints: number; markerPoints: number;
  trackStart: number; trackEnd: number;       // seconds, as in the file
  interpolation: "linear";
  originOfTruth: "simulated" | "external";    // equals the run origin
  note: string;                                // German fixed text: simulator/dataset truth, not a measurement
}
interface EvaluationResult { /* ... */ reference?: ReferenceInfo; }
```

- `ImportOutcome.continuousTruth?: ReferencePoint[]`; `buildRunFromOutcome` (`ui/pages/workflow/importRun.ts`), `buildRun` (`cli/headless.ts`) copy it.
- Bundle export/import (`data/export.ts`): the field is written when present and validated like references (`isNum(t)`, `isPoint`) with issue code `bundle-continuous-truth`; bundles without it import as before. Bundle run origins are `real` or `synthetic` today, so a simulated run only reaches a bundle when `bundle-run` origin validation is widened by another change; this change does not widen it (open question 3) and the field is simply tolerated.
- CLI JSON: `results[i].reference` (above) and `cli.resolved.reference` (`"continuous-track" | "markers+continuous-track"`, present only when a track was used). Both keys are absent for inputs without a track (`cli.resolved.reference` is omitted, not written as `"markers"`, and the value `"none"` is not used; a key added to the golden would break byte identity), so `samples/cli/expected-weighted-centroid.json` (golden) stays byte-identical; a unit test asserts the key is absent.
- Warnings added (German, fixed text, one per condition): `Referenz: kontinuierliche Wahrheit eines Simulators/Datensatzes (N Punkte, t0 bis t1), linear interpolierte Positionen; keine Messung.` plus the existing interpolation warning. Issue codes: `continuous-truth` (info, now "als Wahrheitsspur uebernommen, nicht als Marker"), `continuous-truth-ignored`, `continuous-truth-duplicate-time`.

### 6. Fixes inside the same function area

- `recordingTruth.ts`: `continuous: doc.kind === "continuous"` (a line without `kind` is a marker; today the code treats it as continuous, `src/data/recordingTruth.ts` line 66, and the header and field comments on lines 8 and 15 say so and are corrected too). Existing tests in `positionComparisonV2.test.ts` use generator output with explicit `kind`; a new test pins the default. The sim-lab runner `bench/runner.py` `parse_recording` defaults a missing `kind` to continuous; it is simlab lane and harmless (sim-lab always writes `kind`), so it is only listed as open question 4.
- `IMPORT_FORMATS.md` line 233 is corrected to the new behaviour.

### 7. Shared vectors

`recording/schema/truth-at-time-vectors.json`, next to `origin-resolution.json` (same pattern: one table passed by every reader):

```json
{ "schema": "indooro-truth-at-time-vectors/1",
  "cases": [ { "id": "midpoint", "track": [[0,0,0],[10,10,0]], "markers": [], "queries": [[5, [5,0]], [10,[10,0]], [11,null]] } ] }
```

`track` and `markers` are `[t, x, y]` triples; `queries` are `[t, [x, y] | null]` with a tolerance 1e-9. Cases (at least 12): midpoint, exact vertex, before first and after last (null), single point (only that exact time), unsorted input (sorted stable), equal times (Swift result), non-finite point ignored, track plus markers (track inside, marker interpolation outside), markers only (hold between equal markers, interpolation, null outside), standing track (equal consecutive positions), negative and large epoch times (`1.8e9` seconds, precision), diagonal 3-4-5 segment. Expected values are computed by hand in the file's `note` field, not by running one implementation.

Runners: TypeScript test in the Lab (`src/positioning/truthVectors.test.ts`, reads the file with `new URL("../../../../recording/schema/...", import.meta.url)` like `recordingConformance.test.ts`); Python `recording/conformance/test_conformance.py` (stdlib implementation of the same algorithm); Swift `TruthTrackTests.testSharedTruthVectors` (reads the file relative to the test file path). The Lab workflow `.github/workflows/beacon-lab.yaml` already triggers on `recording/**`; `recording-format.yaml` runs the Python runner (paths `recording/**`, `tools/beacon-lab/src/data/**`); `swift-linux.yaml` triggers only on `swift/**`, so a vector change alone does not run the Swift test: task 0.4 adds `recording/schema/truth-at-time-vectors.json` to its path filter (lane `ci` file, one line, only while no ci-lane change is in progress) or records in the PR that the Swift test was run by hand.

## Algorithms (code level)

- `reference.ts`: new `export function trackTruthAt(track, t)` (decision 2), `export function usableContinuousTruth(run)`, `makeTruthResolver(refs, opts, holds?, track?)` where the new fourth parameter, when given, is consulted first. Binary search, O(log n) per epoch; no allocation per call.
- `pipeline.ts`: `const track = usableContinuousTruth(run)`; `truthOf = makeTruthResolver(run.references, options, holds, track)`; `run.references.length === 0` warning only when `track` is also empty; `epochsWithTruth === 0` warning text unchanged; `reference` info added to the result; dynamic metrics get `track` in `DynamicOptions` (`lag` enabled when `run.kind === "walk"` and (`interpolate` or a track exists)).
- `metrics.ts` `estimateLag`: the reference range and path length come from `track` when present, else from `refs` (as today).
- `trackError.ts` (along/cross) already works from `estimate.truth`, so it needs no change; a test pins it for a track.
- `kind`: the CLI default stays `walk`; a recording whose session says `scenario` S1 is `stationary` (unchanged). A stationary run with a track uses the track like any other truth.

## Error cases

| Case | Behaviour |
|---|---|
| Track present, `measured` or `unknown` recording | lines dropped, `continuous-truth-ignored`, no `reference` object |
| `--origin real` on a simulated file | track unused (decision 4), warning, exit 0 |
| No estimate inside the track range (track starts after the last epoch) | `epochsWithTruth` 0, existing warning "Kein Epochen-Zeitpunkt liegt innerhalb der Referenz-Zuordnung" |
| Track with one point | truth only at exactly that time; `reference.trackPoints` 1; warning |
| Equal times, NaN, string coordinates | equal times kept (info issue); non-finite lines counted into the existing `jsonl`/value issue path, never into the track |
| Gates (`--max-median` ...) on a run without truth | unchanged: null fails the gate (EP-29) |

## Risks / Trade-offs

- Lab numbers on simulated data can be mistaken for benchmark results. Mitigation: `cli.engine: "lab-approximation"` stays, `reference.note` and METRICS.md say the epoch set differs; the provenance bar keeps SIMULIERT. The e2e test asserts the label next to the error figures.
- Track precedence over markers could hide a marker conflict in a file with both. Accepted, same as Swift; `reference.source` says `markers+continuous-track`.
- A third implementation of one function drifts. Mitigation: vectors in all three languages (decision 7) and `recordingTruth.ts` reusing the Lab implementation.
- `MeasurementRun` is persisted in IndexedDB; the field is optional, so stored runs load unchanged; no migration of `store.ts`.

## Migration Plan

None. Optional fields only; old bundles, old runs and old result files are valid. Existing CLI consumers see new keys only for inputs with a track.

## Test Strategy

- Unit (Vitest): `reference.test.ts` (track resolver incl. precedence and hold interplay), `pipeline.test.ts` (metrics on a built simulated run), `import.test.ts` / `recordingConformance.test.ts` (origin gate, marker count 2 stays), `truthVectors.test.ts`, `recordingTruth` default kind, `headless.test.ts` + `golden.test.ts` (golden unchanged, `reference` key absent), `main.test.ts` (end-to-end CLI on the committed sample, deterministic with `--now`).
- Cross-language: Python `recording/conformance`, Swift `TruthTrackTests` (Linux under AD-7, ordering-gated).
- Playwright (`e2e/continuous-truth.spec.ts`, project `desktop`; the `mobile` project of `playwright.config.ts` only matches `mobile.spec.ts`): import `samples/simulated-straight-seed1.jsonl` with its layout, evaluate, see median error and the text SIMULIERT; no number is asserted except that it is finite and > 0 (the sample is simulated, expected values are not a claim).
- Property test: random monotone tracks, `trackTruthAt` at the vertices returns the vertex, between two vertices the point lies on the segment, and the value is monotone in `t` along a straight track.

## Gates (shared, named)

1. Spatial conformance vectors `spatial/vectors/*.json` and `spatial/reference` runner: untouched, must stay green (the Lab's `src/spatial` tests read them; the change does not edit `src/spatial`).
2. Recording format parsers in three languages: `recording/schema/samples/expectations.json` runners (Python `recording/conformance/run_conformance.py`, Swift `NavigationRecordLine`, Lab importer test `recordingConformance.test.ts`) pass unchanged, plus the new `truth-at-time-vectors.json` in all three.
3. Benchmark vectors `tools/sim-lab/benchmark/vectors/**` (read by `benchmarkMetrics.test.ts`): untouched.
4. beacon-lab: `npm run typecheck`, `npm test`, `npm run build`, `npm run test:e2e` (the `Positioning Lab` workflow), the CLI golden test, the sample test `samples.test.ts`.
5. Docs gate `docsAndWorkflow.test.ts` and `.github/workflows/docs-check.yaml` (links and paths in the edited docs).

## Open Questions (for the team, not decided here)

1. Should a Lab evaluation of a recording with both track and markers offer a switch "truth source: track / markers"? Proposal: no, precedence as in Swift, until someone needs both.
2. `scripts/field/validate_recording.py` warns `no-truth` ("keine Wahrheitsmarke (truth ausser kind continuous)") for a simulator file. Correct for a field recording, noise for a simulated one. Field lane (EP-64/EP-65); suggestion: no warning when the origin is `simulated` or `external`.
3. `bundle-run` validation accepts run origins `real` and `synthetic` only (`data/export.ts`), so simulated and external runs cannot be exported in a campaign bundle. Separate Lab change; not needed for this one.
4. `tools/sim-lab/indooro_sim/bench/runner.py` `parse_recording` treats a truth line without `kind` as continuous, the format says marker. Simlab lane, harmless today.
5. Is the default tolerance of the dense track (none: exact interpolation) acceptable for `external` datasets whose track is sparser than 1 Hz? The Lab would interpolate across larger gaps and say so only in the result note; a maximum gap parameter could be added once such a dataset exists (EP-10 `import-external-ble-datasets`).
