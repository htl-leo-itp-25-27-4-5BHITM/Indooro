## 0. Preconditions

- [x] 0.1 Confirm EP-11 and EP-29 are merged: `ls tools/beacon-lab/src/data/recordingTruth.ts tools/beacon-lab/src/cli/headless.ts` and `git log --oneline -3 -- tools/beacon-lab/src/cli`. Confirm `recording/schema/` holds `origin-resolution.json` and `samples/expectations.json`.
- [x] 0.2 Record the starting state and quote it in the PR: `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm run typecheck && npm test`, then the reproduction of design.md ("Reproduction"): install sim-lab (`cd tools/sim-lab && python3 -m venv .venv && .venv/bin/pip install -c constraints.txt -e .`), `simlab generate straight --seed 1 --out /tmp/rec`, `npm run -s cli -- evaluate --recording /tmp/rec/straight-seed1.jsonl --layout /tmp/rec/straight-seed1.layout.json --matching interpolate --now 2026-12-06T00:00:00.000Z --out /tmp/before.json`; expect `epochsWithTruth` 0.
- [x] 0.3 Check lane order: `grep -n "in-progress" docs/engineering/backlog.yaml | grep -E "lane: (beaconlab|recording|docs|simlab)"`. Another beaconlab or recording change in progress: wait or rebase on it (shared files: `pipeline.ts`, `import.ts`, Lab docs).
- [ ] 0.4 Check CI triggers: `.github/workflows/beacon-lab.yaml` and `recording-format.yaml` list `recording/**`; `swift-linux.yaml` does not. Decide with the lane owner: add `recording/schema/truth-at-time-vectors.json` to the `swift-linux.yaml` path filters (ci lane, one line, only while no ci-lane change is in progress) or note in the PR that the Swift vector test was run by hand.
  Decision: no edit of the ci-lane file `swift-linux.yaml`; the Swift vector test (1.4) is not run in the cloud (see PR).
  Review note (EP-101 review): left open. The task asks for a decision with the lane owner between adding the path filter or noting that the Swift vector test was run by hand; neither happened (no lane-owner decision recorded, Swift test not run). Until `truth-at-time-vectors.json` is a trigger of `swift-linux.yaml` or 1.4 ran on a Mac (5.6), Swift drift against the vectors is not detected by CI.
- [x] 0.5 Create branch `eng/evaluate-continuous-truth-in-positioning-lab` from `eng/integration`; commit small and push often.

## 1. Shared vectors first (tests before code)

- [x] 1.1 Write `recording/schema/truth-at-time-vectors.json` with at least the 12 cases of design decision 7 (`schema` `indooro-truth-at-time-vectors/1`, `note` per case with the hand calculation). Values chosen by hand, not by running an implementation.
- [x] 1.2 Add `tools/beacon-lab/src/positioning/truthVectors.test.ts` reading the file; it fails until section 2.
- [x] 1.3 Add a Python test `test_truth_at_time_vectors` to `recording/conformance/test_conformance.py` with a stdlib implementation of the algorithm of design decision 2 (sorted stable, lower bound, `span <= 0` branch) and, when numpy imports (`unittest.skipUnless` on the import), the check that strictly increasing tracks equal `np.interp` inside the range. Verify: `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py' -v`.
- [ ] 1.4 Add `testSharedTruthVectors` to `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroReplayTests/TruthTrackTests.swift` (reads the JSON via `#filePath`). Runs only while no swift-lane change is in progress (backlog `lane_notes`); verify `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter TruthTrackTests`. No Swift source file changes. If Swift is not installed in the session: `(Lokal: macOS/Xcode)` and leave unticked.
  Waiting for the swift lane (EP-04 in progress) and no Swift toolchain in the cloud session; left open.
- [x] 1.5 Write the remaining failing unit tests named in design "Test Strategy": `reference.test.ts` (track resolver: precedence, outside range falls back to markers, unsorted, equal times, one point), `import.test.ts` additions (origin gate: simulated keeps the track, `measured`, `unknown`, `/2` and no session drop it with `continuous-truth-ignored`; marker count 60 + 2 stays 2), `recordingTruth` default-kind test (line without `kind` is a marker).

## 2. Lab core

- [x] 2.1 `src/core/types.ts`: optional `MeasurementRun.continuousTruth`, `ReferenceInfo`, optional `EvaluationResult.reference`.
- [x] 2.2 `src/positioning/reference.ts`: `trackTruthAt`, `usableContinuousTruth`, fourth parameter of `makeTruthResolver`. Run `npm test -- reference truthVectors` until green.
- [x] 2.3 `src/data/import.ts` (case `"truth"` and end of `parseJsonlFile`): collect continuous lines separately, apply the origin gate with `resolveRecordingOrigin`, issue codes `continuous-truth` (info, new text), `continuous-truth-ignored`, `continuous-truth-duplicate-time`; `ImportOutcome.continuousTruth`. Update the existing assertion in `recordingConformance.test.ts` only if the text is asserted (the code `continuous-truth` stays).
- [x] 2.4 `src/positioning/pipeline.ts` and `src/positioning/metrics.ts`: use the track for truth, dynamic options and lag; warnings and the `reference` object; keep the `run.references.length === 0` warning only when the track is also unusable. Test in `pipeline.test.ts` with a hand-built run (straight track, estimates with known offset): expected median equals the offset. Label the test data `simulated`.
- [x] 2.5 `src/data/recordingTruth.ts`: `continuous: doc.kind === "continuous"` (and correct the header and field comments that say "or absent"), use `trackTruthAt` from `reference.ts` instead of its own `truthAtTime` body (keep the exported name and signature; `positionComparisonV2.test.ts` stays green). Check imports for cycles (`reference.ts` must not import `recordingTruth.ts`).
- [x] 2.6 `src/ui/pages/workflow/importRun.ts` and `src/cli/headless.ts`: carry `continuousTruth` into the run; `cli.resolved.reference` in `src/cli/main.ts`/`output.ts` only when a track exists. `src/data/export.ts`: write and validate the optional field (`bundle-continuous-truth`), bundles without it unchanged.
- [x] 2.7 Verify: `cd tools/beacon-lab && npm run typecheck && npm test`. The golden test must pass without regenerating the golden file; if it does not, the change is wrong, not the file.

## 3. Sample, CLI end-to-end and browser test

- [x] 3.1 Generate and commit the sample (simulated, deterministic): `simlab generate straight --seed 1 --out /tmp/rec` then copy `straight-seed1.jsonl` and `straight-seed1.layout.json` to `tools/beacon-lab/samples/simulated-straight-seed1.jsonl` and `.layout.json` (do not commit `.world.json`). Check `grep -c '"origin":"simulated"'` is 1 and `python3 scripts/field/check_recording_anonymized.py <file>` exits 0. Add rows to `samples/README.md` (origin `simulated`, command used, simlab version from the session line) and correct its first sentence, which says all files there are SYNTHETISCH.
- [x] 3.2 `src/data/samples.test.ts`: the sample imports with 0 references, a 21 point track, origin `simulated`, no unknown beacon ids against its layout.
- [x] 3.3 `src/cli/main.test.ts`: the four spec scenarios of "Evaluation of a simulated recording" (default run, `--max-median 100` exit 0, `--origin real` unused track, golden has no `reference`). Assert `epochsWithTruth > 0` and `median` finite, not a number.
- [x] 3.4 `e2e/continuous-truth.spec.ts`: import wizard with the sample and its layout (helpers in `e2e/helpers.ts`, pattern of `e2e/import.spec.ts`), evaluate, expect the text SIMULIERT in the provenance bar and a visible median value. Run `npm run test:e2e -- continuous-truth` (project `desktop`; the `mobile` project only matches `mobile.spec.ts`, so no mobile run is claimed). If Playwright browsers are not installed in the session: `npx playwright install chromium` first (documented in `tools/beacon-lab/docs/TESTING.md`).

## 4. Documentation

- [x] 4.1 `tools/beacon-lab/docs/IMPORT_FORMATS.md` line 233 and surrounding table: continuous truth becomes a truth track for `simulated` and `external`, ignored otherwise; line without `kind` is a marker.
- [x] 4.2 `tools/beacon-lab/docs/METRICS.md`: section "Referenz bei kontinuierlicher Wahrheit" with the algorithm of design decision 2 (cite the Swift file and `metrics.py`), the epoch difference of decision 3, and the sentence that Lab figures are not benchmark figures. `tools/beacon-lab/docs/CLI.md`: the `reference` keys and the origin rule. `README.md` of the Lab: one sentence in the data section.
- [x] 4.3 Run the docs gate: `cd tools/beacon-lab && npm test -- docsAndWorkflow` and, from the repository root, `node --test "scripts/docs/*.test.mjs"` and `node scripts/docs/check-doc-references.mjs` (as in `.github/workflows/docs-check.yaml`).

## 5. Final verification

- [x] 5.1 `cd tools/beacon-lab && npm run typecheck && npm test && npm run build && npm run test:e2e`.
- [x] 5.2 `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py' -v` and `python3 recording/conformance/run_conformance.py` (expectations of all samples unchanged).
- [x] 5.3 Spatial and benchmark vectors untouched: `git diff --stat origin/eng/integration -- spatial tools/sim-lab scripts/field` is empty.
- [x] 5.4 Re-run the commands of 0.2 and quote the after output in the PR (`epochsWithTruth`, finite median, origin `simulated`, `reference.source`); label the numbers `simulated` and state that they are not benchmark figures.
- [x] 5.5 `npx -y @fission-ai/openspec@1.3.1 validate evaluate-continuous-truth-in-positioning-lab --strict` and `... validate --all --strict`.
- [ ] 5.6 (Lokal: macOS/Xcode) Swift vector test run on a Mac if 1.4 could not run in the cloud session.
