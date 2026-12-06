# Recording format `indooro-recording`

Normative description of the JSON Lines recording format shared by the iOS app, the field tools, the Positioning Lab,
the simulator and the dataset converters. Capability spec: `openspec/specs/recording-format` (after archiving; until then
`openspec/changes/extend-recording-format-provenance/specs/recording-format/spec.md`). Where this file and the JSON
Schema differ on a field name, the schema wins.

## Purpose

A recording is one file of one run: radio measurements, optional reference positions and optional app events. Version 3
adds **provenance**: every file says where its data came from (`origin`) so that a simulated or external number can never
be mistaken for a measurement. Positioning calculations never read provenance: replay results are identical for `/2` and
`/3` versions of the same recording.

## Line types

UTF-8, one JSON object per line, empty lines ignored. Every line has `type` and a finite numeric `t` (seconds).
Strict validators reject unknown types and unknown keys; runtime readers (Swift, Lab) skip unknown line types.

| `type` | Fields (required in bold) | Notes |
|---|---|---|
| `session` | **`t`, `schema`**, `origin`, `app`, `deviceModel`, `os`, `receiver`, `scenario` S1-S4, `role`, `shadowMode`, `environment`, `beacons`, `source` | header, see below |
| `layout` | **`t`, `revision`**, `layoutId`, `shopName` | `shopName` is free text, removed by `anonymize_recording.py` |
| `measurement` | **`t`, `source` (`rssi`/`ranging`), `beacon`, `rssi`** (int), `accuracy`, `proximity` (`immediate`/`near`/`far`/`unknown`), `txPower` | |
| `truth` | **`t`, `x`, `y`**, `marker` (`^M[0-9]{1,3}$`), `kind` (`marker`/`continuous`) | see Truth |
| `event` | **`t`, `kind`**, `plan[]` (`id`, `title`, `x`, `y`), `x`, `y`, `optimize` | |
| `step` | **`t`, `steps`, `source` (`pedometer`)**, `distance` | |
| `heading` | **`t`, `degrees`, `accuracy`, `source` (`compass`)** | |
| `scan` | **`t`, `major`, `minor`, `rssi`** | foreign iBeacon, no UUID |
| `sync` | **`t`, `label`** (`^sync-[0-9]{1,4}$`) | numbered per recording |
| `shadow` | **`t`, `legacy`, `engine`** | comparison of old and new pipeline; each side `status` (`none`, `stopped`, `warmingUp`, `searching`, `lowConfidence`, `tracking`, `manual`) and optional `x`, `y`, `confidence`, `t`. Contributes no measurements. Valid in `/2` and `/3` |

## Session line

Required for every version: `type`, `t`, `schema` (`indooro-recording/2` or `/3`). A `/2` session additionally requires
`app`, `deviceModel`, `os` and allows `scenario`, `role` (`calibration`, `evaluation`, `exploration`) and `shadowMode`; it
has none of the `/3` keys. A `/3` session requires `origin` and, by origin:

| | `measured` | `simulated` | `external` |
|---|---|---|---|
| `app`, `deviceModel`, `os` | required (patterns of `/2`) | forbidden | forbidden |
| `receiver` | optional, equal to `deviceModel` | required (receiver profile id) | required (receiver named by the dataset) |
| `source` | forbidden | required, `kind` `simulator` | required, `kind` `dataset` |

- `source` (simulator): `generator`, `version` (at most 32 characters), `seed` (integer >= 0), `scenarioId`, `parameterHash` (SHA-256, 64 lowercase hex).
- `source` (dataset): `datasetId`, `licence` (at most 32 characters, e.g. `CC-BY-4.0`), `citation` (1 to 400 printable characters, no `@`, no UUID-shaped token), `converter` (identifier with version); optional `doi` (`^10\.[0-9]{4,9}/[!-~]+$`), `url` (`https://`, at most 200 characters, no credentials), `archiveSha256`.
- `environment` (optional): `layoutId`, `beaconCount` (0 to 1000), `ceilingHeightM` (0 < h <= 30); no other key.
- `beacons` (optional, at most 256): `id`, `x`, `y` required; `measuredPower` (-100..-30), `txPower` (-40..20), `intervalMs` (20..10000). Declared by the writer, never read by replay or estimators.
- Denied key names everywhere: `name`, `model`, `device`, `host`, `user`, `uuid` (and the other keys of the anonymization checker). Field names for writers: `source.generator`, `datasetId`, `scenarioId`, `parameterHash`, `converter`; `name` is denied.

## Truth

`kind` `marker` (default when absent) is a discrete reference position, optionally with `marker`. `kind` `continuous` is
a position per time step of a simulator or dataset; it carries `t`, `x`, `y` only. A `truth` with `marker` must not be
`continuous`. Marker-only readers ignore continuous lines and never count them as markers.

## File rules

| Id | Rule | Where checked |
|---|---|---|
| R1 | the first non-empty line is the `session` line (`/3`) | runner, checker |
| R2 | exactly one `session` line (`/3`) | runner, checker |
| R3 | every line has a known `type` and a finite numeric `t`; known keys only | schema, checker |
| R4 | `session.schema` is `indooro-recording/2` or `/3` | schema, checker |
| R5 | origin and provenance rules of the table above (rule ids `origin-required`, `origin-enum`, `measured-*`, `simulated-*`, `external-*`, `licence-required`, `source-keys`, `parameter-hash`, `doi-pattern`, `citation-content`, `environment-keys`, `beacon-item`, `session-keys`, `v2-session-keys`, `receiver-matches-device`, `marker-grammar`, `sync-label-grammar`) | schema, checker |
| R6 | a `truth` with `marker` has `kind` `marker` or none | schema, checker |
| R7 | warning only: every `measurement.beacon` appears in `session.beacons` when declared | runner |

R1 and R2 apply to `/3`; `/2` files may omit the session line.

## Origin resolution

Readers (Swift, TypeScript, Python) resolve the origin of any recording like this, and pass `origin-resolution.json`:

1. `/2` session, no session line, or a session without `origin`: **`unknown`** (reader-only value, never written).
2. A session that is not `/2` with `origin` `measured`, `external` or `simulated`: that value (an unrecognized schema version is read like `/3`).
3. Any other declared value (including the literal `unknown`): an **error**; nothing is guessed. Strict validation rejects it.

The file name never influences the origin. `unknown` is propagated and shown in every report and is **never measured
evidence**; only an explicit `origin: measured` written by the app recorder counts as a measurement. In the Lab,
`measured` maps to `real`, and an Indooro recording stored as `real` without `measured` in its session is not evidence.

## Anonymity

Every recording passes `scripts/field/check_recording_anonymized.py`: no device name or identifier, person, host or
free text, no UUID except the project UUID and layout identifiers, allow-listed keys only. The single bounded free text
is `source.citation`. Anonymizing keeps `origin` and `source` unchanged.

## Version history

| Version | Status |
|---|---|
| `/1` | n/a |
| `/2` | field tests 2026-11: session line (app, device model, OS, scenario, role), `truth.marker`, `sync`; optional `shadow`, role `exploration`, `shadowMode` |
| `/3` | this change: `origin`, `receiver`, `environment`, `beacons`, `source`, `truth.kind`. The iOS recorder still writes `/2` until the recorder switch (task 7.1, macOS) |

## Conformance

Samples: `recording/schema/samples/valid/*.jsonl` and `invalid/*.jsonl`, with `expectations.json` (valid, summary, rule and
line, reader behaviour) and `recording/schema/origin-resolution.json`. Schema: `recording/schema/indooro-recording-3.schema.json`
(draft 2020-12 subset; `x-rule` names the rule of a violation). Commands from the repository root:

```bash
python3 -I recording/conformance/run_conformance.py --check
python3 -I -m unittest discover -s recording/conformance -p 'test_*.py' -v
python3 -I -m unittest discover -s scripts/field -p 'test_*.py'
(cd tools/beacon-lab && npm ci --no-audit --no-fund && npx vitest run src/data)
for f in recording/schema/samples/valid/*.jsonl; do python3 -I scripts/field/check_recording_anonymized.py "$f" || exit 1; done
(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter "RecordingProvenanceTests|RecordingConformanceTests")
```

Label grammar (`marker-grammar`, `sync-label-grammar`) is judged on Unicode scalars, never on grapheme clusters: a digit followed by a
combining scalar (U+0301, U+20E3, U+200D) is invalid in every parser.

Ownership: the Python runner and checker own patterns and the anonymity rules; the Swift and Lab readers check
structure and behaviour only (what they accept, reject or skip), as listed in `expectations.json` under `readers`.
The `readers.swift` column is characterised from the real decoder and checked by `RecordingConformanceTests` (it runs on
Linux and macOS). The Swift reader does not model `shadow` lines: it skips them like any unrecognised line type, so a
malformed `shadow` line is accepted there (`v3-shadow-bad-status`), while a malformed `session`, `beacons[]` item or
`source` throws.
