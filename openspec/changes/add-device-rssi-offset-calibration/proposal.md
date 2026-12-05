## Why

Every iPhone model reports a different RSSI for the same beacon at the same spot. The program's own research puts this above every other effect: "The device offset is larger than every other effect. A fixed reference RSSI (the app uses -72 dBm for every phone and every beacon) cannot work across devices" (`docs/engineering/research/beacon-signal/RESULTS.md` section 2, point 2; literature spread about 13 dB between phone models, `research/beacon-signal/PARAMETERS.md`, no iPhone value known). Audit 01 lists "no per-device or per-beacon calibration" as a confirmed defect (`docs/engineering/audit/01-ios-positioning.md`, AD-2 problem statement). Today nothing in the code knows the receiver:

- `PositioningPipeline.rssiDistance` (`swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift`) inverts RSSI with the same `txPower` for all phones (`BeaconPositioningConfig.defaultTxPowerDBm`, exponent 2.8).
- `SessionRecord.deviceModel` (`NavigationReplay.swift`, written by `RecordingMetadata.deviceModelString(machine:)` from `utsname.machine`, for example `iPhone15,3`) is stored in every recording but never used.
- The grid Bayes estimator (`add-grid-bayes-position-estimator`, EP-06) learns one common offset online per session from 17 coarse hypotheses (-24 to +24 dB, step 3 dB). That helps, but it starts from zero on every launch, cannot separate a phone offset from a store mismatch, and the offset is not available to `trilateration`.
- `add-store-commissioning-walk` (EP-18) states that its fitted reference power "includes the receiver offset" and that profiles stay receiver-model specific "until device comparison data supports sharing". No change produces such comparison data or a way to carry it.

This change adds the missing piece as data and tooling, without claiming any number: a versioned per-receiver offset table, an estimator that fits it from recordings of two or more receivers at the same places, a strategy wrapper that applies it, and replay and command line support. Until the team measures real phones, only `simulated` and `external` tables can exist (AD-5, data honesty).

## What Changes

- New format `indooro-device-rssi-offsets/1` (JSON): reference receiver, entries per (receiver, measurement source) with `offsetDb`, `sigmaDb`, `standardErrorDb`, `pairs`, `beacons`, `cells`, and one table-wide `origin` (`measured` | `external` | `simulated`). Strict validation, deterministic encoding, `rebased(to:)` to move the reference receiver.
- New pure estimator `DeviceRSSIOffsetEstimator` in `IndooroNavigation`: model-free paired comparison. Samples of two receivers are grouped by (source, beacon, 1 m truth cell), cell medians are compared, the offset is the median of the differences with a MAD-based spread. No path loss model, no layout needed. Refuses mixed origins, `unknown` origin, too little overlap and implausible values (all reported, none guessed).
- New wrapper strategy `DeviceCalibratedStrategy` (decorator over any `PositionEstimating`): subtracts the receiver's offset from `BeaconObservation.rssi` before the wrapped strategy sees it. No entry or offset 0 means identity, so existing golden traces stay byte-identical.
- Replay and CLI: `indooro-replay --device-offsets <table.json>` applies the table by the session's receiver; new executable `indooro-device-offsets` with `fit`, `check` and `rebase`.
- Documentation of the pairing protocol for real phones (device and human tasks, not done here) and of the format.
- App wiring is limited to one tagged local task: read an optional table from the bundle, accept only `origin: measured`, wrap the selected strategy. No table is shipped, so the app behaves as today.

## Capabilities

### New Capabilities

- `device-rssi-calibration`: table format and validation, offset sign and application, paired estimator, provenance rules, wrapper strategy, replay option and command line.

### Modified Capabilities

- None. The strategy interface (`positioning-strategy`, EP-05) and the recording format (`recording-format`, EP-03) are consumed unchanged; their specs are not yet in `openspec/specs/` on this branch, so this change adds its own requirements instead of modifying theirs.

## Impact

- Swift (lane `swift`), all under `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`: new `Sources/IndooroNavigation/{DeviceRSSIOffsets,DeviceRSSIOffsetEstimator,DeviceCalibratedStrategy}.swift`; new `Sources/IndooroReplay/DeviceOffsetsCommand.swift` and `Sources/IndooroDeviceOffsetsCLI/main.swift` (the `IndooroReplay` target is created by EP-05); small edit of the replay entry point of EP-05 for `--device-offsets`; `Package.swift` (new executable product); tests under `Tests/IndooroNavigationTests` and `Tests/IndooroReplayTests`; fixtures under `swift/indooro-EinkaeuferFinal/NavigationFixtures/device-offsets/`.
- Docs: new `docs/pilot-readiness/hardware/DEVICE_RSSI_OFFSETS.md`, one line in `docs/pilot-readiness/hardware/README.md`, a section in `swift/indooro-EinkaeuferFinal/TESTING.md`.
- App (one task, `(Lokal: macOS/Xcode)`): `indooroApp/Managers/BeaconManager.swift` after EP-05 wiring.
- No backend, no admin-ui, no API or contract change, no migration, no new dependency (argument parsing by hand, JSON by `Codable`).
- Depends on (hard): EP-03 `extend-recording-format-provenance` (session `origin` and `receiver`), EP-05 `add-positioning-strategy-interface` (`PositionEstimating`, `BeaconObservation`, `IndooroReplay`). Soft: EP-06 (offset hypotheses: this change feeds it a prior, see design D6), EP-08 (simulated fixture pair, task group 5), EP-09 (benchmark scenario `device-offset` can later run with the wrapper), EP-10 (external recordings), EP-18 (profile reference receiver).
- Shared files that can conflict: `Packages/IndooroKit/Package.swift` (EP-01, EP-03, EP-05), the replay entry point of EP-05, `BeaconManager.swift` (EP-04, EP-05, EP-07), `TESTING.md`.
- Cloud class 2: table, estimator, wrapper, replay option and CLI run and test on Linux; the app wiring and the measurement of real phones are tagged local, device and human tasks.
- Not in this change: any real offset value, measuring phones, estimating the offset online (EP-06 does that per session), per-beacon offsets and path-loss parameters (EP-18), server delivery of the table, UI, Android, changes to `PositioningPipeline` maths, benchmark scenarios (follow-up after EP-09), switching any default.
