# recording-format Specification

## Purpose
Defines the JSON Lines recording format `indooro-recording/3` (session line, data origin, provenance blocks, truth kinds, anonymity rules), how readers treat version 2, and the conformance samples shared by the Swift, TypeScript and Python readers. Implemented by `recording/schema/` and `recording/conformance/`, the Swift reader in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`, the Lab importer in `tools/beacon-lab/src/data/import.ts` and the checkers in `scripts/field/`.
## Requirements
### Requirement: Version 3 keeps the JSON Lines structure
A recording of format `indooro-recording/3` SHALL be a UTF-8 text file with one JSON object per line and a `type` per line from the set `session`, `layout`, `measurement`, `truth`, `event`, `step`, `heading`, `scan`, `sync` and `shadow`. The first non-empty line SHALL be the only `session` line; it SHALL carry `"schema":"indooro-recording/3"`. Every line SHALL carry a finite numeric `t` (seconds). Line types and fields of version 2 SHALL keep their meaning, and readers SHALL accept optional `shadow` lines, the optional role value `exploration` and the optional boolean `shadowMode` in both versions. A `shadow` line SHALL have `legacy` and `engine` sides, each with a status (`none`, `stopped`, `warmingUp`, `searching`, `lowConfidence`, `tracking`, `manual`) and optional numeric `x`, `y`, `confidence`, `t`. Runtime readers SHALL skip unknown line types without an error. Strict format and anonymity validation SHALL reject unsupported types. The format SHALL be described by the JSON Schema `recording/schema/indooro-recording-3.schema.json` (one line per validation) plus the file rules of `recording/README.md`.

#### Scenario: Minimal valid file
- **GIVEN** a file with a `session` line (schema `/3`, origin `measured`, app, deviceModel, os), a `layout` line, two `measurement` lines and one `truth` line
- **WHEN** it is checked against the schema and the file rules
- **THEN** it is valid

#### Scenario: Session is not the first line
- **GIVEN** a file whose first line is a `measurement` and whose second line is the `session` line
- **WHEN** it is checked
- **THEN** the file rule "session first" is violated at line 2

#### Scenario: Two session lines
- **GIVEN** a file with two `session` lines
- **WHEN** it is checked
- **THEN** the file rule "exactly one session" is violated at the second `session` line

### Requirement: Every version 3 recording declares its origin
The `session` line of a `/3` recording SHALL contain `origin` with exactly one of `measured` (explicitly declared by the app recorder), `external` (converted from a third-party dataset) or `simulated` (written by a generator). A missing value, the reader-only value `unknown`, or an unrecognized value SHALL fail strict `/3` validation. A reader SHALL never infer a different origin from other fields of a `/3` file, including the file name.

#### Scenario: Missing origin
- **GIVEN** a `/3` session line without `origin`
- **WHEN** the file is checked
- **THEN** the check fails with the violation "origin missing"

#### Scenario: Unknown origin
- **GIVEN** a `/3` session line with `"origin":"estimated"`
- **WHEN** the file is checked
- **THEN** the check fails and a reader does not guess `measured`

### Requirement: Provenance block per origin
For origin `measured` the session SHALL contain `app`, `deviceModel` and `os` with the patterns of version 2 and SHALL NOT contain `source`. For origin `simulated` it SHALL contain `receiver` and `source` with `kind` `simulator`, `generator` (identifier, at most 64 characters from `[A-Za-z0-9_.:-]`), `version` (at most 32 characters), `seed` (integer, at least 0), `scenarioId` (identifier) and `parameterHash` (64 lowercase hexadecimal characters, SHA-256), and SHALL NOT contain `app`, `deviceModel` or `os`. For origin `external` it SHALL contain `receiver` and `source` with `kind` `dataset`, `datasetId` (identifier), `licence` (identifier of at most 32 characters, for example `CC-BY-4.0`), `citation` (1 to 400 printable characters, no control character) and `converter` (identifier with version), and MAY contain `doi` (pattern `^10\.[0-9]{4,9}/[!-~]+$`), `url` (an `https://` URL of at most 200 characters) and `archiveSha256` (64 lowercase hexadecimal characters); it SHALL NOT contain `app`, `deviceModel` or `os`. Key names SHALL NOT be `name`, `model`, `device`, `host`, `user` or `uuid`.

#### Scenario: Simulated recording
- **GIVEN** a session with origin `simulated`, receiver `profile-ios-default`, source kind `simulator`, generator `indooro-sim-lab`, version `0.1.0`, seed 7, scenarioId `aisle-change`, parameterHash of 64 hexadecimal characters
- **WHEN** the file is checked
- **THEN** it is valid

#### Scenario: Simulated recording without source
- **GIVEN** a session with origin `simulated` and receiver but no `source`
- **WHEN** the file is checked
- **THEN** it is invalid: "source required for origin simulated"

#### Scenario: External recording without licence
- **GIVEN** a session with origin `external` and a `source` of kind `dataset` that has `datasetId`, `citation` and `converter` but no `licence`
- **WHEN** the file is checked
- **THEN** it is invalid: "licence required"

#### Scenario: Measured recording carrying a source
- **GIVEN** a session with origin `measured` and a `source` block
- **WHEN** the file is checked
- **THEN** it is invalid: "source not allowed for origin measured"

#### Scenario: Bad parameter hash
- **GIVEN** a simulator source with `parameterHash` `ABC123`
- **WHEN** the file is checked
- **THEN** it is invalid: the hash is not 64 lowercase hexadecimal characters

### Requirement: Receiver and environment
The session line MAY contain `receiver`, a string of 1 to 64 characters from `[A-Za-z0-9 ,._:()/+-]`: for `measured` the hardware model of the receiving phone is `deviceModel` and `receiver` SHALL be omitted or equal to it; for `simulated` it is the id of the simulated receiver profile; for `external` it is the receiver model named by the dataset. It SHALL never contain a device name or a device identifier. The session line MAY contain `environment`, an object with optional `layoutId` (identifier), `beaconCount` (integer from 0 to 1000) and `ceilingHeightM` (number greater than 0 and at most 30), and no other key.

#### Scenario: Environment with free text
- **GIVEN** an `environment` object with the key `notes`
- **WHEN** the file is checked
- **THEN** it is invalid because the key is unknown

### Requirement: Declared beacon configuration
The session line MAY contain `beacons`, a list of at most 256 objects with required `id` (identifier, same value as `measurement.beacon`), `x` and `y` (numbers, layout units, metres) and optional `measuredPower` (integer from -100 to -30, dBm at 1 m), `txPower` (number from -40 to 20, dBm) and `intervalMs` (integer from 20 to 10000). The list describes the configuration declared by the writer; the replay and all estimators SHALL NOT read it. Positions in `beacons` SHALL NOT replace the beacon elements of the layout used for replay.

#### Scenario: Beacon item without position
- **GIVEN** a `beacons` item with `id` and `measuredPower` but no `x`
- **WHEN** the file is checked
- **THEN** it is invalid: required key `x` missing in `beacons[0]`

#### Scenario: Replay ignores the declaration
- **GIVEN** two otherwise identical recordings, one with `beacons` that differ from the layout
- **WHEN** both are replayed
- **THEN** the results are identical

### Requirement: Truth kind
A `truth` line MAY contain `kind` with `marker` or `continuous`. A `truth` line without `kind` SHALL be read as `marker`. A `truth` line with `marker` (pattern `^M[0-9]{1,3}$`) SHALL NOT have `kind` `continuous`. A `continuous` truth line SHALL carry `t`, `x` and `y` and no other field. Readers that only handle markers SHALL ignore `continuous` lines for marker-based metrics and SHALL NOT count them as markers.

#### Scenario: Continuous truth with marker
- **GIVEN** a `truth` line with `"kind":"continuous"` and `"marker":"M2"`
- **WHEN** the file is checked
- **THEN** it is invalid: a marker needs kind `marker`

#### Scenario: Marker count
- **GIVEN** a simulated file with 60 continuous truth lines and 2 marker truth lines
- **WHEN** a reader counts reference markers
- **THEN** it reports 2

### Requirement: Anonymity holds for every origin
Every `/3` recording SHALL pass the anonymization check of `scripts/field/check_recording_anonymized.py`: no device name, device identifier, person name, host or free text, no UUID other than the allowed project UUID and layout identifiers, and no key outside the allow-list of the schema. The only free-text field is `source.citation`, restricted by length and character set (see above); it SHALL be checked for UUID-shaped, e-mail-shaped and URL-with-credentials content.

#### Scenario: Device name in a measured recording
- **GIVEN** a measured session with an extra key `deviceName`
- **WHEN** the anonymization check runs
- **THEN** it reports the denied key `deviceName` and exits 1

#### Scenario: E-mail address in a citation
- **GIVEN** an external session whose `citation` contains `someone@example.org`
- **WHEN** the anonymization check runs
- **THEN** it reports a violation for `source.citation`

### Requirement: Readers accept version 2 and resolve its origin
Every reader SHALL accept `indooro-recording/2` and files without a session line that have the version 2 structure. A `/2` recording or any recording without an explicit origin SHALL resolve to `unknown` in the reader origin enum. Strict validation still rejects a `/3` session missing its origin. Readers SHALL use `measured` only for an explicit `measured` declaration in the session line written by the app recorder. File names SHALL NOT influence the resolved origin. Every consumer SHALL propagate `unknown` in machine output and show it in human-facing output. `unknown` SHALL NOT satisfy any requirement for measured evidence. Swift, TypeScript and Python SHALL pass every case in `recording/schema/origin-resolution.json`. Readers of an unrecognized schema version SHALL report it and decode it as the latest known version. The strict checker SHALL reject it.

#### Scenario: Renaming a legacy recording
- **GIVEN** identical `/2` bytes named `rehearsal-copy.jsonl` and `walk-copy.jsonl`
- **WHEN** readers resolve and report the origin
- **THEN** both stay `unknown` and neither is eligible as measured evidence

#### Scenario: Nameless streamed input
- **GIVEN** a stream without a file name or session line
- **WHEN** it is read and reported
- **THEN** the origin is `unknown` in machine and human output, and it is ineligible as measured evidence

#### Scenario: File name does not override version 3
- **GIVEN** `synthetic-copy.jsonl` with a `/3` session line of origin `measured`
- **WHEN** the origin is resolved
- **THEN** it is `measured`

#### Scenario: Unknown schema version
- **GIVEN** a session line with `"schema":"indooro-recording/4"`
- **WHEN** the Lab imports it
- **THEN** it shows the warning "Unbekannte Aufnahme-Version" and reads the file like version 3

### Requirement: Conformance samples and runners
The repository SHALL contain conformance samples in `recording/schema/samples/valid/*.jsonl` and `recording/schema/samples/invalid/*.jsonl` and a file `recording/schema/samples/expectations.json` that gives for every sample: `valid` (boolean), for invalid samples the violated `rule` and `line`, for valid samples a `summary` (schema, origin, line counts per type, truth marker count, truth continuous count), and the expected behaviour of the readers. The valid set SHALL contain at least one sample per origin, one `/2` sample with and one without a session line, one with `shadow` lines, one with all line types, and one with continuous truth; the invalid set SHALL contain at least one sample per rule of this capability (at least 12). A runner SHALL exist in Python (stdlib validator for the schema plus file rules), in Swift (`NavigationRecordLine.parse(jsonl:)` and origin resolution) and in TypeScript (Lab importer); each SHALL pass all samples. The anonymization checker SHALL accept every valid sample and reject every invalid sample that violates an anonymity or structure rule. CI SHALL run all runners on every change below `recording/`, `scripts/field/check_recording_anonymized.py` or the reader sources.

#### Scenario: All runners agree
- **GIVEN** the sample `valid/v3-simulated.jsonl`
- **WHEN** the Python runner, the Swift test and the Lab test read it
- **THEN** each reports schema `indooro-recording/3`, origin `simulated`, and the line counts of `expectations.json`

#### Scenario: A new rule without a sample
- **GIVEN** a pull request that adds a rule to the schema without an invalid sample
- **WHEN** the conformance test `every rule has an invalid sample` runs
- **THEN** it fails and names the rule

#### Scenario: Reader tolerates what the schema rejects
- **GIVEN** the invalid sample `invalid/v3-unknown-line-type.jsonl` with a line type unknown to the readers
- **WHEN** the Swift parser reads it
- **THEN** the unknown line is skipped, the parse succeeds, and the strict runners reject the file

### Requirement: Writers emit the origin that matches their data
The iOS recorder SHALL write `/3` with origin `measured`. Python generators that fabricate recordings (`scripts/field/make_synthetic_recordings.py`, and later the simulator and dataset converters) SHALL write `/3` with origin `simulated` or `external` and a complete `source`. No tool SHALL write origin `measured` for fabricated data, and no tool SHALL change the origin of an existing file when it copies or anonymizes it.

> **Status 2026-12-12 — NOT MET:** the iOS recorder still writes `indooro-recording/2` without `origin` (`RecordingMetadata.schema` in `NavigationReplay.swift`, kept at `/2` on purpose until task 7.1); its recordings resolve to origin `unknown` and cannot count as measured evidence. The Python generators write `/3` with `simulated` or `external` as specified. Tracked: none (task 7.1 of the archived `extend-recording-format-provenance` stayed open).

#### Scenario: Rehearsal generator
- **GIVEN** `make_synthetic_recordings.py` run with its default seed
- **WHEN** a file is written
- **THEN** its session has origin `simulated`, `source.generator` `make_synthetic_recordings`, a parameter hash that is identical across runs, and the file passes the checker

#### Scenario: Anonymizing keeps origin
- **GIVEN** a `/3` recording with origin `external`
- **WHEN** `anonymize_recording.py` processes it
- **THEN** the output has origin `external` and an unchanged `source`

### Requirement: Lab data origin and roles cover all origins
The Positioning Lab SHALL represent the data origins `real` (a recording with origin `measured`), `synthetic` (as before: generated inside the Lab), `simulated`, `external` and `unknown`, and the roles `calibration`, `evaluation` and `exploration`. The importer SHALL map `measured` to `real` without changing stored data of existing runs, SHALL show the `source` of a `/3` file (generator, seed and scenario, or dataset id and licence) in the import summary, SHALL recognise the line type `shadow` and the role `exploration` without a warning, and SHALL NOT import `shadow` lines as measurements. The Lab SHALL preserve and display `unknown`. Only explicitly measured recordings imported as `real` SHALL qualify as measured recording evidence.

#### Scenario: Import of an external recording
- **GIVEN** a `/3` file with origin `external` and licence `CC-BY-4.0`
- **WHEN** it is imported in the Lab
- **THEN** the suggested origin is `external`, the summary names the dataset id and licence, and the run is not labelled `real`

#### Scenario: Shadow lines
- **GIVEN** a recording with 120 `shadow` lines and role `exploration`
- **WHEN** it is imported
- **THEN** no unknown-line-type warning appears, an info message states that 120 shadow lines were not imported as measurements, and the role is accepted

### Requirement: Label grammar is checked on Unicode scalars by every parser
The labels of a recording SHALL be judged on Unicode scalars, never on grapheme clusters: a `truth.marker` is valid only if it matches `^M[0-9]{1,3}$` and a `sync.label` only if it matches `^sync-[0-9]{1,4}$`, where `[0-9]` is the ASCII range U+0030 to U+0039. A digit followed by a combining or extending scalar (for example U+0301, U+20E3, U+200D) SHALL be invalid wherever it appears. The Swift helpers `RecordingMetadata.isValidMarker` and `isValidSyncLabel`, the Python conformance runner and the anonymization checker SHALL give the same verdict for every input; the Lab importer SHALL give it for `truth.marker` (it does not evaluate `sync.label`). The shared conformance samples SHALL contain one invalid sample per grammar with a digit plus combining scalar, named by the rules `marker-grammar` and `sync-label-grammar` of the schema.

#### Scenario: Marker with a combining scalar is rejected
- **GIVEN** the label `M5` followed by U+0301
- **WHEN** `RecordingMetadata.isValidMarker` is called and the Python runner validates the sample `invalid/v3-truth-marker-combining-scalar`
- **THEN** the helper returns false and the runner reports rule `marker-grammar` on line 5

#### Scenario: Sync label with a combining scalar is rejected
- **GIVEN** the label `sync-5` followed by U+0301
- **WHEN** `RecordingMetadata.isValidSyncLabel` is called and the Python runner validates `invalid/v3-sync-label-combining-scalar`
- **THEN** the helper returns false and the runner reports rule `sync-label-grammar` on line 5

#### Scenario: Plain labels stay valid
- **GIVEN** the labels `M0`, `M999`, `sync-0` and `sync-9999`
- **WHEN** the Swift helpers are called
- **THEN** all return true; `M1000`, `M`, `m1`, `M5\n`, a fullwidth digit and `sync-12345` return false

#### Scenario: Lab drops the label but keeps the position
- **GIVEN** the sample `invalid/v3-truth-marker-combining-scalar`
- **WHEN** the Lab importer reads it
- **THEN** the import succeeds with an `invalid-marker` warning, the reference keeps its x and y and has no label

