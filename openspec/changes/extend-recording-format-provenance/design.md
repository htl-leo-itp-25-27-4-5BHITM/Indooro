## Context

Verified for this change (code read on `main`, PR #226 read from `origin/feat/messtag-debug-build` without depending on it):

| Item | Where | Fact |
|---|---|---|
| Swift decoder | `Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`: `NavigationRecordLine.parse(jsonl:)`, `SessionRecord`, `TruthRecord`, `RecordingMetadata` | `RecordingMetadata.schema = "indooro-recording/2"`. Lines with an unknown `type` are skipped; known types with broken fields throw. `session`, `sync` are ignored by the replay (`NavigationReplay.run`). `SessionRecord` fields: `t, schema, app, deviceModel, os, scenario?, role?`. `TruthRecord`: `t, x, y, marker?`. The `schema` string is not checked on read. |
| Swift writer | `indooroApp/Utilities/NavigationRecorder.swift` `makeSessionRecord` -> `RecordingMetadata.sessionRecord` | writes `/2` session first, DEBUG only. |
| Python checker | `scripts/field/check_recording_anonymized.py` | `SESSION_SCHEMA = "indooro-recording/2"` only (enum), per line type an allow-list `LINE_SPECS`, unknown key = violation, `DENIED_KEYS` (`devicename, device, name, model, identifierforvendor, idfv, udid, ip, host, hostname, user, username, email, uuid, machine`), patterns for app, deviceModel, os, marker, sync label. Free text allowed only in `layout.shopName`. |
| Lab importer | `tools/beacon-lab/src/data/import.ts` `parseJsonlFile`, `JSONL_TYPES` (9 types, no `shadow`), `session` branch reads `schema, app, deviceModel, os, scenario, role` (role only `calibration` or `evaluation`); a schema other than `/2` gives the warning `unknown-recording-schema` and is read as `/2`. `DataOrigin = "real" \| "synthetic"` (`src/core/types.ts:18`, `RunRole` line 133), `ORIGIN_LABEL: Record<DataOrigin, string>` in `src/ui/components/Badge.tsx:35`. |
| Python generators | `scripts/field/make_synthetic_recordings.py` (writes `/2` with `app` "Indooro 1.0 (rehearsal)"), `NavigationFixtures/synthetic/*.jsonl` (no session line), `tools/beacon-lab/samples/synthetic-indooro-recording.jsonl` (no session line) | origin only recognisable by name (`rehearsal-`, `synthetic-`). |
| Python readers of `session` | `scripts/field/evaluate_field_day.py:198` (`deviceModel`), `stub_swift.py`, `positioning_verdict.py` | read optional fields only; unaffected by new keys. |
| Further readers and mentions of `session`/`schema` (inventory, task 1.3) | `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md:25` and `POSITIONING_DECISION.md:19` (describe `/2`), `swift/indooro-EinkaeuferFinal/TESTING.md:117` (recorder `/2`), `tools/beacon-lab/src/ui/pages/workflow/importRun.ts:28` (comment: device from the session line), `scripts/field/{analyze_walk.py,walk_report.py,anonymize_recording.py}` and their tests, `Positioning/Compare/PositioningComparison{,Output,Result}.swift`, `Positioning/CLI/main.swift` | Docs describe the written `/2` format, which stays true until task 7.1; no doc edit needed now. Code readers are covered by tests (3.6, 4.3) or only tolerate extra keys. `anonymize_recording.py` copies the session line unchanged. |
| PR #226 (open, 28 files) | `NavigationReplay.swift`, `NavigationRecorder.swift`, `check_recording_anonymized.py`, `make_synthetic_recordings.py`, `RecordingMetadataTests.swift` | adds line type `shadow` (`legacy`, `engine` sides with `x?, y?, status, confidence?, t?`), role `exploration`, `session.shadowMode` (Bool?), all "additive to `/2`". Its OpenSpec delta only ADDS requirements; it does not modify "Recordings carry anonymous session metadata". |
| Other changes that consume this one | `add-simulation-lab-core` (writes `/3`, expects `recording/schema/indooro-recording-3.schema.json` and `recording/schema/samples`), `import-external-ble-datasets`, `extend-positioning-lab-for-benchmarks` | they say "schema wins" for exact field names. |

AD-5 defines the JSON Lines format, backward compatibility, provenance fields and conformance samples. Readers resolve any `/2` recording and any recording without an explicit origin to `unknown`, regardless of its filename or whether it has one. Only the app recorder’s explicit `origin: measured` session declaration is read as `measured`. All consumers propagate and display `unknown`, which is ineligible as measured evidence.

## Goals / Non-Goals

Goals:
- One normative definition of `/3` (schema, file rules, README) that Swift, TypeScript and Python readers are tested against with the same sample files.
- Every recording carries a provenance that a reader cannot lose or misread: simulated and external data are labelled end to end.
- No change of replay results; all existing recordings and fixtures stay valid and unchanged.

Non-Goals:
- No change of the line types, of the measurement semantics or of the replay. No new estimator input.
- No dataset converters, no simulator writer (EP-08, EP-10 write against this schema).
- No Lab benchmark views, origin badge redesign, comparison format (`indooro-position-comparison/2` belongs to EP-05/EP-09/EP-11).
- No server upload, no encryption or signing of recordings.
- No `/2` schema file; `/2` stays defined by the anonymization checker and the existing archived spec.

## Decisions

### D1 Base branch and optional shadow format
Record PR #226 state, branch from `eng/integration` and target it with the PR. Proceed against the base whether #226 merges or stays open. Shared paths with #226: `scripts/field/{check_recording_anonymized.py,make_synthetic_recordings.py,compare_positioning.py,evaluate_field_day.py,positioning_verdict.py,README.md}` and, under `swift/indooro-EinkaeuferFinal/`, `Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift`, `Packages/IndooroKit/Tests/IndooroNavigationTests/RecordingMetadataTests.swift`, and `indooroApp/Utilities/NavigationRecorder.swift`. Record these overlaps in the PR description.

The PR #226 format description defines optional `shadow` lines and the optional session values `role: exploration` and `shadowMode`. `shadow` carries a finite numeric `t` and `legacy` and `engine` objects. Each side requires `status` (one of `none`, `stopped`, `warmingUp`, `searching`, `lowConfidence`, `tracking`, `manual`) and may have finite numeric `x`, `y`, `confidence` and `t`. `shadowMode` is an optional boolean. The strict schema and checker validate known lines. Runtime readers skip unrecognized line types without error, and recognized shadow lines contribute no measurements.

### D2 Layout of the artefacts
- `recording/README.md`: normative description (line types, fields, file rules R1..R7, origin rules, version history).
- `recording/schema/indooro-recording-3.schema.json`: JSON Schema draft 2020-12 for one line, `$defs` per line type, `oneOf`-free dispatch by `if type const ... then $ref` so error messages name the line type; `additionalProperties: false` everywhere except where the spec allows otherwise.
- `recording/schema/samples/valid/*.jsonl`, `recording/schema/samples/invalid/*.jsonl`, `recording/schema/samples/expectations.json`, `recording/schema/origin-resolution.json`.
- `recording/conformance/run_conformance.py` (stdlib only; implements the schema keywords used: `type, enum, const, pattern, required, properties, additionalProperties, items, minItems, maxItems, minimum, maximum, maxLength, minLength, if/then, allOf, $ref` local) plus the file rules; `test_conformance.py`.
- Why `recording/` at the repo root: the format is shared by Swift, TypeScript and Python and sits with none of them (same reasoning as `spatial/`, AD-4). The sample location `recording/schema/samples` is what `add-simulation-lab-core` expects.

### D3 File rules (not expressible per line)
R1 the first non-empty line is `session`. R2 exactly one `session` line. R3 every line has numeric finite `t` and a known `type` (strict mode; readers skip unknown types). R4 `session.schema` equals `indooro-recording/3` for the `/3` runner. R5 origin-specific presence rules are in the schema (`if/then`). R6 `truth` with `marker` has `kind` `marker` or none. R7 `measurement.beacon` identifiers: when `session.beacons` is present, every `measurement.beacon` appears in it (rule violation reported as warning level "W7" in the Python runner, not an error, because a real recording may hear layout beacons that were not declared). `expectations.json` names the rule id of each invalid sample.

### D4 The `session` line of version 3 (field table, normative in the spec)
Required for all: `type`, `t`, `schema`, `origin`. `measured`: `app`, `deviceModel`, `os` required (patterns of `/2`), `source` forbidden, `receiver` optional and equal to `deviceModel`. `simulated`: `receiver`, `source` (kind simulator) required; `app`, `deviceModel`, `os` forbidden. `external`: `receiver`, `source` (kind dataset) required; `app`, `deviceModel`, `os` forbidden. Optional for all: `scenario` (S1 to S4), `role` (`calibration|evaluation|exploration`), `shadowMode`, `environment`, `beacons`.
Reasons: a simulated recording never claims a real device; the three origins have disjoint required sets, so an `if/then` per origin is enough and error messages are specific.
Naming: the keys `generator`, `datasetId`, `scenarioId`, `parameterHash`, `converter` avoid `name`, `model`, `device` because the anonymization checker denies them (a `source.name` would fail the check). The simulator design text of EP-08 uses `name`; this schema wins and the writer adapts (stated in the hand-over).

### D5 Origin resolution
Readers resolve any `/2` recording and any recording without an explicit origin to `unknown`, regardless of its filename or whether it has one. Only the app recorder’s explicit `origin: measured` session declaration is read as `measured`. All consumers propagate and display `unknown`, which is ineligible as measured evidence. `unknown` is a reader value and is excluded from the strict `/3` writer schema. An unrecognized declared value is an invalid field, and a missing `/3` origin fails strict validation even though tolerant readers resolve it to `unknown`. Swift `RecordingOrigin.resolve(session:fileName:)`, TypeScript `resolveRecordingOrigin` and Python `resolve_origin` use the shared table, including renamed and nameless inputs.

### D6 Swift model
`SessionRecord` gets optional `origin: RecordingOrigin?`, `receiver: String?`, `environment: RecordingEnvironment?`, `source: RecordingSource?`, `beacons: [DeclaredBeacon]?` and keeps all `/2` fields; `app`, `deviceModel`, `os` become optional in the type (they are absent for non-measured origins); `RecordingMetadata.sessionRecord(...)` keeps its signature and writes `schema = "/3"`, `origin = .measured`. `RecordingSource` is an enum with associated values `simulator(generator, version, seed, scenarioId, parameterHash)` and `dataset(...)`, decoded from `kind`. `TruthRecord` gets `kind: TruthKind?` (`marker`, `continuous`). `RecordingOrigin` has the reader case `unknown` and rejects unrecognized declared values. `NavigationReplay.run` leaves positioning math independent of provenance. Replay output carries the resolved origin. The field readers and reports in task 3.6 preserve the resolved value, including when a legacy name resembles a field run. Because `app`/`deviceModel`/`os` change from non-optional to optional, call sites (`NavigationRecorder`, `RecordingMetadataTests`, `Positioning/CLI`, `PositioningComparison.swift` messages that print "indooro-recording/2") are updated; the Swift compiler lists them all.

### D7 Writer switch
The app recorder switches to `/3` last (tasks section 7, separate PR from and into `eng/integration`), after the Python checker, Lab and Swift parser accept `/3` and the field tools (`evaluate_field_day.py`, `compare_positioning.py`, `walk_report.py`, `analyze_walk.py`) are verified on `/3` samples. Reverting `RecordingMetadata.schema` to `/2` and setting `origin = nil` restores the old output.

### D8 Anonymization with provenance
The checker keeps strict allow-lists. `session` becomes schema dependent: for `/2` retain existing fields and accept the optional shadow metadata in D1; for `/3` the field set of D4 with the same patterns, `origin` enum, `receiver` pattern, `environment` and `beacons` validators, `source` validators per kind. `source.citation` is the single bounded free text: 1 to 400 printable characters, rejected if it contains an e-mail address, a UUID-shaped token or `user:pass@`. Violations use the existing message style and `file:line:` format; exit codes unchanged. `anonymize_recording.py` copies `/3` session lines unchanged (it only removes `shopName` and renames stop titles).

### D9 Lab
Types: `DataOrigin = "real" | "synthetic" | "simulated" | "external" | "unknown"`, `RunRole` adds `exploration`. Existing stored runs keep `real` and `synthetic`; IndexedDB needs no migration. The importer maps `measured -> real`, `simulated -> simulated`, `external -> external` and `unknown -> unknown`. `ORIGIN_LABEL` gets `simulated: "SIMULIERT"`, `external: "EXTERN"` and `unknown: "UNBEKANNT"` (German UI strings) and `Badge` variants map them to the existing `synthetic` style so that the badge never reads `ECHTDATEN`; Keep the value in saved runs, exports and reports. Legacy stored labels alone are insufficient evidence of an explicit measured declaration. `shadow` lines: counted, one info issue `shadow-lines`, not imported. Anything beyond that (showing shadow epochs, benchmark views) is EP-11.

### D10 Conformance samples
Samples are small (each under 60 lines), hand-written, plus one longer file derived from `NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl` (first 200 lines, as `tools/beacon-lab/samples/synthetic-indooro-recording.jsonl`, with a `/3` session line prepended: copy bytes, do not regenerate). The `expectations.json` entry per sample: `{"valid": true, "summary": {"schema": "...", "origin": "...", "lines": {"measurement": 2, ...}, "markers": 1, "continuousTruth": 0}}` or `{"valid": false, "rule": "R2", "line": 5, "readers": {"swift": "accepts"|"throws", "lab": "accepts"|"<issue code>"}}`. The reader behaviour column is characterised from the real implementations during implementation and reviewed against the spec (an unrecognized declared value is reported and a missing origin resolves to `unknown` in tolerant readers).

## Risks / Trade-offs

- D1 makes the shadow extensions optional and lists the shared paths for a later merge of #226.
- A field day could use a build that writes `/3` while the evaluation scripts on a laptop are old: the order of tasks puts every reader first; the recorder switch is a separate PR (7.x) that merges only after the scripts are verified on `/3` samples. `(Mensch: Team)` confirms the date of the switch, not on a field day itself.
- Making `app`, `deviceModel`, `os` optional in Swift weakens a type: code that prints them uses `?? "-"`. Accepted; origin `measured` guarantees them in the schema.
- Three validators can drift: the shared samples with expectations and the "every rule has an invalid sample" test are the guard; Swift and Lab check structure and behaviour, not every pattern (the Python runner owns pattern validation). Stated in `recording/README.md`.
- `receiver` for `measured` duplicates `deviceModel`; allowed but not required, to avoid two sources of truth.
- A hand-written JSON Schema subset runner could mis-implement a keyword; the runner has unit tests per keyword and the schema uses only listed keywords. Alternative `jsonschema` package rejected (no dependency in `scripts/field`, which is stdlib only).
- Lab `real`/`synthetic` names stay (no rename of stored values); `measured` and `real` mean the same and the mapping is documented.

## Migration Plan

1. From `eng/integration`: schema, samples, README, Python runner and checker accept `/3` (no behaviour change for `/2`).
2. Swift decoder and Lab importer read `/3`; conformance tests green on macOS (and on Linux once EP-01 is merged).
3. Field scripts verified on `/3` samples; generators (`make_synthetic_recordings.py`) switch to `/3` simulated.
4. Recorder switch to `/3` (separate PR, device run).
5. Stale documents corrected.
Rollback per step: revert the PR; `/2` files are never rewritten, so no data migration exists. Existing `/3` files written by step 4 stay readable by steps 1 to 3 code.

## Test Strategy

- Cloud (Linux): `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'` (keyword unit tests, all samples, origin table, every rule has an invalid sample); `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` (checker with `/3`, generator, existing tests unchanged); in `tools/beacon-lab`: `npm ci && npx vitest run src/data` and `npm run typecheck` (exact script names in 0.x); Swift: `swift test --filter RecordingConformanceTests` on Linux only after EP-01, else macOS.
- Local macOS/Xcode: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (baseline test count unchanged plus new tests, 0 failures), root package `swift test`, `xcodebuild` build of the app scheme (recorder change).
- Device: one 2-minute DEBUG recording on an iPhone; the exported file starts with a `/3` session line `origin: measured`, passes `check_recording_anonymized.py`, imports in the Lab as `real`, and `analyze_walk.sh` runs on it.
- Regression guard: the replay of every file in `NavigationFixtures/` and the Lab samples gives byte-identical metrics before and after (task 1.2 records them, 9.2 compares).
- Human: team confirms switching the recorder (D7) and the licence strings used in samples.

## Definition of Done

- Schema, README, samples (at least 8 valid, 12 invalid), origin table, three runners and CI workflow merged; local commands in tasks 8–9 pass.
- Python checker, Swift parser and Lab importer accept `/2` and `/3` as specified; `/2` samples unchanged in result.
- iOS recorder writes `/3` `measured` (after the device check); `make_synthetic_recordings.py` writes `/3` `simulated`.
- Replay baselines unchanged; `npx -y @fission-ai/openspec@1.3.1 validate extend-recording-format-provenance --strict` passes.
- Stale `IOS_INTEGRATION_SPEC.md` and `IMPORT_FORMATS.md` corrected; hand-over note lists the field names for EP-08 and EP-10.

## Open Questions

1. `source.kind` for `measured` is not allowed (D4). If the team wants to record the measurement campaign (for example "Messtag 2026-12-03"), a bounded `campaignId` identifier could be added later; not needed now.
2. Whether `external` datasets that are themselves recorded by the project partner (not third party) deserve origin `measured` with a different `receiver`: out of scope, current rule is "external = not recorded by an Indooro tool".
3. BLOCKER for the lead, not for this change: EP-08 text uses `source.name`; the checker denies the key `name`. This schema uses `source.generator`. EP-08 and EP-10 must adapt (their tasks already say the schema wins).
4. Whether Lab `real` should be renamed `measured`: left as is (no data migration, TEAM if wanted).
