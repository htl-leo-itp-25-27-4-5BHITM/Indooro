## Context

Binary consumption (verified in the tree of 2026-12-06):
- `replay_adapter.discover(binary)` takes `--replay-bin` or `$INDOORO_REPLAY_BIN`; `identity(binary)` returns `{binary, version, sha256}`.
- `identity()` is called by `bench/runner.py run_suite`, `datasets/static_points.py`, `sensitivity/cli.py`, `plan_eval/cli.py`, `optimize/cli.py`; the three CLIs plus `bench/cli.py` call `discover`.
- CI builds the binary once in `benchmark.yaml` (`replay-binary` job, artifact `indooro-replay`, 7 days) and downloads it in the smoke, nightly and `plan-eval.yaml` jobs. The artifact outlives the commit that built it; a job that downloads an older artifact (or a developer using a local binary from another branch) is the failure mode.
- Result schema `indooro-benchmark-result-1.schema.json` declares `replay` with `additionalProperties: false` and required `binary`, `sha256`.

## Goals / Non-Goals

Goals: the binary states which source it was built from; sim-lab compares that with the checked-out tree and refuses (CI) or warns (local); the result records it. Cheap: no build-system change, no new dependency.
Non-goals: reproducible builds; protecting against a deliberately forged stamp; comparing against `main`.

## Decisions

D1 Provenance key is the git **tree id of the IndooroKit package directory** (`git rev-parse HEAD:swift/indooro-EinkaeuferFinal/Packages/IndooroKit`), not the commit. Reason: a commit that only changes docs or Python must not invalidate the binary; any change under the package (the only thing the binary is built from; `Package.swift` has no path dependency outside it, verified: targets are all local to `Sources/`) changes the tree id. The commit id is recorded too, for humans. Alternative rejected: commit id only (false alarms on every unrelated commit, the PR-merge commit in CI differs from the head commit); SHA-256 (not reproducible, see Why).
D2 The stamp is a generated Swift source: committed default `BuildStamp.swift` with `static let tree = "unstamped"`; `scripts/ci/stamp-replay-build.sh` overwrites it with tree, commit, dirty, swift version, platform before `swift build`. Alternatives: `-Xswiftc -D` flags (cannot carry strings), a SwiftPM build-tool plugin (heavy, plugin sandbox, macOS differences), a post-build binary patch (fragile). Committed default keeps `swift build`/Xcode working unchanged. Dirty is computed with `git status --porcelain -- <IndooroKit dir>` ignoring `BuildStamp.swift`, so the stamp itself never makes the tree dirty.
D3 `--version` line format (one line, space separated `key=value`, stable keys): `indooro-replay build tree=<40 hex|unstamped> commit=<40 hex|unknown> dirty=<true|false|unknown> swift=<x.y.z|unknown> platform=<linux|macos>`. Parsed by `replay_adapter.parse_version(line) -> dict|None`; an old binary (no `--version`, exit 2 with usage) gives `provenance: null`. `identity().version` keeps the raw first line (existing field, unchanged meaning).
D4 Policy, option `--replay-provenance {warn,require,off}` on every command that takes `--replay-bin`, default from `$INDOORO_REPLAY_PROVENANCE`, else `warn`. Check function `check_provenance(identity, repo_root, policy) -> list[str]` (problems): `unstamped`/old binary, `tree mismatch` (stamped tree != tree of the checkout), `dirty=true` when the stamp says so. `warn`: problems on stderr (`warning: replay binary provenance: ...`) and in `replay.provenance.problems`; `require`: `ReplayUsageError` (exit 2, before any recording is generated, same exit as a missing binary); `off`: no check, fields still recorded. The checkout tree id is read with `git rev-parse`; no git or not a work tree: problem `cannot determine checkout tree` (warn) which `require` treats as failure.
D5 Result: `replay.provenance = {tree, commit, dirty, swift, platform, checkoutTree, policy, problems[]}` or `null`; additive and optional; reports print one line "replay provenance: tree ... matches checkout / MISMATCH / unstamped". The result stays deterministic for the same binary and checkout (no timestamps).
D6 CI: `benchmark.yaml` runs the stamp script in `replay-binary` (needs `git`; the `swift:6.2-noble` image ships it; the script adds `safe.directory` for `$GITHUB_WORKSPACE`), and sets `INDOORO_REPLAY_PROVENANCE=require` next to `INDOORO_REPLAY_BIN` in smoke, nightly and `plan-eval.yaml`. PR jobs and nightly build and use the same commit, so the rule holds; a stale artifact fails with a message naming both tree ids.

## Data shapes

`--version` line (D3). `replay.provenance` JSON (D5), schema: object, `additionalProperties: false`, required `tree`, `checkoutTree`, `policy`, `problems`; `tree` is `^[0-9a-f]{40}$` or `unstamped`.

## Error cases

Binary prints garbage for `--version`: provenance null, problem `unstamped`. `--version` hangs: existing 60 s timeout in `identity()`. `INDOORO_REPLAY_PROVENANCE=bogus`: exit 2 naming the allowed values. Shallow clone: `git rev-parse HEAD:<dir>` works without history, so `fetch-depth` does not matter.

## Risks

A stamp script that fails silently would leave `unstamped` binaries, which `require` then rejects (fails loudly, intended). The tree id changes on any edit under the package including tests, so a test-only commit forces a rebuild; accepted, the build is minutes and built per workflow run anyway. Mixing the merge-commit checkout with a head-commit stamp cannot happen because both jobs share one workflow run.

## Migration

Existing result files without `provenance` remain valid. Old binaries give `unstamped` (warn locally). No baseline change.

## Open questions for the team

- Should local default be `require` once the stamp script is part of the field/dev workflow? (Proposed: stay at `warn`.)
- Should `scripts/field/compare_positioning.sh` print the stamp in its header? (Not in this change.)
