## Why

The recording format fixes the label grammar: `truth.marker` matches `^M[0-9]{1,3}$` and `sync.label` matches `^sync-[0-9]{1,4}$` (`recording/schema/indooro-recording-3.schema.json`, `recording/README.md`, requirement "Recordings carry anonymous session metadata" of `mobile-positioning-navigation`). The parsers do not treat the same input alike. Source: "Found, not fixed" item 2 of PR #436 (EP-69, `add-swift-core-property-and-fuzz-tests`, property `P4`, `known` entry `P4.combining` in `property-regressions.json`).

Reproduced 2026-12-06 with the input `M5` + U+0301 (also `M1` + U+20E3, `M12` + U+0301, `sync-5` + U+0301; not after digit 9):

| Parser | Result today | Verdict |
|---|---|---|
| Swift `RecordingMetadata.isValidMarker` / `isValidSyncLabel` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift:354-375`) | returns `true` (docker `swift:6.2-noble`, scratch program with the same code) | defect: `isDigits` compares `Character`s (`$0 >= "0" && $0 <= "9"`, collation order); `5` + combining scalar is one grapheme that sorts between "0" and "9", and `count` counts graphemes |
| Python runner `recording/conformance/run_conformance.py` | violation `marker: does not match pattern ^M[0-9]{1,3}$` (and the sync label pattern) | correct (`[0-9]` is ASCII only) |
| Anonymization checker `scripts/field/check_recording_anonymized.py` (`MARKER_RE`, `SYNC_LABEL_RE`, `fullmatch`) | violation "entspricht nicht dem erlaubten Muster" | correct |
| Lab importer `tools/beacon-lab/src/data/import.ts:837` | `/^M[0-9]{1,3}$/` is false: warning `invalid-marker`, position kept, label dropped; `sync` lines are only counted | correct |

No shared sample covers the case, so nothing detects a parser that drifts. The checker and the runner already must agree on every sample (`scripts/field/test_recording_schema_agreement.py`), so the new samples bind the checker too. Impact today is small: the helpers are not called by the decoder (`NavigationRecordLine.parse` stores `marker` and `label` as plain strings) and the recorder only produces labels through `markerLabel(_:)` / `syncLabel(_:)` from `Int`. The helpers are public validation API of the format and the property tests of EP-69 pin the defect as `known`, so it should be closed.

## What Changes

- `RecordingMetadata.isDigits`, `isValidMarker`, `isValidSyncLabel` compare Unicode scalars: prefix, digit range 0x30...0x39 and the length limit all on `unicodeScalars`. Signatures and every other behaviour unchanged.
- Schema: add `x-rule` ids `marker-grammar` (on `truth.marker`) and `sync-label-grammar` (on `sync.label`) so a violation has a stable rule name (annotation only, pattern unchanged). `recording/README.md` lists both under R5.
- Two shared invalid samples `invalid/v3-truth-marker-combining-scalar` and `invalid/v3-sync-label-combining-scalar` (escape `\u0301` in the JSON, so no editor normalises it) with `expectations.json` entries (readers: Swift accepts, Lab accepts, as for other grammar-only violations).
- Tests that make the three parsers check the case: Python runner (via the samples plus an explicit unit test), Swift (`RecordingConformanceTests` feeds the labels of the new samples to the helpers; `RecordingMetadataTests` gets the combining cases), Lab (`recordingConformance.test.ts` asserts the `invalid-marker` warning and the dropped label).
- If EP-69 is merged when this is implemented: flip the known-defect characterisation of PR #436 in the same commit, as that PR demands: `p4Combining` expects rejection, `testKnownDefectDigitWithCombiningScalarIsAcceptedAsMarker` asserts false (renamed), the `P4.combining` entry gets `status: fixed`. If EP-69 is not merged yet, the EP-69 merger must apply the same flip when it rebases, and the PR description and a comment on #436 say so.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `recording-format` (introduced by EP-03 `extend-recording-format-provenance`, not yet archived; this change ADDS one requirement and merges after it is archived or independently, as for EP-101): label grammar checked on Unicode scalars by every parser.

## Impact

- Files: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift` (3 functions), `.../Tests/IndooroNavigationTests/RecordingMetadataTests.swift`, `RecordingConformanceTests.swift`, `recording/schema/indooro-recording-3.schema.json` (two annotations), `recording/schema/samples/invalid/` (2 files), `recording/schema/samples/expectations.json`, `recording/README.md`, `recording/conformance/test_conformance.py`, `scripts/field/test_check_recording_anonymized.py` (one explicit case; the agreement tests pick the samples up by themselves), `tools/beacon-lab/src/data/recordingConformance.test.ts`. On EP-69 merge also `RecordingMetadataPropertyTests.swift` and `Resources/property-regressions.json`.
- Lane `recording` (touches Swift `NavigationReplay.swift` lines 354-375 and two Swift test files: it may run next to a swift-lane change that touches none of them, see lane_notes and task 0.1). No API, no migration, no dependency, no format change and no version note (`indooro-recording/3` is unchanged: the two patterns are untouched, `x-rule` is an annotation keyword that the runner ignores for validation and that already appears 45 times in the schema; Swift now agrees with the schema). Cloud class 1 (`swift:6.2-noble` runs the Swift tests).
- Depends on EP-03 (merged). Soft EP-69 (regression entry and known-defect test, still in review).
- Not in this change: other `Character`-based filters in `NavigationReplay.swift` (`appString`, `deviceModelString` use `Set<Character>` filters; a combining scalar makes the grapheme not match, so they only over-strip, which is safe); making the decoder call the helpers (the reader stays structure-only, README ownership rule); Lab validation of `sync.label` (not evaluated there); Unicode normalisation of any field.
