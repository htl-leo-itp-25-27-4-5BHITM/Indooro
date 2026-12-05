## ADDED Requirements

### Requirement: Default anonymisation output does not change
Running `scripts/field/anonymize_recording.py IN OUT` without any new option SHALL produce the same bytes as before this change for every input, and `anonymize_lines(lines)` SHALL return the same lines as before.

#### Scenario: Golden synthetic recording
- **GIVEN** a synthetic recording of `scripts/field/fixtures/synthetic`
- **WHEN** it is anonymised without options
- **THEN** the output equals the output recorded before this change, byte for byte

#### Scenario: Import keeps working
- **GIVEN** `import_recordings.py` is run on an incoming folder with one recording that has a `shopName`
- **WHEN** the import finishes
- **THEN** the written file equals the file written before this change and no manifest is written

### Requirement: Provenance survives anonymisation
Anonymisation SHALL NOT add, remove or change the `schema`, `origin`, `source`, `beacons`, `environment`, `scenario`, `role` or `shadowMode` fields of the `session` line, SHALL NOT change the sequence of `truth.marker` values, and SHALL NOT upgrade a `/2` recording to `/3` or give it an origin. A recording whose origin resolves to `unknown` SHALL stay `unknown`. If a step would violate this, the tool SHALL write nothing and exit with code 1 naming the violated rule.

#### Scenario: Simulated stays simulated
- **GIVEN** a `/3` recording with origin `simulated` and a `source` block with generator, seed and parameter hash
- **WHEN** it is anonymised with every option
- **THEN** the output session line has the same `origin` and the identical `source` block, and the manifest states origin `simulated`

#### Scenario: Old recording stays unknown
- **GIVEN** a `/2` recording without `origin`
- **WHEN** it is anonymised
- **THEN** the output has no `origin` key, the schema string is unchanged and the manifest states origin `unknown`

#### Scenario: Guard rejects a damaging step
- **GIVEN** a test step that rewrites `origin`
- **WHEN** the provenance guard compares before and after
- **THEN** it reports the rule "origin changed", no output file is created and the exit code is 1

### Requirement: Visit time can be removed from a recording
With `--time relative` the tool SHALL subtract the smallest numeric top-level `t` of the file from every numeric top-level `t`, rounded to six decimals, so that the first event is at `0.0` and the distances between events are preserved within 1e-6 s. Without the option `t` SHALL stay unchanged.

#### Scenario: Epoch times become relative
- **GIVEN** a recording whose lines have `t` from `1792000000.0` to `1792000060.5`
- **WHEN** it is anonymised with `--time relative`
- **THEN** the output `t` values run from `0.0` to `60.5` and each difference of two consecutive `t` values equals the input difference within 1e-6

#### Scenario: Analysis result is unchanged
- **GIVEN** a synthetic recording and its shifted copy
- **WHEN** both are analysed with `analyze_walk.py` (Swift replay replaced by `stub_swift.py`)
- **THEN** the replay metrics and the marker errors are equal, only the printed absolute times differ

### Requirement: Foreign beacon identities can be hidden
With `--scan-ids pseudonymise` the tool SHALL replace every distinct `(major, minor)` of `scan` lines by a different distinct pair within `0..65535`, the same input pair always by the same output pair within one file, and SHALL NOT write or print the mapping. With `--scan-ids drop` it SHALL remove all `scan` lines. Layout beacon ids in `measurement` lines SHALL stay unchanged.

#### Scenario: Pseudonymised scan identities
- **GIVEN** a recording with `scan` lines for pairs (7, 99) three times and (8, 12) once
- **WHEN** it is anonymised with `--scan-ids pseudonymise --seed 1`
- **THEN** no output `scan` line has the pair (7, 99) or (8, 12), the three former (7, 99) lines share one new pair that differs from the new pair of (8, 12), and `rssi` and `t` of every line are unchanged

#### Scenario: Dropped scan lines
- **GIVEN** a recording with 60 `scan` lines
- **WHEN** it is anonymised with `--scan-ids drop`
- **THEN** the output has no `scan` line, all other lines are present and the manifest step `scan-drop` has count 60

#### Scenario: Seed without pseudonymisation
- **GIVEN** the option `--seed 5` without `--scan-ids pseudonymise`
- **WHEN** the tool starts
- **THEN** it exits with code 2 and writes nothing

### Requirement: Session detail can be reduced for measured recordings
With `--coarsen-session` the tool SHALL reduce `session.deviceModel` to its family prefix and `session.os` to the major version, and for a `measured` `/3` recording set `receiver` to the new `deviceModel`. For origins `simulated` and `external` it SHALL change nothing. The result SHALL pass `check_recording_anonymized.py`.

#### Scenario: Hardware model and OS reduced
- **GIVEN** a session line with `deviceModel` `iPhone15,3` and `os` `iOS 18.1.1`
- **WHEN** it is anonymised with `--coarsen-session`
- **THEN** the output has `deviceModel` `iPhone` and `os` `iOS 18` and the checker reports no violation

#### Scenario: Simulated session untouched
- **GIVEN** a `/3` session with origin `simulated`
- **WHEN** it is anonymised with `--coarsen-session`
- **THEN** the session line is identical and the manifest step `session-coarsen` has count 0

### Requirement: Denied keys can be removed, never hashed
With `--drop-denied-keys` the tool SHALL remove every key listed in `DENIED_KEYS` of `check_recording_anonymized.py` from each line and from each `plan` entry, and SHALL NOT replace it by a hash or any derived value. Without the option such a key SHALL still cause rejection by the check.

#### Scenario: Device name field
- **GIVEN** a `session` line with an extra key `deviceName`
- **WHEN** it is anonymised without options
- **THEN** the tool exits with code 1 and names the key

#### Scenario: Device name removed on request
- **GIVEN** the same line
- **WHEN** it is anonymised with `--drop-denied-keys`
- **THEN** the output line has no `deviceName` key, the manifest lists `deviceName` with count 1 but not its value, and the check passes

### Requirement: Every anonymised file gets a manifest without identifying data
After a successful run the tool SHALL write `<OUT>.anonymisation.json` (or the path of `--manifest`) with the format id `indooro-anonymisation-manifest/1`, SHA-256 and line counts per type of input and output, schema, resolved origin, applied steps with counts and the checker result. The manifest SHALL NOT contain file names, paths, seed, pseudonym mappings, removed values or run timestamps. An existing manifest path SHALL cause exit code 2 before anything is written.

#### Scenario: Manifest content
- **GIVEN** a recording with a shop name, three stop titles and `scan` lines
- **WHEN** it is anonymised with `--scan-ids pseudonymise --seed 1`
- **THEN** the manifest lists the steps `free-text` and `scan-pseudonymise` with counts, and its text contains neither the shop name, nor a stop title, nor an original major or minor value

#### Scenario: Existing manifest
- **GIVEN** `<OUT>.anonymisation.json` already exists
- **WHEN** the tool is run
- **THEN** it exits with code 2 and neither `OUT` nor the manifest is changed

#### Scenario: Manifest write fails
- **GIVEN** the manifest path is in a read-only folder and `OUT` is writable
- **WHEN** the tool is run
- **THEN** it exits with code 2 and `OUT` does not exist afterwards

### Requirement: Failure leaves no partial result
If the check or the provenance guard rejects the anonymised lines, the tool SHALL write neither the output nor the manifest and SHALL exit with code 1; an unreadable input, equal input and output paths or an existing output SHALL exit with code 2.

#### Scenario: Remaining violation
- **GIVEN** a recording with an unknown key `foo` that is not in `DENIED_KEYS`
- **WHEN** it is anonymised with every option
- **THEN** the tool exits with code 1 with `file:line: reason` lines and no file is created
