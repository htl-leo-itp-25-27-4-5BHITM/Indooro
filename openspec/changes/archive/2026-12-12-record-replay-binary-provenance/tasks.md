## 0. Preconditions

- [x] 0.1 EP-05 (`indooro-replay`), EP-09 (benchmark harness) and EP-62 (report generator) are merged on `eng/integration`; `ls tools/sim-lab/indooro_sim/bench/replay_adapter.py swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/main.swift` succeeds.
- [x] 0.2 No swift-lane change is in progress (`docs/engineering/backlog.yaml` lanes) and no simlab-lane change edits `replay_adapter.py` (check open PRs). Deviation (orchestrator, 2026-12-06): EP-80 #470 and EP-113 #478 are in progress in the swift lane but touch other IndooroKit files (no overlap with `IndooroReplayCLI`, `BuildStamp.swift`, `replay_adapter.py`; reviewer check on #484); no other open PR edits `replay_adapter.py`.
- [x] 0.3 `git rev-parse HEAD:swift/indooro-EinkaeuferFinal/Packages/IndooroKit` prints a 40 hex id and `grep -c replay tools/sim-lab/benchmark/baseline.json` is 0.

## 1. Tests first (red)

- [x] 1.1 `tools/sim-lab/tests/bench/test_provenance.py`: `parse_version` (stamped, unstamped, garbage, empty), `check_provenance` for match, mismatch, unstamped, dirty, no git; policies warn/require/off; `INDOORO_REPLAY_PROVENANCE=strict` exit 2. Use a stub binary (`tests/bench/stub_replay.py` extended with `--version` and an env `STUB_VERSION_LINE`).
- [x] 1.2 `tools/sim-lab/tests/bench/test_provenance_cli.py`: scenarios of the delta spec through `simlab benchmark run --suite smoke` (stale refused, warns locally, matching, old binary), one case each for `sensitivity run`, `plan-eval`, `optimize` showing the same exit 2 under `require`.
- [x] 1.3 `tools/sim-lab/tests/bench/test_stamp_script.py`: run `scripts/ci/stamp-replay-build.sh` in a temporary git repository (clean, dirty, twice, without `.git`), read `BuildStamp.swift`.
- [x] 1.4a In `test_provenance.py` and the existing plan_eval/sensitivity/optimize CLI tests: `monkeypatch.delenv("INDOORO_REPLAY_PROVENANCE", raising=False)` (the variable is set by CI only on the `simlab` steps); plan-evaluation and sensitivity results with `provenance` validate against their schemas, with an unknown key they still fail (`tools/sim-lab/plan_eval/schema/samples`, `tools/sim-lab/studies/schema/result-samples`).
- [x] 1.4 Extend `tools/sim-lab/tests/bench/test_result_schema.py` with `schema/samples/valid/provenance.json` and `invalid/provenance-bad-tree.json`; add a test that two results differing in `replay` only give the same `check` output.
- [x] 1.5 Swift test in `Tests/IndooroReplayTests/ReplayCLIExitCodeTests.swift`: `--version` prints one line matching the D3 pattern and exits 0; no arguments still exits 2.
- [x] 1.6 Change `tools/sim-lab/tests/bench/test_real_replay.py::test_real_binary_reports_its_strategies_and_has_no_version`: accept `version` None (old artifact) or a D3 line; rename to `..._and_reports_its_version_line`.

## 2. Swift binary

- [x] 2.1 `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/BuildStamp.swift`: `enum BuildStamp { static let tree = "unstamped"; commit = "unknown"; dirty = "unknown"; swift = "unknown" }`; platform from `#if os(Linux)`.
- [x] 2.2 `Sources/IndooroReplayCLI/main.swift`: `--version` branch before the `--help` check (print the D3 line, `exit(0)`); add `--version` to `usage`.
- [x] 2.3 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter IndooroReplayTests` green (task 1.5 turns green).

## 3. Stamp script

- [x] 3.1 `scripts/ci/stamp-replay-build.sh` (POSIX sh, no dependency beyond git): `safe.directory` for the work tree, tree id via `git rev-parse HEAD:<dir>`, commit, dirty via `git status --porcelain -- <dir> ':!<dir>/Sources/IndooroReplayCLI/BuildStamp.swift'`, swift via `swift --version`, writes the file; `unknown` fallbacks, exit 0.
- [x] 3.2 `pytest tools/sim-lab/tests/bench/test_stamp_script.py -q` green.

## 4. sim-lab

- [x] 4.1 `tools/sim-lab/indooro_sim/bench/replay_adapter.py`: `parse_version`, `checkout_tree(repo_root)`, `check_provenance`, `PROVENANCE_POLICIES`, extend `identity()` with `provenance`; update the module docstring (the "has no --version" sentence).
- [x] 4.2 Option `--replay-provenance` and env handling in `bench/cli.py` (run, both code paths: suites and `--suite external-static`), `sensitivity/cli.py`, `plan_eval/cli.py`, `optimize/cli.py`; the check runs right after `discover`, before generation; write `replay.provenance` into the results (`bench/runner.py assemble`, `sensitivity/aggregate.py assemble`, plan-eval and optimize identity blocks).
- [x] 4.3 Schemas: optional `provenance` in `tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json` (`replay`), `tools/sim-lab/plan_eval/schema/indooro-plan-evaluation-1.schema.json` (`replayBinaryIdentity`) and `tools/sim-lab/studies/schema/indooro-sensitivity-result-1.schema.json` (`replay`); samples of task 1.4. `identity()` itself keeps its three keys; `attach_provenance` adds the block. `bench/report.py`, `bench/htmlreport/sections.py identity_and_limits` (line 351), `sensitivity/report.py` (line 98), `plan_eval/report.py` (line 84): one provenance line (regenerate golden files in `tests/bench/golden` only where the line appears; review the diff).
- [x] 4.4 `pytest tools/sim-lab/tests -q` green (all of 1.1 to 1.4, 1.6 with the stub; 1.6 skipped without `INDOORO_REPLAY_BIN`).

## 5. CI and docs

- [x] 5.1 `.github/workflows/benchmark.yaml` and `.github/workflows/plan-eval.yaml`, job `replay-binary` of each: first `command -v git >/dev/null || { apt-get update && apt-get install -y --no-install-recommends git; }`, then `sh scripts/ci/stamp-replay-build.sh` before `swift build`, then print `indooro-replay --version`. Set `INDOORO_REPLAY_PROVENANCE: require` as step-level `env:` on the `simlab benchmark run` steps (smoke, scoring, store-families), on `simlab plan-eval` in the `real` job; not via `$GITHUB_ENV`, not in the `stub` job, not on `pytest` steps. Keep the paths filters. Validate with `python3 -c "import yaml,sys; yaml.safe_load(open(sys.argv[1]))" <file>`.
- [x] 5.2 `tools/sim-lab/docs/BENCHMARK.md` and `tools/sim-lab/README.md`: how to build a stamped binary locally (`sh scripts/ci/stamp-replay-build.sh && swift build -c release --product indooro-replay`), the policy table, "the SHA-256 is not reproducible, compare trees". Reset the stamp afterwards: `git checkout -- .../BuildStamp.swift`.
- [ ] 5.3 (Mensch: check the first `benchmark.yaml` run on the PR in GitHub Actions: `replay-binary` prints a `tree=` that equals the PR checkout and the smoke job passes with `require`).

## 6. Final verification

- [x] 6.1 `npx -y @fission-ai/openspec@1.3.1 validate record-replay-binary-provenance --strict` and `validate --all --strict`.
- [x] 6.2 `swift test` (IndooroKit, Linux), `pytest tools/sim-lab/tests -q`, `python3 tools/sim-lab/benchmark/check_baseline_revision.py --base-ref origin/eng/integration` exit 0 (baseline untouched).
- [x] 6.3 `git status` shows `BuildStamp.swift` with the committed default `unstamped` values.
