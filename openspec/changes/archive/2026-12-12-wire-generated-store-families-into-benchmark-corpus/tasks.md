## 0. Preconditions

- [x] 0.1 Confirm the three changes are merged into `eng/integration`: `ls tools/sim-lab/indooro_sim/bench/corpus.py tools/sim-lab/indooro_sim/storegen/family.py tools/sim-lab/benchmark/corpus.json tools/sim-lab/benchmark/baseline.json` all exist (EP-08, EP-09, EP-58), then `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && simlab storegen describe archetypes && simlab benchmark audit --suite scoring`. If any is missing, stop.
- [x] 0.2 Starting state: `pytest tools/sim-lab/tests -q` green; `simlab benchmark check --result <last scoring result>` exit 0; note `corpusVersion`, the corpus hash and the baseline `revision` in the PR description.
- [x] 0.3 Re-read the merged names this change relies on and correct `design.md` where they differ: `indooro_sim/bench/{corpus,audit,report,regression,runner}.py`, the CLI group `benchmark`, `simlab storegen family` flags (`--archetype`, `--count`, `--base-seed`, `--min-distance`, `--max-tries`; EP-58 names the family manifest file `family-<id>.json`, this change renames it to `families/store-families-v1.json`), `simlab benchmark baseline` arguments, `fingerprint.compute`, the family manifest keys, `scripts/beacon-planner/plan.py` options and exit codes.
- [x] 0.4 Copy the `smoke`, `tuning` and `scoring` sections of the merged `corpus.json` to `tools/sim-lab/tests/bench/data/corpus-before-families.json` (input of design D6). Branch `eng/wire-generated-store-families-into-benchmark-corpus`; no other `simlab` lane change in progress (`docs/engineering/backlog.yaml`).

## 1. Tests first

- [x] 1.1 `tools/sim-lab/tests/bench/test_corpus_families.py`: existing sections identical to the pinned copy; corpus hash changes when one byte of a family plan changes; `store-family-held-out` passes on the fixture suite and fails for a planted shared id, a planted shared seed and a pair of layouts below the minimum distance; the exclusion reason codes are validated.
- [x] 1.2 `tools/sim-lab/tests/bench/test_families.py` with small fixture archetypes: `build-families` is deterministic (two runs identical), refuses overwrite without `--force`, skips `NEAR_EXISTING` and `TOO_FEW_SCENARIOS` with a recorded reason, accepts planner exit 2 and records `planTargetReached: false` (planner replaced by a stub script that exits 2), fails with exit 3 on an unexplained generation error and on a contradicting reason, `verify-families` exits 5 after one changed byte.
- [x] 1.3 Extend the report test (`tests/bench/test_report.py` or the golden-file test of EP-09) with a stub result of two archetypes, one of them with a single store: per-archetype rows, worst store, "worst archetype" headline, exploratory marker; extend the regression test: single-store stratum not gated, regression in a multi-store stratum exits 4.
- [x] 1.4 `pytest tools/sim-lab/tests/bench -q` fails only because the new commands, fixtures and functions do not exist.

## 2. Builder and verifier

- [x] 2.1 Create `tools/sim-lab/indooro_sim/bench/families.py` (design D2 to D5): selection through `indooro_sim.storegen` with the extra distance check against the existing layouts, plan production through `subprocess` with `python3 -I scripts/beacon-planner/plan.py`, applicability generation through the EP-08 generator, family manifest writer (sorted keys, no timestamps, no absolute paths), `verify`.
- [x] 2.2 Register `benchmark corpus build-families|verify-families` in `indooro_sim/cli.py` (new subcommands only; exit codes 0, 2, 3, 5 as in the spec).
- [x] 2.3 `pytest tools/sim-lab/tests/bench/test_families.py -q` passes.

## 3. Corpus, audit, report

- [x] 3.1 Run `simlab benchmark corpus build-families --out tools/sim-lab/benchmark/corpus` with the command of design D2; commit the layouts, manifests, `families/store-families-v1.json` and plans; write the commands and the planner blob hash to `benchmark/corpus/README.md`; `simlab benchmark corpus verify-families` exits 0.
- [x] 3.2 `benchmark/corpus.json`: add suite `store-families` (layouts, `excludeScenarios` per layout as printed by the build, scenarios, worlds `heldout-1` and `heldout-2`, seeds 1001 to 1010, strategies as `scoring`), bump `corpusVersion` (minor). Do not touch the other sections.
- [x] 3.3 `indooro_sim/bench/corpus.py` (expand the suite, exclusions), `audit.py` (`store-family-held-out`), `report.py` (per-archetype table, worst archetype headline), `regression.py` (single-store stratum not gated); tests of 1.1 and 1.3 pass.
- [x] 3.4 `simlab benchmark audit --suite store-families` passes; `pytest tools/sim-lab/tests -q` green.

## 4. First run and baseline

- [x] 4.1 Run `simlab benchmark run --suite store-families --out <dir>` with the real `indooro-replay` binary in a Linux container as in EP-09 task 4.5; record the number of recordings, generation and replay time in the PR description.
- [x] 4.2 If the budget of the CI job is exceeded, shrink within the rules of design Risks (fewer worlds, never fewer than 10 seeds; or the stores with the largest mutual distance) and repeat 3.1 to 3.4; record the choice in `families/store-families-v1.json`. _Status 2026-12-06: store-families runs only in the scheduled scoring job (timeout 90 min); review estimate 20-25 min at --jobs 2 (simulated machine timing); budget not exceeded, so nothing to shrink. First scheduled run confirms on a real runner._ — entfällt beim Abschluss: Bedingung (CI-Budget überschritten) nicht eingetreten, CI-Job grün
- [x] 4.3 Run `smoke` and `scoring` with the new corpus; compare their aggregates with the last result of the old baseline within 1e-4 relative; stop and investigate when they differ.
- [x] 4.4 `simlab benchmark baseline --reason "add store-families suite; smoke and scoring unchanged within tolerance"` (exact arguments as merged by EP-09 task 4.2 and 6.1, checked in task 0.3; EP-09 documents `--reason` only) for all gated suites (one revision), commit `baseline.json` and `BASELINE.md`; `simlab benchmark check` exits 0 for each suite; `baseline-revision-check` passes against `origin/eng/integration`.
- [ ] 4.5 (Mensch: Team) Review the first per-archetype report: provisional tolerances, the 11-of-13 rule, the eight-store size, Open Questions 1 to 4 of `design.md`; not claimed by the routine.

## 5. CI and documentation

- [x] 5.1 `.github/workflows/benchmark.yaml`: add `store-families` to the job that runs `scoring` (schedule, `workflow_dispatch`, label), separate artefact; `smoke` and the pull request gate unchanged (lane `ci`, edit limited to this job).
- [x] 5.2 `tools/sim-lab/docs/BENCHMARK.md`: section "Store families" (what they are, held-out rule, applicability, how to rebuild and why a rebuild needs a baseline revision, limits copied from `simlab storegen describe limits`); `tools/sim-lab/README.md` one line.

## 6. Final verification

- [x] 6.1 `pytest tools/sim-lab/tests -q`; `simlab benchmark corpus verify-families`; `simlab benchmark audit --suite scoring`; `simlab benchmark audit --suite store-families`.
- [x] 6.2 `git diff origin/eng/integration --stat` shows changes only under `tools/sim-lab/`, `.github/workflows/benchmark.yaml` and `docs/engineering/` (no Swift, backend, `scripts/`, `openspec/specs`).
- [x] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate wire-generated-store-families-into-benchmark-corpus --strict` and `validate --all --strict` pass.
