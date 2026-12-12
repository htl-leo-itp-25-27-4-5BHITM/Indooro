## ADDED Requirements

### Requirement: sim-lab compares the replay binary's provenance with the checked-out tree
Every sim-lab command that runs `indooro-replay` (`benchmark run` including `--suite external-static`, `sensitivity run`, `plan-eval`, `optimize`) SHALL read the binary's `--version` provenance, SHALL compare its `tree` with `git rev-parse HEAD:swift/indooro-EinkaeuferFinal/Packages/IndooroKit` of the repository it runs in, and SHALL apply the policy of `--replay-provenance {warn,require,off}` (default `$INDOORO_REPLAY_PROVENANCE`, else `warn`). Problems are: binary without `--version` or `tree=unstamped`, tree mismatch, `dirty=true`, checkout tree not determinable. Policy `warn` SHALL print each problem to stderr and continue; `require` SHALL exit with code 2 naming the stamped and the checkout tree id before any recording is generated or replayed; `off` SHALL skip the check. The SHA-256 SHALL still be recorded and SHALL NOT be used for the comparison.

#### Scenario: Stale binary refused in CI mode
- **GIVEN** a stub replay binary whose `--version` reports tree `aaaa...` (40 hex) and a checkout whose IndooroKit tree is `bbbb...`
- **WHEN** `simlab benchmark run --suite smoke --replay-provenance require` runs
- **THEN** it exits with code 2, the message contains both tree ids, and no recording was generated

#### Scenario: Stale binary only warns locally
- **GIVEN** the same stub and mismatch
- **WHEN** the command runs with the default policy
- **THEN** stderr contains `warning: replay binary provenance: tree mismatch`, the run completes, and `replay.provenance.problems` of the result lists the mismatch

#### Scenario: Matching binary
- **GIVEN** a stub whose `--version` tree equals the checkout tree and `dirty=false`
- **WHEN** a command runs with `require`
- **THEN** it runs normally and `replay.provenance.problems` is empty

#### Scenario: Old binary without --version
- **GIVEN** a stub that exits 2 for `--version`
- **WHEN** a command runs with `require`
- **THEN** it exits with code 2 with the problem `unstamped`; with `warn` the run completes and `replay.provenance` is null

#### Scenario: Invalid policy
- **WHEN** `INDOORO_REPLAY_PROVENANCE=strict` is set
- **THEN** the command exits with code 2 and names `warn`, `require`, `off`

### Requirement: The result and the reports record the provenance
`indooro-benchmark-result/1` SHALL accept an optional `replay.provenance` (object or null) with `tree`, `commit`, `dirty`, `swift`, `platform`, `checkoutTree`, `policy`, `problems`; the schema id and every existing required field SHALL stay unchanged, `baseline.json` SHALL NOT change, and `simlab benchmark check` SHALL ignore the field. The Markdown report and the HTML report SHALL print one provenance line under "Run identity". The plan-evaluation result (`strategies[].replayBinaryIdentity`) and the sensitivity result (`replay`) SHALL carry the same optional `provenance` and keep validating against their schemas.

#### Scenario: Old result still valid
- **GIVEN** a committed sample result without `replay.provenance`
- **WHEN** it is validated against the schema
- **THEN** it is valid

#### Scenario: Provenance does not influence the gate
- **GIVEN** two results that differ only in `replay.provenance` and `replay.sha256`
- **WHEN** `simlab benchmark check` runs against the same baseline
- **THEN** both give the same exit code and the same message lines
