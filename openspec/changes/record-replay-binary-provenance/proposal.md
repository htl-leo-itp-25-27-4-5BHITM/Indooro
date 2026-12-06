## Why

Every sim-lab tool that scores positioning (benchmark `run`/`check`, sensitivity studies, plan evaluation, placement optimizer, report generator) runs the real Swift estimators through a prebuilt `indooro-replay` binary found via `--replay-bin` or `INDOORO_REPLAY_BIN` (`tools/sim-lab/indooro_sim/bench/replay_adapter.py` `ENV_BIN`, `discover`). The binary says nothing about the source it was built from:

- `main.swift` of `IndooroReplayCLI` handles only `--help`/`-h`; there is no `--version`. `replay_adapter.identity()` already asks for `--version`, gets nothing and records `version: null` plus the SHA-256 (module docstring: "It has no `--version` and reports no pipeline revision"). `tools/sim-lab/tests/bench/test_real_replay.py` even asserts `ident["version"] is None`.
- The SHA-256 cannot serve as provenance: the CI build (`.github/workflows/benchmark.yaml` job `replay-binary`: `swift build -c release --product indooro-replay --static-swift-stdlib` in `swift:6.2-noble`) is not byte-reproducible across environments (finding of PR #430: the shas differ per build environment), so equal source gives different shas and different source gives no usable relation.
- Consequence, seen twice on 2026-12-06: the EP-62 report-generator writer used the binary built for EP-06 (older tree), and a stale binary in #430 was only noticed because the regression gate (`simlab benchmark check`, exit 4/5) failed. A study (sensitivity, plan evaluation, optimizer) has no gate at all: it would silently publish numbers (label `simulated`) produced by estimators that are not the checked-out ones.

## What Changes

1. `indooro-replay --version` (exit 0, one line, stdout) prints build provenance compiled in at build time: git tree id of the `Packages/IndooroKit` directory, commit, dirty flag, Swift version, platform. Without a stamp the line says `tree=unstamped` (local `swift build`, Xcode), so a developer build stays usable.
2. A stamp script `scripts/ci/stamp-replay-build.sh` regenerates `Sources/IndooroReplayCLI/BuildStamp.swift` before `swift build` (committed default: `unstamped`). `benchmark.yaml` job `replay-binary` calls it.
3. sim-lab parses the stamp (`replay_adapter.identity()` gains `provenance`), compares the stamped tree id with `git rev-parse HEAD:<IndooroKit dir>` of the checked-out tree and applies a policy: `warn` (default, message on stderr and in the result), `require` (exit 2 before any replay on mismatch, unstamped or dirty), `off`. CI (benchmark smoke, plan-eval nightly) uses `require`.
4. The result JSON `replay` block gets an optional `provenance` object (additive; schema id `indooro-benchmark-result/1` unchanged); the Markdown and HTML reports print it under "Run identity".

Not a goal: byte-reproducible builds (the SHA-256 stays recorded as an identity of the artifact, no longer treated as a provenance claim), changing estimators, changing `baseline.json`.

## Capabilities

- New: `replay-binary-provenance` (the binary reports its provenance; the stamp script; the comparison rule).
- `positioning-benchmark` (ADDED requirements; same capability as EP-09/EP-58 changes, not yet archived, so no MODIFIED): the result carries the provenance and the policy is applied by every command that runs the binary.

## Impact

- Lane: `simlab` (primary, about 250 lines Python + tests). Swift part is small and additive (`BuildStamp.swift`, a `--version` branch in `main.swift`, one test): it runs only while no swift-lane change is in progress (Package.swift is not touched; `NavigationReplay.swift` is not touched). The swift lane positioning-quality stop (`CLOUD-ROUTINE.md`: no new positioning-quality work while the accuracy gate is open) does not apply: this is tooling, not estimator behaviour; no strategy, replay output field (`indooro-position-comparison/2`) or metric changes.
- Files: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/main.swift` + new `BuildStamp.swift`; `Tests/IndooroReplayTests/ReplayCLIExitCodeTests.swift`; `scripts/ci/stamp-replay-build.sh`; `tools/sim-lab/indooro_sim/bench/replay_adapter.py`, `bench/cli.py`, `sensitivity/cli.py`, `plan_eval/cli.py`, `optimize/cli.py` (policy option), `bench/report.py`, `bench/htmlreport/sections.py`; `tools/sim-lab/benchmark/schema/indooro-benchmark-result-1.schema.json` (+ samples); `tools/sim-lab/tests/bench/test_real_replay.py`; `.github/workflows/benchmark.yaml`, `plan-eval.yaml`; docs `tools/sim-lab/docs/BENCHMARK.md`, `README.md`.
- Shared gates and how the change stays inside them: benchmark baseline revision (`baseline-revision-check`): `baseline.json` stores corpus hash and entries only, no replay identity (verified: no `replay` key, no sha in it), and this change does not touch it, so no revision bump and no `changeReason`; `simlab benchmark check` exit codes 4/5 are unchanged; result schema changes are additive and the sample files get one valid sample with `provenance` and one invalid. Swift lane: `swift build`/`swift test` on Linux only (class 1); `benchmark.yaml` paths filter lists `Sources/**`, so the stamp edit triggers the benchmark job on its own PR, which is wanted. No contract ledger, Flyway, admin-ui bundle or visual baseline is touched.
- Dependencies: EP-05 (`indooro-replay`), EP-09 (benchmark), soft EP-26, EP-17, EP-60, EP-62 (consumers). Cloud class 1. No new dependency, no secret, no paid service.
- Not in this change: reproducible builds, caching/artifact reuse across workflow runs, signing of binaries, field scripts `scripts/field/compare_positioning.sh`, the app, estimator revisions (`pipelineRevision` stays in `estimator-defaults.json`).
