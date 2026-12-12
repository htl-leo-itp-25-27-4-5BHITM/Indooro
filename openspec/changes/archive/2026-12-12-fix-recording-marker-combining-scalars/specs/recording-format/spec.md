## ADDED Requirements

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
