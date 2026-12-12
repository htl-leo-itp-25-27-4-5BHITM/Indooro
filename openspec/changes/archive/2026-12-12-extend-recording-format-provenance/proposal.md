## Why

The recording format `indooro-recording/2` is the hub between the app, the field tools, the Positioning Lab and, from now on, the simulator and external datasets (AD-5). Today it cannot say where its data came from, and it has no schema file (audit `docs/engineering/audit/02-positioning-lab-and-field-tools.md` sections 3.4, 3.5 and 7, `FACTS.md`):

- Provenance is only guessed. The Lab knows `DataOrigin = "real" | "synthetic"` (`tools/beacon-lab/src/core/types.ts:18`) and decides it from a column or a layout name. Swift, the Python checker and the field tools have no notion of origin at all. Synthetic fixtures are recognised only by file name (`synthetic-*`, `rehearsal-*`).
- Simulated recordings (EP-08) and external datasets (EP-10) have no place for generator, seed, parameter hash, dataset citation or licence. Without these fields a simulated number can be mistaken for a measured one (AD-1, AD-6: every report must carry its origin).
- Three independent parsers exist and nothing keeps them in step: Swift `NavigationRecordLine.parse` (`NavigationReplay.swift`), TypeScript `tools/beacon-lab/src/data/import.ts` (`parseJsonlFile`), Python `scripts/field/check_recording_anonymized.py` (allow-list `LINE_SPECS`, `SESSION_SCHEMA = "indooro-recording/2"`). The Python checker rejects every session line that is not `/2`; the Lab only warns "Unbekannte Aufnahme-Version".
- Ground truth exists only as discrete markers (`truth.marker`, `^M[0-9]{1,3}$`). A simulator and some datasets produce continuous truth (one position per second); nothing tells a reader the difference.
- The open PR #226 (field-day debug build) adds the line type `shadow`, the role `exploration` and `session.shadowMode` to `/2`; the Lab does not know them.

## What Changes

- New format version `indooro-recording/3`: same JSON Lines structure; the `session` line gains `origin` (`measured` | `external` | `simulated`), `receiver`, `environment`, `source` (simulator: generator, version, seed, scenario id, parameter hash; dataset: id, DOI, licence, citation, URL, archive hash, converter) and optional `beacons[]` (declared id, x, y, measuredPower, txPower, intervalMs); `truth` gains optional `kind` (`marker` | `continuous`).
- JSON Schema `recording/schema/indooro-recording-3.schema.json` for one line, file-level rules (session first, exactly one) in `recording/README.md`, and conformance samples `recording/schema/samples/{valid,invalid}/*.jsonl` with `expectations.json` and an origin-resolution table.
- Readers resolve any `/2` recording and any recording without an explicit origin to `unknown`, regardless of its filename or whether it has one. Only the app recorder’s explicit `origin: measured` session declaration is read as `measured`. All consumers propagate and display `unknown`, which is ineligible as measured evidence.
- Conformance runners in all three languages: Python (stdlib schema runner and the anonymization checker), Swift (`IndooroNavigationTests`, parser plus origin resolution), TypeScript (Lab importer, vitest). New CI workflow `recording-format.yaml`.
- Swift: `SessionRecord` gains the new optional fields, `TruthRecord.kind`, `RecordingOrigin`; the iOS recorder writes `/3` with `origin: measured` after all readers accept it.
- Lab: `DataOrigin` gains `external`, `simulated` and `unknown`, `RunRole` gains `exploration`, the importer reads `/3` session fields and recognises the `shadow` line (no import as measurements). Full origin badges and the benchmark views belong to EP-11.
- Python tools: `check_recording_anonymized.py` accepts `/3` with origin-specific rules; `make_synthetic_recordings.py` writes `/3` with `origin: simulated`.
- Docs: `recording/README.md` (normative format description), corrected `tools/beacon-lab/docs/IOS_INTEGRATION_SPEC.md` (stale), `tools/beacon-lab/docs/IMPORT_FORMATS.md`, `scripts/field/README.md`.

## Capabilities

### New Capabilities

- `recording-format`: version 3 of the recording format, provenance fields, schema, origin resolution, conformance samples and runners, reader compatibility.

### Modified Capabilities

- `mobile-positioning-navigation`: "Recordings carry anonymous session metadata" (writes `/3`, new session fields, role `exploration`, `truth.kind`).

## Impact

- New: `recording/README.md`, `recording/schema/indooro-recording-3.schema.json`, `recording/schema/origin-resolution.json`, `recording/schema/samples/**`, `recording/conformance/{run_conformance.py,test_conformance.py}`, `.github/workflows/recording-format.yaml`, Swift test `RecordingConformanceTests.swift`, Lab test `recordingConformance.test.ts`.
- Changed: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`, `indooroApp/Utilities/NavigationRecorder.swift`, `tools/beacon-lab/src/core/types.ts`, `src/data/import.ts`, `src/ui/components/Badge.tsx` (labels only), `scripts/field/check_recording_anonymized.py`, `scripts/field/make_synthetic_recordings.py`, `scripts/field/evaluate_field_day.py` (read origin), docs listed above.
- Behaviour: replay results and metrics are unchanged for every existing recording (session metadata never influences the replay). Existing fixtures and baselines in `NavigationFixtures/` stay `/2` and are not touched.
- PR #226 is open and conflicting. Record its state and implement from `eng/integration` using base-branch code. The PR #226 format description defines optional `shadow` lines and the optional session values `role: exploration` and `shadowMode`. Runtime readers skip unknown line types without an error. Shared paths with #226: `scripts/field/{check_recording_anonymized.py,make_synthetic_recordings.py,compare_positioning.py,evaluate_field_day.py,positioning_verdict.py,README.md}` and, under `swift/indooro-EinkaeuferFinal/`, `Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`, `Packages/IndooroKit/Tests/IndooroNavigationTests/RecordingMetadataTests.swift`, and `indooroApp/Utilities/NavigationRecorder.swift`.
- Coordination: `port-navigation-core-to-linux` (EP-01) edits the same Swift files (imports only) and `Package.swift`; coordinate shared files on `eng/integration`. EP-11 (`extend-positioning-lab-for-benchmarks`) edits `src/core/types.ts`, `src/ui/router.ts` and `src/data/positionComparison.ts` under `tools/beacon-lab/`; merge this change first. EP-08 and EP-10 write recordings against the schema delivered here.
- Required by: EP-08 `add-simulation-lab-core`, EP-09, EP-10 `import-external-ble-datasets`, EP-11.
- Cloud class 2 (Python, TypeScript and the Swift decoder tests run on Linux once EP-01 is merged; the recorder change and the Xcode run are local, a short device run proves that the app writes `/3`).
- Team coordination (TEAM): the decision to switch the app recorder to `/3`; field tools used on the field day must read `/3` first (task order enforces this).
