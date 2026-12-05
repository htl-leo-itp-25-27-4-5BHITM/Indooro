## Context

Verified state (code read in this worktree):

- `scripts/field/anonymize_recording.py`: `anonymize_line(line)` removes `layout.shopName`, renames `event.plan[].title` to `stop-<id>`, rewrites every valid JSON object line with `json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)`, keeps invalid lines as they are (so that the check reports them). `main(argv)` takes `IN OUT`, refuses equal paths and existing targets, writes with mode `"x"` only after `check_lines` found no violation. Exit 0/1/2. Public helper `anonymize_lines(lines)` is also used by `import_recordings.py`.
- `scripts/field/check_recording_anonymized.py`: allow-list `LINE_SPECS` for nine line types, `DENIED_KEYS`, `SESSION_DEVICE_MODEL_RE = (iPhone|iPad|iPod|arm64|x86_64)[0-9,_A-Za-z]*`, `SESSION_OS_RE = iOS [0-9.]{1,16}`, `_v_number` (finite, not bool) for `t`, `scan` = `t, major, minor, rssi` (integers).
- Time use: recorder writes epoch seconds. Python consumers use `min(t)` or differences; the Swift decoder only stores `t` (`NavigationReplay.swift` records with `t: TimeInterval`; the replay orders by `t`). No consumer compares `t` with a wall clock. Verify again in task 0.3 before the step is enabled.
- EP-03 (`extend-recording-format-provenance`, in progress) adds `/3` with `origin`, `receiver`, `environment`, `source`, `beacons`, `truth.kind` and makes the checker schema dependent. Its D8: `anonymize_recording.py` copies `/3` session lines unchanged.
- `field-tools.yaml` runs `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` on every change below `scripts/field/**`.

## Goals / Non-Goals

Goals: close the four verified gaps (visit time, foreign beacon identities, session detail level, repair of denied keys); keep provenance intact and prove it in code; leave a record of what was done without leaking anything; keep the default behaviour byte-identical.

Non-Goals: new checker rules (EP-03 owns the allow-list), a recording validator (EP-64), changing `import_recordings.py` options, legal decisions, de-identification of walking paths (truth positions are positions in a store layout, not persons; whether a path can identify a person is a question for the team, see open questions).

## Decisions

### D1 Opt-in steps, default unchanged
Every new step is a switch that defaults to off. `python -I scripts/field/anonymize_recording.py IN OUT` produces exactly today's bytes (golden test over `scripts/field/fixtures/synthetic`). Reason: `import_recordings.py`, `analyze_walk.py`, `compare_positioning.py` and `evaluate_field_day.py` call the anonymiser and committed fixtures must not change. Alternative: change the defaults. Rejected: the time shift would silently change which day a report shows, and per-device calibration (EP-35) needs the model.

### D2 Steps are pure functions in a new module
`anonymise_steps.py` holds `StepResult(lines, counts)`-style pure functions on already parsed objects (`List[dict]` or raw lines for invalid ones). The CLI parses once, applies the selected steps in a fixed order, serialises once. Fixed order: (1) `drop_denied_keys`, (2) existing free-text step, (3) scan step, (4) session coarsening, (5) time shift. Reason: one place to test each step, small diff in `anonymize_recording.py` (conflict surface with EP-64), no file access in the logic. Lines that are not JSON objects stay untouched; the check then rejects the file as today.

### D3 Time: shift to zero, keep spacing
`--time relative` subtracts the smallest numeric top-level `t` of the file from every numeric `t` and rounds the result to 6 decimals (`round(t - t0, 6)`), so the first event is at `0.0`. Spacing is preserved to a microsecond (recorder resolution is far coarser). Alternatives: random offset (still reveals the day when combined with other data, not reproducible), fixed epoch `1792000000` as in the synthetic fixtures (looks like a measurement date, misleading). Rejected both. Booleans and non-numbers are not touched (the checker reports them). If a file has no numeric `t`, the step does nothing and the manifest records count 0. Risk: an external reference that is matched by wall clock (a `sync` label with a note on paper) is then matched by label only; the README states this. `sync` lines keep their `label`.

### D4 Foreign beacon identities
`scan` lines: `--scan-ids pseudonymise` maps every distinct `(major, minor)` of the file to a different pair with both values in `0..65535`, first-seen order, no collision, never the identity mapping; the same input pair always gets the same output pair within one file, so the report "foreign beacon seen n times" stays correct. Randomness: `random.SystemRandom()` by default, `random.Random(seed)` with `--seed` (tests and golden files only; the README warns that a published seed lets anybody reverse a small id space). The mapping is held in memory, never written, never printed. `--scan-ids drop` removes the lines (count in the manifest). Layout beacons (`measurement.beacon` ids such as `Indooro1`) are part of the store layout and stay: they are the registry identity (AD-8), not a person's device. Alternative: hash with a salt. Rejected: 32 bits of input space, a hash without a secret salt is reversible by enumeration and a secret salt must be stored somewhere; a random permutation needs no secret.

### D5 Provenance: guarded, and a sidecar instead of a new session field
Provenance is never rewritten by a step. `provenance_guard(before, after, dropped_scan)` compares the parsed lines and fails when: the number of `session` lines differs; any key of the session line other than `deviceModel`, `os`, `receiver` differs (this covers `schema`, `origin`, `source`, `beacons`, `environment`, `scenario`, `role`, `shadowMode`); the resolved origin differs (`measured`, `simulated`, `external`, or `unknown` when `/2` or no `origin`, per EP-03 D2: the tool never adds an origin and never upgrades `/2` to `/3`); the sequence of `truth.marker` values differs; or the line count per type differs by more than the dropped `scan` lines and the key-only changes. With `--time relative` it also checks that consecutive differences of `t` are equal within 1e-6. A failing guard writes nothing and exits 1 with the reason. The anonymised file therefore stays what it was: a measured file stays measured, a simulated file stays simulated, an old file stays `unknown`.
Why a sidecar: marking the session line (`anonymised: true`) needs a schema change in EP-03, which is in progress and in lane `recording`. The sidecar needs no format change and cannot break a reader. Alternative kept as open question Q1.

### D6 Session coarsening only for measured files
`--coarsen-session` reduces `deviceModel` to the family prefix by the existing pattern (`iPhone15,3` becomes `iPhone`, `arm64` stays) and `os` to the major version (`iOS 18.1.1` becomes `iOS 18`); for `/3` `measured`, `receiver` gets the same value as the new `deviceModel` (EP-03 D4: `receiver` equals `deviceModel` when present). For `simulated` and `external` origins these fields are absent or forbidden: no change, count 0. The coarse values still match `SESSION_DEVICE_MODEL_RE` and `SESSION_OS_RE`; a test runs the checker on the result. The README states that EP-35 needs the exact model, so this is not used for calibration data.

### D7 Denied keys are removed, never hashed
`--drop-denied-keys` removes every key whose lower case is in `DENIED_KEYS` (imported from the checker, one source of truth) at any depth of a line (top level and `plan[]` entries), counts removals per key name and records only the names and counts in the manifest, never values. The queue idea says "remove or hash"; a hash of a device id is still a stable identifier for the same device across files, which is what anonymisation must prevent, so only removal is offered. A key that is not in the list but not in the allow-list is still rejected by the check (unchanged).

### D8 Manifest
Default path `<OUT>.anonymisation.json` (`--manifest PATH` overrides; an existing path is an error, never overwritten, like the output). Sorted keys, UTF-8, trailing newline:

```
{"format":"indooro-anonymisation-manifest/1",
 "tool":"scripts/field/anonymize_recording.py",
 "input":{"sha256":"…","lines":812,"lineTypes":{"measurement":700,"scan":60,…}},
 "output":{"sha256":"…","lines":812,"lineTypes":{…}},
 "schema":"indooro-recording/2"|"indooro-recording/3"|null,
 "origin":"measured"|"simulated"|"external"|"unknown",
 "steps":[{"id":"free-text","count":3},{"id":"time-relative","count":812}, …],
 "checker":"passed"}
```

No file names, no paths, no seed, no mapping, no values, no timestamps of the run. Steps that were not selected are absent; selected steps with nothing to do appear with count 0. The manifest itself is not a recording and is not run through the checker; a test asserts that the serialised manifest contains none of the removed values (shop name, stop titles, original major/minor, device model when coarsened). Write order: pre-check both targets do not exist; write output; write manifest; if the manifest write fails, remove the output just created and exit 2. `import_recordings.py` does not write manifests (it calls `anonymize_lines` with defaults); see open question Q2.

### D9 Errors and exit codes
Unchanged: 0 written, 1 the check or the guard rejected the result (nothing written), 2 usage or I/O (same file, existing target, unreadable input, invalid option combination). New: `--seed` without `--scan-ids pseudonymise` is exit 2 (a seed that does nothing hides a mistake). Messages in German in the style of the neighbours.

## Data shapes

`AnonymiseOptions(time: "keep"|"relative", scan_ids: "keep"|"pseudonymise"|"drop", coarsen_session: bool, drop_denied_keys: bool, seed: Optional[int])` (frozen dataclass). `anonymize_lines(lines)` stays and equals `anonymise(lines, AnonymiseOptions()).lines`. `AnonymiseResult(lines, step_counts: Dict[str, int], dropped_scan: int)`.

## Risks / Trade-offs

- A shifted time can break a hidden consumer that assumes epoch seconds. Mitigation: task 0.3 greps all consumers, task 3.4 runs `analyze_walk.py` end to end on a shifted synthetic file with `stub_swift.py` and compares metrics to the unshifted run (equal), and the Swift replay check is a local task `(Lokal: macOS/Xcode)`.
- A random permutation is not reversible, so a person cannot map pseudonymised foreign beacons back to the physical device. Accepted: that is the point; the original stays with the owner.
- Path privacy: truth positions and the walk are kept. Q3.
- EP-03 changes the checker's session rules while this change is built: groups 1 to 3 use `/2` only and are independent; group 4 (`/3` cases) starts after EP-03 is merged.

## Migration

None. New options, default unchanged, no data format change, no committed fixture change.

## Open questions for the team

- Q1 (EP-03 / recording lane): should the `session` line get an optional `anonymised` marker in a later format revision, so that a reader can tell an anonymised file without the manifest? This change does not decide it.
- Q2: should `import_recordings.py` offer the options (and write manifests next to committed fixtures)? Left out to avoid editing a file EP-64 is likely to harden.
- Q3: is a walk path (truth x/y over time, plan stops) in a store identifying for a test person? If yes, a path step (cut the first and last seconds, round positions) is a new idea; legal assessment is a team task (TD-15).
