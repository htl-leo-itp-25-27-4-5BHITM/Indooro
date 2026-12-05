## Context

Verified in the code of this branch:

- `MeasurementRecord` (`NavigationReplay.swift`) has `source` (`rssi` | `ranging`), `beacon`, `rssi: Int`, optional `accuracy`, `proximity`, `txPower`. `SessionRecord` has `deviceModel` (hardware id from `utsname.machine`, sanitised by `RecordingMetadata.deviceModelString`, for example `iPhone15,3`) and no receiver or origin yet.
- Truth is `TruthRecord(t, x, y, marker?)`; two or more consecutive records at the same position form a hold (rules in `swift/indooro-EinkaeuferFinal/Positioning/Compare/TruthTrack.swift`, moved to `IndooroReplay` by EP-05).
- The `ranging` path feeds CoreLocation `accuracy` (Apple's distance estimate) to the pipeline; RSSI only enters trilateration through the `rssi` source (`processRSSIWindow`) and the ranging quality score (`rangingQuality`: `(rssi + 92) / 34`). The grid Bayes filter of EP-06 uses RSSI directly.
- Planned (not on this branch): EP-03 adds `origin`, `receiver` to `SessionRecord` (D6 of that change: `origin: RecordingOrigin?` with reader value `unknown`, `receiver: String?`, equal to `deviceModel` for `measured`); EP-05 adds `PositionEstimating`, `BeaconObservation`, `IndooroReplay`, `indooro-replay`; EP-06 estimates a common offset online over 17 hypotheses; EP-08 writes `simulated` recordings with a `device.offsetDb` (sign: `rssi = ... + offset_device`).

Names from EP-03 and EP-05 come from their designs, not from merged code. Task 0.2 reconciles them; this design and the spec are adapted, not those changes.

## Goals / Non-Goals

Goals:
- A durable, honest representation of "phone model X reads d dB higher or lower than reference phone R", with origin and uncertainty.
- An estimator that needs no radio model and no layout, runs on Linux and works on `simulated`, `external` and later `measured` recordings.
- One place where the correction is applied, usable by every strategy and by replay, with zero effect when no entry exists.

Non-Goals:
- No offset values are asserted for any real iPhone. The shipped default is "no table".
- No online estimation (EP-06), no per-beacon offsets, no path-loss or shelf-loss fit (EP-18).
- No change to `PositioningPipeline` maths, no new strategy, no benchmark scenario, no backend or UI.
- No correction of `accuracy` (Apple-derived distance): it is not an RSSI.

## Decisions

### D1 Definition and sign

`offsetDb(m, s)` is the amount by which receiver `m` reads higher than the reference receiver `R` for the same beacon and place, for measurement source `s`: `rssi_m ≈ rssi_R + offsetDb(m, s)`. Correction: `rssi_corrected = rssi - offsetDb`. This matches the simulator convention (`rssi = ... + offset_device`, EP-08), so a simulated `device.offsetDb = -8` is estimated as `-8.0` and corrected by `+8`. The reference receiver has offset 0 by definition. Whatever the store profile's reference RSSI was fitted with (EP-06 default, EP-18 walk) is the scale the corrected values live on; the table's `reference` names that receiver.

Alternatives: absolute offset against a nominal beacon model (rejected: needs `P0`, `n`, shelf loss, which only EP-18 can fit, and confounds phone and store); rank or differential RSSI (rejected: changes every strategy).

### D2 Table format `indooro-device-rssi-offsets/1`

```json
{
  "schema": "indooro-device-rssi-offsets/1",
  "origin": "simulated",
  "reference": "iPhone14,5",
  "notes": "free text, at most 200 printable characters",
  "entries": [
    {"receiver": "iPhone14,5", "source": "ranging", "offsetDb": 0.0, "sigmaDb": 0.0, "standardErrorDb": 0.0, "pairs": 0, "beacons": 0, "cells": 0},
    {"receiver": "iPhone15,3", "source": "ranging", "offsetDb": -8.0, "sigmaDb": 1.2, "standardErrorDb": 0.1, "pairs": 212, "beacons": 4, "cells": 38}
  ]
}
```

Rules: `schema` exact; `origin` one of `measured`, `external`, `simulated` (never `unknown`); `reference` matches `^[A-Za-z0-9,_-]{1,32}$` (the character set of `deviceModelString` plus `-` for dataset receivers); `source` is `rssi` or `ranging`; key `(receiver, source)` unique; `|offsetDb| <= 30`; all numbers finite; `sigmaDb`, `standardErrorDb >= 0`; the reference receiver, when it has an entry, has offset 0; entries sorted by `(receiver, source)` on encoding, keys sorted, numbers rounded to 0.01 for `offsetDb`, `sigmaDb`, `standardErrorDb`; unknown keys rejected (strict, so a typo is not silently ignored). One origin per table, because one fit never mixes origins (D4).

Why a table-wide origin: an app that loads a file can make one decision ("measured only"); mixing entries of different origin in one file would make that decision per entry and invites copy errors.

### D3 Estimator (paired, model-free)

Input: recordings `R_k = (receiver, origin, lines)`; `receiver` is `session.receiver ?? session.deviceModel`; recordings without a session line or receiver are rejected with a reason.

1. Truth position `p(t)` of a measurement at time `t`: inside a hold (consecutive truth records at the same position within 1e-6 m) the hold position; otherwise linear interpolation between two consecutive truth records at most `maxTruthGapS = 2.0` s apart; otherwise none and the measurement is skipped. This keeps interpolation to continuous truth (simulated, external) and to stationary marker dwell (measured); a straight line between two far-apart markers is an assumption and is not used.
2. Valid RSSI: integer in `[-110, -20]`. Others are skipped and counted.
3. Key: `(source, beacon, floor(p.x), floor(p.y))` (1 m cell, AD-4 convention: 1 cell = 1 m, top-left grid).
4. Per receiver and key: the values of all that receiver's recordings are pooled. The cell value is the median if at least `minSamplesPerCell = 3` samples exist, otherwise the key is dropped for that receiver.
5. For receiver `m != R` and source `s`: shared keys `K` (both have a cell value), `d_k = v_m(k) - v_R(k)`. Requirements: `|K| >= minPairs = 30`, distinct beacons `>= 3`, distinct cells `>= 8`. Otherwise the pair gets a rejection `tooFewPairs`, `tooFewBeacons` or `tooFewCells` and no entry.
6. `offsetDb = median(d_k)`, `sigmaDb = 1.4826 * MAD(d_k)`, `standardErrorDb = 1.2533 * sigmaDb / sqrt(|K|)` (large-sample standard error of a median under normality). Keys are not independent (same shadowing field, neighbouring cells), so the standard error is optimistic; the report says so. `|offsetDb| > 30` gives rejection `implausible`.
7. Origin: every input recording has the same resolved origin, which is not `unknown`; else the fit fails with `mixedOrigins` or `unknownOrigin`. The table gets that origin.
8. Output is deterministic: independent of recording order and of line order inside a recording (medians and sorted keys); no random numbers.

Why medians of cell medians and not a regression: any model that fits `rssi` against distance needs a path-loss exponent, shelf loss and per-beacon offsets, and a wrong model turns into a wrong phone offset. The paired design cancels the model, the shelves, the beacon units and the shadowing field, as long as both receivers sample the same cells and beacons. What it cannot cancel: body and hand position, antenna orientation, time-varying fading, and different dwell time per cell (documented, protocol in the device document).

Alternatives considered: two-way fixed-effects least squares with a shared exponent (`rssi = a_receiver + b_beacon - 10 n log10 d`): needs distances to a line-of-sight model and Gauss-Newton or a linear solve, more code, and is wrong behind shelves; Huber fit: same as median here but needs tuning; time-synchronous pairing (two phones in one hand, matched by timestamp): best accuracy, but needs clock sync between recordings and is a later refinement (open question 5).

### D4 Provenance

The origin comes from the recordings' resolved origin (EP-03 `RecordingOrigin.resolve`). `unknown` (every `/2` recording, AD-5) is refused: there is no override, because a manual flag would be exactly the loophole AD-5 closes. A person with real `/2` field files upgrades them through the EP-03 tooling, or records new ones. Consumers: replay and CLI accept any origin and print it; the app wiring (task 6) accepts only `measured`, so a `simulated` or `external` table can never change what a shopper sees. Reports and the document label non-measured tables explicitly.

### D5 Applying the correction

`DeviceCalibratedStrategy(wrapping:offsets:receiver:)` implements `PositionEstimating` by forwarding every member to the wrapped strategy; only `observe(BeaconObservation)` differs. Let `o = table.offset(receiver, source)`; no entry gives `o = 0`.

- `rssi` outside `[-110, -20]` (including the sentinel 0 and 127): unchanged, the wrapped strategy applies its own validity rule.
- Otherwise `corrected = Int((Double(rssi) - o).rounded(.toNearestOrAwayFromZero))`, then clamped into `[-110, -20]`.
- `accuracy`, `proximity`, `txPower`, `source`, `beacon`, `t` unchanged.
- `o == 0` returns the observation unchanged (same value, so golden traces stay byte-identical).

The quantisation to whole dB (at most 0.5 dB) is far below the estimator sigma (7 dB in EP-06). Making `BeaconObservation.rssi` a `Double` would remove it but changes EP-05's type (open question 4).

Effect by strategy: for `gridBayes` the observation is on the reference scale, so its online offset (EP-06) only has to absorb what remains (store mismatch, beacon TX setting). For `trilateration` the `ranging` path still uses `accuracy`, so only the quality score and the `rssi` fallback path change.

### D6 Boundary with EP-06 and EP-18

- EP-06 estimates a common offset per session over a coarse grid; this change supplies a persistent per-model value before the strategy. They compose: corrected RSSI in, residual offset learned. No code of EP-06 is edited. If the team prefers to centre EP-06's hypotheses on the table value instead of shifting the input, the maths are identical; that is a follow-up inside EP-06 (open question 3).
- EP-18 fits `P0`, `n`, shelf loss and per-beacon offsets on one receiver. The table's `reference` should be that receiver, so other phones can use the profile. `rebased(to:)` moves a table to another reference: `offset'(r) = offset(r) - offset(newReference)`, which requires an entry for the new reference.

### D7 Replay and command line

`indooro-replay --device-offsets <file>`: loads and validates the table, resolves the session's receiver (`receiver ?? deviceModel`), wraps the strategy(ies) in `DeviceCalibratedStrategy`. Without the flag nothing changes. The output file records `deviceOffsets: {reference, origin, applied: bool, offsetDb}` per run so a result never hides that a correction was active. (The field is an addition to `indooro-position-comparison/2`; task 3.3 checks that EP-05's schema allows additional properties, otherwise the flag prints the line to the text summary only.)

`indooro-device-offsets` (new executable, Linux and macOS, no dependency):
- `fit --reference <receiver> --out <table.json> [--notes <text>] <recording.jsonl>...`: exit 0 and a text report on stdout (per entry: offset, sigma, standard error, pairs, beacons, cells; per rejection: pair and reason; input counts of skipped samples); exit 2 for invalid input (mixed or unknown origin, missing session, unreadable file); exit 3 when no entry could be produced.
- `check <table.json>`: validates, prints origin, reference and entries; exit 0 or 2.
- `rebase --to <receiver> --out <table.json> <table.json>`: D6.

### D8 Fixtures and tests

- Unit tests build recordings in Swift (`SplitMix64` from `IndooroNavigationTestKit`) with a known offset, so they do not depend on EP-08.
- A fixture pair from the EP-08 simulator (same walk, same seed, `device.offsetDb` 0 and -8, `rssi_packets` or `ranging` mode) is committed only if EP-08 is merged (task group 5); test: the fit recovers -8 within 1.5 dB (provisional). Anti-circularity (AD-6): simulator parameters and the estimator share nothing; the estimator has no model parameters at all.
- Existing golden traces (EP-05) are rerun unchanged: no table, no difference.

## Data shapes (Swift sketch, final names may differ)

```text
public enum RecordingOrigin { measured, external, simulated }   // reader value `unknown` is EP-03's, refused here
public struct DeviceRSSIOffsetEntry: Codable, Equatable { receiver, source: MeasurementSourceKind, offsetDb, sigmaDb, standardErrorDb: Double, pairs, beacons, cells: Int }
public struct DeviceRSSIOffsetTable: Codable, Equatable { schema, origin, reference, notes?, entries
    static func decode(_ data: Data) throws -> Self; func encoded() throws -> Data
    func offset(receiver: String, source: MeasurementSourceKind) -> Double?; func rebased(to: String) throws -> Self
    static func acceptedForApp(_ table: Self) -> Self? }   // origin == .measured only
public struct DeviceOffsetInput { receiver: String; origin: RecordingOrigin?; lines: [NavigationRecordLine] }
public struct DeviceOffsetFit { table: DeviceRSSIOffsetTable?; rejections: [Rejection]; skipped: SkipCounts }
public enum DeviceRSSIOffsetEstimator { static func fit(_ inputs: [DeviceOffsetInput], reference: String) throws -> DeviceOffsetFit }
```

## Error cases

Corrupt or unknown schema, duplicate key, non-finite or implausible number, `origin` missing or `unknown`: table rejected with a message naming the field. Fit: reference receiver absent from the inputs (`referenceMissing`); recording without session (`noSession`); a source present for only one receiver gives no pair. `rebased` with a receiver that has no entry for some source fails (`noEntryForReference`). A table whose `reference` differs from the strategy's store profile reference is not detectable by this change (no profile yet): the document and the report state the reference prominently.

## Risks

- A paired estimate is only as good as the protocol: phones in different pockets or hands differ by body shadowing and antenna orientation, which the estimator reads as phone offset. The device document prescribes the same carrying position and both orders of placement (open question 2); simulated results say nothing about this.
- iOS averages `rssi` with an undocumented window (AD-2 risks) and may change it between OS versions; the table is keyed by hardware id only (open question 3).
- Optimistic standard error (correlated keys). Reports show `pairs`, `cells` and `sigmaDb` next to it; no threshold in the product depends on the standard error.
- An offset table applied with the wrong reference double-corrects. Mitigation: `reference` is a required field printed by replay output and CLI.

## Migration

None. No table is shipped; without a table nothing changes. Rollback: do not pass `--device-offsets` and do not ship the bundle resource.

## Open questions for the team

1. Which iPhone is the reference receiver for the pilot (the one used for the commissioning walk, EP-18)?
2. Accepted pairing protocol for real phones (both held in one hand, or on a rig; both placement orders; minimum phone models to measure) and who runs it. Proposed text is in the device document; it is not decided here.
3. Table key: exact hardware id only (as implemented), or fall back to a family (`iPhone15,*`), and whether iOS version belongs in the key. Related: should EP-06 centre its offset hypotheses on the table value instead of receiving shifted input?
4. Should `BeaconObservation.rssi` become `Double` so sub-dB offsets are not rounded (change in EP-05's type)?
5. Time-synchronous pairing (two phones recording at once, matched by timestamp) as a second estimator once real paired recordings exist.
6. Delivery of a `measured` table to the app: bundled resource (this change) or a backend resource per store (not planned).
