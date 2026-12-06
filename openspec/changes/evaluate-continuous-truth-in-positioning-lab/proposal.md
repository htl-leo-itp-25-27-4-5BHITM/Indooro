## Why

The chain `simlab generate` -> `scripts/field/validate_recording.py` -> `indooro-replay` -> `beacon-lab evaluate` reads a simulated recording but the Positioning Lab computes no error metrics for it. The course check of 2026-12-06 (section 3) named this as an idea; it was verified, not assumed (numbers are `simulated`, command output is quoted in `design.md` section "Reproduction"):

- `simlab generate straight --seed 1` writes 21 `truth` lines, all `"kind":"continuous"`, and no marker (`tools/sim-lab/indooro_sim/generate.py` line 80).
- `tools/beacon-lab/src/data/import.ts` (case `"truth"`, about line 827) drops every `kind: continuous` line with the info issue `continuous-truth` ("werden nicht als Referenzpunkte oder Marker uebernommen"). The run has `references.length === 0`.
- `runPositioning` (`src/positioning/pipeline.ts` step 5) resolves truth from `run.references` only, so `metrics.epochsWithTruth` is 0 and mean, median, RMSE, P90, P95 and the within-N shares are `null`. The CLI exits 0 and writes the warnings `no-references` and "Keine Referenzpunkte". `--matching interpolate` does not help, it interpolates between references and there are none.
- EP-11 (`extend-positioning-lab-for-benchmarks`, merged) added `src/data/recordingTruth.ts`, which does read continuous truth, but only for the per-run error-over-time view of a benchmark run (`#/benchmark/runs`). Its header comment says it is deliberately not the measurement importer. The evaluation pipeline (Positioning, Compare, Report, Replay, headless CLI of EP-29) never sees continuous truth. So the idea is **not** already fixed by EP-11 or EP-29.
- The other readers already use continuous truth: Swift `TruthTrack` (`swift/.../IndooroReplay/TruthTrack.swift`, spec `positioning-strategy` "Truth reference and figures of the replay"), Python benchmark metrics (`tools/sim-lab/indooro_sim/bench/metrics.py`, `np.interp`). The Lab is the one reader without it, and the Lab is where a person looks at a simulated walk (course check: "the lab reads the recording, computes nothing").
- A second, smaller defect in the same area: `recordingTruth.ts` reads a `truth` line without `kind` as continuous (`doc.kind === undefined || ...`), but the recording format says a line without `kind` is a marker (`recording/README.md` "Truth", spec `recording-format` "Truth kind"). `tools/beacon-lab/docs/IMPORT_FORMATS.md` line 233 says continuous lines are taken over "als Referenzpunkt ohne Marker", which the code does not do.

## What Changes

- The Lab import keeps `kind: continuous` truth lines as a separate **continuous truth track** on the imported run (new optional field `MeasurementRun.continuousTruth`), never as references or markers. Marker counts, holds and marker-based metrics stay byte-identical.
- One shared truth rule (design decision 2, taken from Swift `TruthTrack` and the spec `positioning-strategy`): inside the time range of the track the truth is linear interpolation between consecutive track points and takes precedence over markers; outside the range the existing marker rules apply (`makeTruthResolver`). This is used for every estimate timestamp in `runPositioning`, so Positioning, Compare, Report, Replay and the headless CLI get error metrics from simulated and external continuous truth without a second code path.
- Dynamic metrics (`lagSec`, along/cross error) use the same resolver and the track. Stationary holds stay marker-only.
- Results keep their format `indooro-positioning-lab-results/1`; when a track was used, each result gets an optional `reference` object (kind, point count, time range, interpolation rule) and a warning that the truth is simulator or dataset truth. Without a track the output is unchanged (golden file test).
- Honesty: the origin of a result stays the origin of the run (`simulated`, `external`, `measured`, `unknown`). A continuous track is only accepted from a `/3` recording whose declared origin is `simulated` or `external`. A `measured` or `unknown` recording with continuous lines keeps the old behaviour (lines dropped, issue `continuous-truth-ignored`), because a measured walk has no continuous ground truth and a track there would pass as a reference that nobody measured.
- Shared vector file `recording/schema/truth-at-time-vectors.json` (positions at times for a track and for track plus markers) executed by TypeScript (Lab), Python (`recording/conformance`) and Swift (`TruthTrackTests`), so the three implementations cannot drift.
- Fix `recordingTruth.ts` so a truth line without `kind` is a marker (format rule), and fix `IMPORT_FORMATS.md`.
- A committed simulated sample (`samples/simulated-straight-seed1.jsonl` plus layout) and a Playwright test that imports it and shows error figures labelled SIMULIERT.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `positioning-lab` (defined by the unarchived changes `add-positioning-lab`, `add-positioning-lab-headless-cli`, `extend-positioning-lab-for-benchmarks`; there is no `openspec/specs/positioning-lab/` yet, so this change uses `## ADDED Requirements` like those three): continuous truth import, truth resolution, result labelling.
- Reads, does not change: `recording-format` (`extend-recording-format-provenance`, requirement "Truth kind") and `positioning-strategy` (`add-positioning-strategy-interface`, "Truth reference and figures of the replay"). The new vectors are an additional conformance input to both; no requirement of either is modified.

## Impact

- Lab (lane `beaconlab`, `tools/beacon-lab/**`): `src/core/types.ts` (optional run field, optional result field), `src/data/import.ts` (truth case, issue codes), `src/positioning/reference.ts` (track resolver), `src/positioning/pipeline.ts` (truth step, warnings, `reference` object), `src/positioning/metrics.ts` (dynamic options), `src/data/recordingTruth.ts` (default kind fix, shared interpolation), `src/data/export.ts` (bundle shape), `src/ui/pages/workflow/importRun.ts` (carry the field), `src/cli/headless.ts` (pass through, `cli.resolved.reference`), new tests, `samples/simulated-straight-seed1.*`, `e2e/continuous-truth.spec.ts`.
- Docs in lane `docs` but inside the Lab: `tools/beacon-lab/docs/IMPORT_FORMATS.md`, `METRICS.md`, `CLI.md`, `samples/README.md` (a few lines each; docs lane is "one writing change at a time", see EP-30 `fix-engineering-doc-drift`, rebase on whichever merges first).
- Shared, additive only: `recording/schema/truth-at-time-vectors.json`, `recording/conformance/test_conformance.py` (one test), Swift `TruthTrackTests.swift` (one test, task tagged: runs only while no swift-lane change is in progress, as for EP-03, backlog `lane_notes`). No Swift source, no schema, no parser behaviour changes.
- Not touched: `tools/sim-lab/**` (the benchmark keeps its own epoch grid, warm-up and `np.interp`), `scripts/field/validate_recording.py` (it warns `no-truth` for a continuous-only file; that wording is the field lane and is only noted under Open Questions), the benchmark result schema, backend, app.
- Depends on: EP-11 merged (hard, satisfied: `recordingTruth.ts`, provenance bar, benchmark pages). Soft: EP-09 (metric definitions are cited, not changed), EP-29 (the CLI is the reproduction vehicle and gets two flag-less behaviour changes, no new option).
- Shared files that can conflict: `src/positioning/pipeline.ts` and `src/data/import.ts` (EP-25 touches Lab formulas, backlog `lane_notes`), `tools/beacon-lab/docs/*.md`. Rebase on whichever merges first.
- Shared gates (design section "Gates"): spatial conformance vectors (`spatial/vectors`, unchanged, must stay green), recording format parsers in three languages (`recording/schema/samples` plus the new truth vectors), beacon-lab unit tests, golden file and Playwright tests.
- Cloud class: 1 (Lab, Python and TypeScript tests run on Linux; the Swift vector test runs on Linux under AD-7 and is only ordering-gated).
- Not in the change: estimator quality or new accuracy claims, adding the Lab to the benchmark, epoch grid, warm-up or freshness rules of the benchmark in the Lab, truth-time offset or clock-sync handling, accepting continuous truth for measured recordings, writing a continuous track from the Lab, changes to the format or to simulator output, replay of `indooro-replay` in this change (not available on Linux without the Swift build; see design "Reproduction").
