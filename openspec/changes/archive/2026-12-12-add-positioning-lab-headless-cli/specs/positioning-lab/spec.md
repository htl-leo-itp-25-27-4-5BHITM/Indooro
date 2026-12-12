## ADDED Requirements

### Requirement: Lab offers a headless evaluation command
The Lab SHALL provide a command `evaluate` in `tools/beacon-lab/src/cli/main.ts`, started with `npm run cli -- evaluate`, that reads one recording (any format accepted by the import), an Indooro layout JSON or the built-in fictional plan, an algorithm and optional configuration overrides, runs the same `runPositioning` pipeline as the browser, and writes the result as JSON of format `indooro-positioning-lab-results/1` to standard output or to the file given with `--out`. The command SHALL run on Node without a browser, DOM, IndexedDB, network access or login, and SHALL NOT modify any input file.

#### Scenario: Evaluate the synthetic sample recording
- **GIVEN** `samples/synthetic-indooro-recording.jsonl` and `samples/layout-synthetic-testraum.json`
- **WHEN** `npm run cli -- evaluate --recording samples/synthetic-indooro-recording.jsonl --layout samples/layout-synthetic-testraum.json --algorithm weighted-centroid` is run
- **THEN** standard output is one JSON document with `format` `indooro-positioning-lab-results/1`, one entry in `results` whose `metrics.epochsWithTruth` is greater than 0, and the process exits with code 0

#### Scenario: Same numbers as the pipeline
- **GIVEN** an import outcome and campaign built by the CLI for a recording
- **WHEN** `runPositioning` is called directly with the same run, campaign, configuration and options
- **THEN** `metrics`, `dynamic` and `configHash` of the CLI result are equal to the direct result

#### Scenario: Browser-only code is not loaded
- **GIVEN** the source files under `src/cli/`
- **WHEN** their relative imports are followed transitively
- **THEN** the closure contains no React, no `src/ui/` module other than the pure data module `src/ui/components/metricDefinitions.ts`, no `src/map/` `ReportPreview` or `data/store` module

### Requirement: Headless results keep origin, unit, warnings and the engine label
Every headless result SHALL contain, unchanged, the `origin`, `metrics.unit`, `warnings` and `configHash` that the pipeline produced, a `limitations` list built with the report model's `buildLimitations`, and an object `cli` with `engine` equal to `"lab-approximation"`, an `engineNote` stating that Lab algorithms are approximations that are not used for decisions, the resolved algorithm, origin and its source (`flag`, `file`, `filename` or `default`), kind and its source, scale confirmation, path-loss source, and for every input file its base name and SHA-256. The command SHALL NOT report distances in metres unless the scale was confirmed with a non-empty note (`--confirm-scale`), and SHALL NOT infer an origin other than the values of `DataOrigin`.

#### Scenario: Unconfirmed scale stays in layout units
- **GIVEN** a layout without a confirmed scale and no `--confirm-scale` flag
- **WHEN** the command evaluates a recording with reference points
- **THEN** `results[0].metrics.unit` is `"LE"`, `cli.resolved.scaleConfirmed` is `false` and `results[0].warnings` contains the existing unconfirmed-scale warning

#### Scenario: Confirmation needs a note
- **WHEN** the command is started with `--confirm-scale ""`
- **THEN** it exits with code 1 and writes a usage error to standard error

#### Scenario: Synthetic data is labelled
- **GIVEN** an input file whose name starts with `synthetic`
- **WHEN** the command evaluates it without `--origin`
- **THEN** `cli.resolved.origin` is `"synthetic"`, `cli.resolved.originSource` is `"filename"` or `"file"`, `hasSyntheticData` is `true` and `limitations` contains the synthetic-data statement

#### Scenario: Undeclared origin is unknown
- **GIVEN** an input file that declares no origin and whose name does not start with `synthetic` or `synthetisch`
- **WHEN** the command evaluates it without `--origin`
- **THEN** `cli.resolved.origin` is `"unknown"`, `cli.resolved.originSource` is `"default"` and `cli.resolved.simulated` is `false`; the origin is never defaulted to `"real"` (extend-recording-format-provenance, origin rule for undeclared data)

#### Scenario: Every DataOrigin is accepted and simulated is derived
- **WHEN** the command is started with `--origin` set to `real`, `synthetic`, `simulated`, `external` or `unknown`
- **THEN** it accepts the value, `cli.resolved.origin` and `results[0].origin` carry it, and `cli.resolved.simulated` is `true` for `synthetic` and `simulated` and `false` otherwise

#### Scenario: Engine label is always present
- **WHEN** the command succeeds for any input
- **THEN** `cli.engine` equals `"lab-approximation"`

### Requirement: Headless evaluation is deterministic when the clock is fixed
With `--now <ISO timestamp>` the command SHALL derive all identifiers from input content, SHALL set `generatedAt`, `computedAt`, the run's `createdAt` and the import's `importedAt` to that timestamp, and SHALL produce byte-identical output for identical inputs and arguments. Without `--now` the real clock is used and only timestamp fields differ between runs.

#### Scenario: Two runs with a fixed clock
- **GIVEN** the same inputs and `--now 2026-01-01T00:00:00.000Z`
- **WHEN** the command is run twice
- **THEN** the two outputs are byte-identical

#### Scenario: Golden file
- **GIVEN** `samples/cli/expected-weighted-centroid.json` generated by `npm run cli:golden`
- **WHEN** the golden test runs the command on the committed sample with the same arguments
- **THEN** all non-numeric values are equal and all numeric values agree within a relative tolerance of 1e-9, and the test never writes the golden file

### Requirement: Exit codes and streams are fixed
The command SHALL exit with 0 when the evaluation completed and all requested gates passed, 1 for usage errors, 2 for data errors (unreadable file, blocking import issue, invalid layout, an algorithm that needs calibration runs without any), 3 for a `LeakageError`, and 4 when at least one gate failed. Results SHALL be written only to standard output or `--out`; diagnostics SHALL be written only to standard error. When a gate fails the result SHALL still be written.

#### Scenario: Blocking import issue
- **GIVEN** a CSV whose time column mixes epoch seconds and ISO strings
- **WHEN** the command evaluates it
- **THEN** it exits with code 2, standard output is empty, and standard error names the issue code `mixed-time-formats`

#### Scenario: Unknown flag
- **WHEN** the command is started with `--no-such-flag`
- **THEN** it exits with code 1 and prints the usage text to standard error only

#### Scenario: Calibration overlaps evaluation
- **GIVEN** `--calibration` pointing to the same file as `--recording` with algorithm `knn-fingerprint`
- **WHEN** the command runs
- **THEN** it exits with code 3 and standard error contains the leakage message of the pipeline

#### Scenario: Fingerprint algorithm without calibration
- **WHEN** `--algorithm knn-fingerprint` is given without `--calibration`
- **THEN** the command exits with code 2 and writes no result

### Requirement: Quality gates fail on bad or missing values
The command SHALL support the gates `--max-median`, `--max-p90`, `--max-failure-rate`, `--min-within3` and `--min-epochs`. Each gate SHALL compare the limit with the corresponding field of `metrics` in the unit reported in `metrics.unit`, SHALL record metric, operator, limit, unit, observed value and outcome in `cli.gates.evaluated`, and SHALL fail when the observed value is `null`, not a number, or absent. All gates SHALL be evaluated and reported even when an earlier one failed. Gates SHALL NOT remove, filter or alter any epoch, estimate or warning.

#### Scenario: Gate passes
- **GIVEN** a result with `metrics.median` 2.9 LE
- **WHEN** `--max-median 3.5` is given
- **THEN** `cli.gates.passed` is `true`, the entry has `value` 2.9 and `unit` `"LE"`, and the exit code is 0

#### Scenario: Gate fails
- **GIVEN** a result with `metrics.median` 4.2 LE
- **WHEN** `--max-median 3.5` is given
- **THEN** `cli.gates.passed` is `false`, the exit code is 4, and the result is still written

#### Scenario: No reference points
- **GIVEN** a recording without any truth point
- **WHEN** `--max-median 3.5` is given
- **THEN** the gate entry has `value` `null` and `passed` `false`, and the exit code is 4

#### Scenario: Several failing gates
- **WHEN** `--max-median 0.1` and `--max-p90 0.1` are both violated
- **THEN** `cli.gates.evaluated` contains both entries with `passed` `false`

### Requirement: Configuration overrides are strict
The command SHALL accept `--config <file>` containing a JSON object that overrides fields of `PositioningConfig` (including `params`, `rssiFilter`, `temporal`, `stepSec`, `windowSec`, `staleSec`), SHALL reject keys that are not present in `DEFAULT_POSITIONING_CONFIG` and values of the wrong type with exit code 1, and SHALL record the merged configuration in `results[].config`. Path-loss values given with `--rssi-at-1m` and `--exponent` SHALL be used only when both are present and SHALL set the model source to `manual`.

#### Scenario: Unknown key
- **GIVEN** a config file `{"params": {"weightExponnt": 2}}`
- **WHEN** the command runs with `--config`
- **THEN** it exits with code 1 and standard error names the key `params.weightExponnt`

#### Scenario: Override is applied and visible
- **GIVEN** a config file `{"rssiFilter": {"kind": "ema"}}`
- **WHEN** the command runs with `--config`
- **THEN** `results[0].config.rssiFilter.kind` is `"ema"` and `results[0].configHash` differs from the hash without the file

#### Scenario: Half a path-loss model
- **WHEN** only `--rssi-at-1m -70` is given
- **THEN** the command exits with code 1 and standard error asks for `--exponent` as well
