## MODIFIED Requirements

### Requirement: Recordings carry anonymous session metadata
A DEBUG recording SHALL start with exactly one `session` line of schema `indooro-recording/3` with `origin` `measured` that contains the app version, the hardware model identifier (not the device name or a device identifier) and the iOS version, and optionally a scenario (`S1` to `S4`), a role (`calibration`, `evaluation` or `exploration`) and the flag `shadowMode`. `truth` lines SHALL carry the marker selected in the settings as `marker` matching `^M[0-9]{1,3}$` and SHALL omit the field when none is selected; they MAY carry `kind` `marker`, and a `truth` line with a `marker` SHALL NOT carry another `kind`. The recorder SHALL write `sync` lines with a label matching `^sync-[0-9]{1,4}$`, numbered consecutively per recording. These lines SHALL contain no free text. Recordings written by earlier builds (`indooro-recording/2`, or without `session`, `sync` or `marker`) SHALL remain readable, and the replay SHALL keep positioning calculations independent of `session` and `sync` lines and SHALL report the resolved origin per `recording-format`. The format itself is specified by the capability `recording-format`.

#### Scenario: Recording with scenario, marker and sync mark
- **GIVEN** scenario S1, role evaluation and marker M3 selected in the DEBUG settings
- **WHEN** a recording is started, a long press sets a truth point and a sync mark is set
- **THEN** the first line is a `session` line with schema `indooro-recording/3`, origin `measured`, scenario `S1` and role `evaluation`, the `truth` line has `"marker":"M3"` and a `sync` line has label `sync-1`

#### Scenario: Old recording without session line
- **GIVEN** a recording from an earlier build without `session`, `sync` or `marker`, or with a `session` line of schema `indooro-recording/2`
- **WHEN** it is parsed and replayed
- **THEN** it decodes unchanged and yields the same replay metrics

#### Scenario: Anonymization check of the new lines
- **GIVEN** a `session` line with an additional free-text field or a `truth` line with marker `Punkt A`
- **WHEN** the anonymization checker runs
- **THEN** it reports a violation and a recording with only the specified fields and patterns passes

#### Scenario: Provenance does not change the replay
- **GIVEN** one recording with a `/2` session line and the same recording with a `/3` session line that declares origin `simulated`
- **WHEN** both are replayed with the same layout
- **THEN** the replay metrics and tick lists are identical
