# replay-binary-provenance Specification

## Purpose
Defines how the `indooro-replay` binary reports the source it was built from (`--version` line) and how `scripts/ci/stamp-replay-build.sh` writes that provenance into `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplayCLI/BuildStamp.swift`. Implemented by `IndooroReplayCLI` and the stamp script; CI stamps the build in `benchmark.yaml` and `plan-eval.yaml`.
## Requirements
### Requirement: indooro-replay reports the source it was built from
`indooro-replay --version` SHALL print exactly one line on stdout and exit with code 0, without reading any other argument or file. The line SHALL be `indooro-replay build tree=<T> commit=<C> dirty=<D> swift=<S> platform=<P>` where `<T>` is a 40 character hex git tree id of `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` or the word `unstamped`, `<C>` a 40 character hex commit id or `unknown`, `<D>` one of `true`, `false`, `unknown`, `<S>` the Swift compiler version or `unknown`, and `<P>` one of `linux`, `macos`. A build that was not stamped SHALL print `tree=unstamped`. `--help` and the exit codes 0, 2, 3 of the existing calls SHALL NOT change.

#### Scenario: Stamped build
- **GIVEN** a binary built after `scripts/ci/stamp-replay-build.sh` ran in a clean checkout
- **WHEN** `indooro-replay --version` runs
- **THEN** it prints one line with a 40 hex `tree=` equal to `git rev-parse HEAD:swift/indooro-EinkaeuferFinal/Packages/IndooroKit`, `dirty=false`, and exits 0

#### Scenario: Unstamped developer build
- **GIVEN** a plain `swift build` without the stamp script
- **WHEN** `indooro-replay --version` runs
- **THEN** the line contains `tree=unstamped` and the exit code is 0

#### Scenario: Version does not disturb the existing call
- **WHEN** `indooro-replay` runs without arguments
- **THEN** it prints the usage and exits with code 2 as before

### Requirement: The stamp script describes the checkout and ignores its own file
`scripts/ci/stamp-replay-build.sh` SHALL write `Sources/IndooroReplayCLI/BuildStamp.swift` with the values of D3 for the repository it runs in, SHALL compute `dirty` from changes (tracked or untracked, not ignored) under the IndooroKit directory excluding `BuildStamp.swift`, SHALL write `unknown` for values it cannot determine (no git, not a work tree) and still exit 0, and SHALL be idempotent.

#### Scenario: Dirty tree
- **GIVEN** a tracked file under `Packages/IndooroKit/Sources` with an uncommitted change
- **WHEN** the script runs
- **THEN** `BuildStamp.swift` contains `dirty = "true"`

#### Scenario: Running twice
- **WHEN** the script runs twice in the same clean checkout
- **THEN** the second run leaves `BuildStamp.swift` byte-identical and `dirty` stays `false`

#### Scenario: No git
- **GIVEN** a directory copy without `.git`
- **WHEN** the script runs
- **THEN** the stamp has `tree = "unstamped"`, `commit = "unknown"`, `dirty = "unknown"` and the exit code is 0

