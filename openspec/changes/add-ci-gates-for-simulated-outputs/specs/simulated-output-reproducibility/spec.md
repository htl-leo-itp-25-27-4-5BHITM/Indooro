## ADDED Requirements

### Requirement: Every generated simulated output is registered
Every committed file under a root of the register `tools/sim-lab/generated-outputs.json` that a generator writes SHALL be claimed by exactly one register entry or by an `ignore` glob of the register (hand-written files, with a reason): as an output of a `pr` or `slow` entry (regenerated and compared in CI), as a `covered` entry that names an existing test which regenerates and compares it, or as an `excluded` entry with a reason of at least 20 characters. A committed file under a root that no entry claims SHALL make `python3 -I scripts/ci/check_simulated_outputs.py --check-register` exit with code 3 and name the file.

#### Scenario: Unclaimed generated file
- **GIVEN** a new committed file `tools/sim-lab/benchmark/corpus/layouts/gen-d.json` that no register entry or ignore rule claims
- **WHEN** `--check-register` runs
- **THEN** it exits with code 3 and the output names `gen-d.json` and the roots it lies under

#### Scenario: Excluded entry without a reason
- **GIVEN** an `excluded` entry whose `reason` has fewer than 20 characters
- **WHEN** `--check-register` runs
- **THEN** it exits with code 2 and names the entry id

#### Scenario: Covering test was renamed
- **GIVEN** a `covered` entry whose `coveredBy` names a test function that no longer exists in the named file
- **WHEN** `--check-register` runs
- **THEN** it exits with code 2 and names the entry id, the file and the missing function

### Requirement: Regenerated outputs equal the committed files
For every register entry of tier `pr` or `slow`, the checker SHALL run each of the entry's commands (an entry may list several, for example one per layout) into a temporary directory and compare each declared output, where `generated` (relative to `{out}`) may differ in name from `committed` (for example `gen-a/beacons-plan.csv` against `gen-a-planner.csv`), with the committed file in the declared compare mode (`bytes`, `json`, `png`). Any difference SHALL make the checker exit with code 1 and print the entry id, the committed path, the first difference and the exact regeneration command. The checker SHALL NOT write into the work tree unless `--regenerate <id>` is given, and the CI workflow SHALL NOT use that flag.

#### Scenario: Unchanged repository
- **GIVEN** a checkout where the committed corpus layouts and plans were produced by the current generators
- **WHEN** `python3 -I scripts/ci/check_simulated_outputs.py --tier pr` runs in the pinned environment
- **THEN** it exits with code 0 and lists every compared output as equal

#### Scenario: Edited committed output (mutation proof)
- **GIVEN** one number changed by hand in `tools/sim-lab/benchmark/corpus/layouts/gen-a.json`
- **WHEN** the same command runs
- **THEN** it exits with code 1 and prints `DIFF corpus-layouts`, the path of `gen-a.json`, the first differing position, and the regeneration command

#### Scenario: Generator changed without refreshing the output
- **GIVEN** a change to a generator input that alters its output while the committed file stays as it was
- **WHEN** the tier of that entry runs
- **THEN** it exits with code 1 for that entry, and the output of other, unaffected entries is reported as equal

#### Scenario: Work tree untouched
- **GIVEN** a failing comparison
- **WHEN** the checker has finished
- **THEN** `git status --porcelain` is empty and the regenerated files exist only under the temporary directory

#### Scenario: JSON difference names the path
- **GIVEN** two JSON files that differ only in `params.p1m_dbm` (-66.0 against -65.0)
- **WHEN** they are compared in mode `json`
- **THEN** the message names the path `params.p1m_dbm` and both values

### Requirement: Non-determinism is excluded or controlled, never ignored
Before a Python generator runs, the checker SHALL compare the installed versions of numpy, scipy, matplotlib and pandas with `tools/sim-lab/constraints.txt` and SHALL exit with code 2 and the message `environment not pinned` (naming the package and both versions) on a mismatch, without comparing any output. A register entry SHALL declare a tolerance (`floatTolerance`) only together with a `toleranceReason`; an entry with a tolerance and no reason SHALL be rejected with exit code 2. An output that cannot be reproduced on the CI runner SHALL be registered as `excluded` with the reason, not compared loosely.

#### Scenario: Unpinned numpy
- **GIVEN** an environment with numpy 2.6.0 while `constraints.txt` pins 2.5.5
- **WHEN** the checker runs an entry that executes Python
- **THEN** it exits with code 2, prints `environment not pinned: numpy 2.6.0 != 2.5.5`, and compares no file

#### Scenario: Tolerance without reason
- **GIVEN** an entry with `floatTolerance` and without `toleranceReason`
- **WHEN** the register is loaded
- **THEN** the checker exits with code 2 and names the entry

#### Scenario: Output without wall-clock content
- **GIVEN** the committed `sprint_simulation_results.json`
- **WHEN** the test of the register reads its top-level keys
- **THEN** they are exactly `label`, `seed`, `params`, `E1_rssi_vs_distance`, `E2_filters`, `E2_static_4m`, `E3_distance_estimation`, `E4_positioning`, and no key or value holds a timestamp or an absolute path

### Requirement: The research results are regenerated in CI on a defined schedule
A workflow SHALL run the `slow` entries (the beacon-signal research run) nightly, on manual dispatch, on pull requests labelled `run-regenerate-gate`, and on pull requests that change the research outputs, the experiment script or the register. It SHALL run the `pr` entries nightly and on pull requests that change one of their inputs, outputs, the checker, the register or the workflow (the research outputs are inputs of the slow tier only). The fast job SHALL have `timeout-minutes` of at most 10 and the slow job at most 25. Pull requests that touch none of these paths SHALL NOT start either job.

#### Scenario: Only a research output changed
- **GIVEN** a pull request that changes only `docs/engineering/research/beacon-signal/sprint_simulation_results.json`
- **WHEN** the workflow evaluates its triggers
- **THEN** the slow job runs and fails if the file does not equal the regenerated one, and the fast job does not run

#### Scenario: Unrelated pull request
- **GIVEN** a pull request that changes only `admin-ui/src/App.tsx`
- **WHEN** the workflow evaluates its triggers
- **THEN** no job of this workflow runs

#### Scenario: Path filter covers the register
- **GIVEN** the register and the workflow file
- **WHEN** a unit test parses both
- **THEN** every `inputs` and `outputs` pattern of every `pr` entry is matched by a `paths:` entry of the workflow, including `scripts/beacon-planner/plan.py`

#### Scenario: CI never regenerates in place
- **GIVEN** the workflow file
- **WHEN** a unit test reads it
- **THEN** it does not contain `--regenerate`

### Requirement: Committed research results are current and stay labelled simulated
The committed file `docs/engineering/research/beacon-signal/sprint_simulation_results.json` SHALL equal the output of the current `sprint_beacon_signal.py` in the pinned environment. Their label SHALL remain `SIMULIERT (Modell, keine eigene Messung)`, `RESULTS.md` SHALL state that no value in them was measured by the team and SHALL carry the date of the last regeneration, and no register entry or document written by this change SHALL describe a simulated or external value as measured.

#### Scenario: Parameters match the registry
- **GIVEN** the committed JSON (refreshed by task 6.2)
- **WHEN** a test compares its `params` with `SignalParams()` of `tools/sim-lab/indooro_sim/signal.py`
- **THEN** every key and value is equal (for example `p1m_dbm` is -66.0 and `sigma_people_db` is present)

#### Scenario: Label preserved
- **GIVEN** a regeneration that returns a JSON whose `label` is not `SIMULIERT (Modell, keine eigene Messung)`
- **WHEN** the checker compares it with the committed file
- **THEN** it exits with code 1 and the first difference is the `label` path

#### Scenario: Stale results are detected
- **GIVEN** the research JSON committed on 2026-12-05 (`p1m_dbm` -65.0) and the simulator of 2026-12-07 (`p1m_dbm` -66.0)
- **WHEN** the slow tier runs
- **THEN** it exits with code 1 and names `params.p1m_dbm`

The figures `figures/sim_*.png` are registered as `excluded` (freetype/font rendering differs between the CI runner and other machines; measured 2026-12-07, design D4 item 4); the JSON they are drawn from is the compared evidence.
