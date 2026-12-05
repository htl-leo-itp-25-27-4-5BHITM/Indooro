## ADDED Requirements

### Requirement: Device offset table format
The system SHALL define the JSON format `indooro-device-rssi-offsets/1` with the keys `schema`, `origin`, `reference`, optional `notes` (at most 200 printable characters) and `entries`; each entry SHALL have `receiver`, `source` (`rssi` or `ranging`), `offsetDb`, `sigmaDb`, `standardErrorDb`, `pairs`, `beacons` and `cells`. `origin` SHALL be `measured`, `external` or `simulated`. The decoder SHALL reject a table with another `schema`, an unknown key, a missing or `unknown` origin, a `reference` or `receiver` outside `^[A-Za-z0-9,_-]{1,32}$`, a duplicate `(receiver, source)`, a non-finite number, `sigmaDb` or `standardErrorDb` below 0, `|offsetDb|` above 30, or a reference-receiver entry with a non-zero offset, and SHALL name the offending field in the error. Encoding SHALL be deterministic: entries sorted by `(receiver, source)`, sorted keys, `offsetDb`, `sigmaDb` and `standardErrorDb` rounded to 0.01.

#### Scenario: Round trip
- **GIVEN** a valid table with a reference entry (offset 0) and an entry `iPhone15,3` / `ranging` with offset -8.0
- **WHEN** it is encoded, decoded and encoded again
- **THEN** both encodings are byte-identical and the decoded table equals the original

#### Scenario: Invalid tables are rejected with the field name
- **GIVEN** tables with origin `unknown`, an offset of 31 dB, a duplicate `(receiver, source)`, a misspelled key `offsetdb`, and a reference entry with offset 1.0
- **WHEN** each is decoded
- **THEN** each fails and the error names `origin`, `offsetDb`, `entries`, `offsetdb` and `entries` respectively

### Requirement: Offset sign and rebasing
`offsetDb` of a receiver SHALL mean that the receiver reads `offsetDb` dB higher than the reference receiver for the same beacon, place and measurement source. The table SHALL provide `offset(receiver:source:)`, returning no value for an absent entry, and `rebased(to:)`, which SHALL return a table whose reference is the given receiver and whose offsets are `offset(r) - offset(newReference)`, and SHALL fail when the new reference has no entry for a source that other receivers have.

#### Scenario: Lookup of an absent receiver
- **GIVEN** a table without an entry for `iPhone99,9`
- **WHEN** the offset for `iPhone99,9` / `ranging` is requested
- **THEN** no value is returned

#### Scenario: Rebase to another reference
- **GIVEN** reference `A` with entries `B` = -8.0 and `C` = +4.0 for source `ranging`
- **WHEN** the table is rebased to `B`
- **THEN** the reference is `B` and the offsets are `A` = +8.0, `B` = 0.0 and `C` = +12.0

#### Scenario: Rebase without an entry for the new reference
- **GIVEN** a table with entries only for `B` and `C`, reference `A`
- **WHEN** it is rebased to `D`
- **THEN** it fails and no table is returned

### Requirement: Paired estimator
The estimator SHALL compute, for every receiver other than the reference and every measurement source, the offset from paired cell medians as follows: it SHALL assign each measurement with an integer RSSI in `[-110, -20]` the truth position at its time, which is the hold position when the time lies in a hold (consecutive truth records at the same position), otherwise the linear interpolation between two consecutive truth records at most 2.0 s apart, otherwise none (the measurement is skipped and counted); form keys `(source, beacon, floor(x), floor(y))`; pool the values of all recordings of a receiver per key and keep keys with at least 3 values, using their median; and, over the keys shared by both receivers, set `offsetDb` to the median of the differences, `sigmaDb` to `1.4826` times their median absolute deviation and `standardErrorDb` to `1.2533 * sigmaDb / sqrt(pairs)`. A receiver and source SHALL get an entry only with at least 30 shared keys, 3 distinct beacons and 8 distinct cells; otherwise the result SHALL list a rejection (`tooFewPairs`, `tooFewBeacons`, `tooFewCells`) and no entry. A computed `|offsetDb|` above 30 SHALL be rejected as `implausible`. The estimator SHALL NOT use a path loss model or a layout. The reference receiver SHALL get an entry with offset 0 and zero counts.

#### Scenario: Exact offset is recovered
- **GIVEN** a reference recording and a second receiver's recording over the same 10 cells and 4 beacons, 5 samples per key, where every value of the second receiver is the reference value minus 8 dB
- **WHEN** the estimator runs
- **THEN** the entry of the second receiver has `offsetDb` -8.0, `sigmaDb` 0.0, `pairs` 40, `beacons` 4, `cells` 10

#### Scenario: Outlying keys do not move the median
- **GIVEN** the previous input where 20 percent of the keys of the second receiver are raised by 25 dB
- **WHEN** the estimator runs
- **THEN** `offsetDb` is -8.0 and `sigmaDb` is 0.0

#### Scenario: Too little overlap
- **GIVEN** two receivers that share only 12 keys
- **WHEN** the estimator runs
- **THEN** the result has a rejection `tooFewPairs` for the second receiver and no entry for it

#### Scenario: Sources are not mixed
- **GIVEN** the reference measured with `ranging` only and the second receiver with `rssi` only over the same cells
- **WHEN** the estimator runs
- **THEN** no entry for the second receiver is produced

#### Scenario: Truth rule
- **GIVEN** measurements 5 s after the first of two truth records that are 10 s apart at different positions, and measurements inside a hold
- **WHEN** the estimator runs
- **THEN** the first measurements are skipped and counted, the second are used with the hold position

#### Scenario: Order independence
- **GIVEN** the same inputs with the recordings and the lines inside each recording in reversed order
- **WHEN** the estimator runs
- **THEN** the resulting table encodes to identical bytes

#### Scenario: Recovery over seeded noise
- **GIVEN** 20 seeded inputs with true offsets between -15 and +15 dB, Gaussian noise of 3 dB per sample, 200 or more shared keys
- **WHEN** the estimator runs on each
- **THEN** every estimated offset differs from the true one by at most 1.0 dB

### Requirement: Provenance is preserved and never upgraded
The estimator SHALL require that every input recording has the same origin and that it is `measured`, `external` or `simulated`; the resulting table SHALL carry that origin. It SHALL fail with `mixedOrigins` for differing origins and with `unknownOrigin` for any recording whose origin resolves to `unknown`, and SHALL offer no option to declare an origin. It SHALL fail with `noSession` for a recording without a session line or receiver, and with `referenceMissing` when no input has the reference receiver.

#### Scenario: Mixed origins
- **GIVEN** one `simulated` and one `external` recording
- **WHEN** the estimator runs
- **THEN** it fails with `mixedOrigins` and writes no table

#### Scenario: Legacy recording
- **GIVEN** a `indooro-recording/2` recording without an origin
- **WHEN** the estimator runs
- **THEN** it fails with `unknownOrigin`

#### Scenario: Simulated stays simulated
- **GIVEN** two `simulated` recordings
- **WHEN** the estimator runs
- **THEN** the table has origin `simulated`

### Requirement: Calibrating strategy wrapper
`DeviceCalibratedStrategy` SHALL conform to the strategy interface `PositionEstimating`, SHALL forward every member to the wrapped strategy, and SHALL replace `BeaconObservation.rssi` before forwarding by `Int((Double(rssi) - offset).rounded(.toNearestOrAwayFromZero))` clamped to `[-110, -20]`, where `offset` is the table offset of the receiver for the observation's source, or 0 when no entry exists. An `rssi` outside `[-110, -20]` SHALL be forwarded unchanged. `accuracy`, `proximity`, `txPower`, `source`, `beacon` and `t` SHALL NOT change. With offset 0 the observation SHALL be forwarded unchanged.

#### Scenario: Negative offset raises the value
- **GIVEN** an entry offset -8.0 for the receiver and source `rssi`, and an observation with `rssi` -80
- **WHEN** it is observed through the wrapper
- **THEN** the wrapped strategy receives `rssi` -72

#### Scenario: Fractional offset rounds
- **GIVEN** an entry offset +4.4 and an observation with `rssi` -70
- **WHEN** it is observed through the wrapper
- **THEN** the wrapped strategy receives `rssi` -74

#### Scenario: Invalid readings pass through
- **GIVEN** observations with `rssi` 0 and 127 and an entry offset -8.0
- **WHEN** they are observed through the wrapper
- **THEN** the wrapped strategy receives 0 and 127

#### Scenario: Upper clamp
- **GIVEN** an entry offset -8.0 and an observation with `rssi` -25
- **WHEN** it is observed through the wrapper
- **THEN** the wrapped strategy receives -20

#### Scenario: Source specific entry
- **GIVEN** an entry only for source `ranging` and an observation of source `rssi`
- **WHEN** it is observed through the wrapper
- **THEN** the value is forwarded unchanged

#### Scenario: Other members are forwarded
- **GIVEN** a probe strategy wrapped by the wrapper
- **WHEN** `estimate(at:)`, `calibrate(to:at:)`, `reconfigure(_:)`, `reset()` and a motion observation are called on the wrapper
- **THEN** the probe receives exactly these calls with unchanged arguments and the wrapper returns the probe's results

### Requirement: No behaviour change without a table
Without a table, with an empty entry list, or with a receiver that has no entry, positioning and replay results SHALL be identical to the results without the wrapper; the golden traces of the strategy interface change SHALL pass unchanged.

#### Scenario: Golden traces unchanged
- **GIVEN** the golden trace tests of `trilateration`
- **WHEN** they run in the same build that contains this change
- **THEN** they pass without a regenerated golden file

#### Scenario: Reversible shift in replay
- **GIVEN** an RSSI-only recording and a copy of it with every `rssi` value lowered by 8, a session receiver `R`, and a table with entry `R` / `rssi` -8.0
- **WHEN** the shifted copy is replayed with the table and the original without it
- **THEN** the tick outputs are identical within the replay tolerance policy, and the shifted copy replayed without the table differs from the original

### Requirement: Replay option and command line
`indooro-replay` SHALL accept `--device-offsets <file>`, SHALL validate the table, SHALL resolve the receiver as the session `receiver`, otherwise `deviceModel`, and SHALL wrap the replayed strategies in the calibrating wrapper; the output SHALL state the table `reference`, `origin` and the applied offset (or that none applied). A new executable `indooro-device-offsets` SHALL provide `fit --reference <receiver> --out <file> <recording>...`, `check <file>` and `rebase --to <receiver> --out <file> <file>`. `fit` SHALL exit 2 for invalid input (mixed or unknown origin, missing session, unreadable or unparsable file, invalid arguments), 3 when no entry could be produced, and 0 otherwise, and SHALL print per entry the offset, spread, standard error, pairs, beacons and cells, per rejection the receiver and reason, and the skipped sample counts. Output files SHALL be byte-identical for identical inputs.

#### Scenario: Fit writes a table
- **GIVEN** two `simulated` recording files with a known offset of -8 dB between the receivers
- **WHEN** `indooro-device-offsets fit` runs with the first receiver as reference
- **THEN** it exits 0, writes a table with origin `simulated` and an entry of about -8.0, and `check` accepts the file

#### Scenario: Legacy input
- **GIVEN** one `/2` recording
- **WHEN** `fit` runs
- **THEN** it exits 2 and the message contains `unknownOrigin`

#### Scenario: Replay shows the correction
- **GIVEN** a recording whose receiver has an entry of -8.0 in the table
- **WHEN** `indooro-replay --device-offsets table.json` runs
- **THEN** the output states reference, origin and applied offset -8.0, and without the flag it states that no table was used

### Requirement: Tables are labelled by origin and never presented as measurements
Documents, CLI output and fixtures SHALL label a table by its origin. A table with origin `simulated` or `external` SHALL NOT be described as a measurement, SHALL NOT be accepted by the app wiring, and the repository SHALL NOT contain a table with origin `measured` unless it was produced from recordings made by the team with real devices and the device task of the change is ticked by a human. The device document SHALL state that no measured offset exists at the time of writing.

#### Scenario: Fixture labels
- **GIVEN** the committed fixtures under `NavigationFixtures/device-offsets/`
- **WHEN** a test decodes every committed table
- **THEN** none has origin `measured` and the fixture README states origin `simulated` and the generator command

#### Scenario: App accepts measured tables only
- **GIVEN** the app loader function (`DeviceRSSIOffsetTable.acceptedForApp`, pure)
- **WHEN** it is given tables with origin `simulated`, `external` and `measured`
- **THEN** only the `measured` table is accepted
