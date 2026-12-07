## 0. Preconditions

- [x] 0.1 Confirm EP-03 `extend-recording-format-provenance` is merged into `eng/integration`: `rg -n "receiver|RecordingOrigin" swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift` finds the fields and `test -f recording/schema/indooro-recording-3.schema.json`. If not merged, stop and report BLOCKER (the estimator needs the resolved origin and the receiver).
- [x] 0.2 Confirm EP-05 `add-positioning-strategy-interface` is merged: `test -f swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositionEstimating.swift` and `ls swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroReplay`. Reconcile the names used in `design.md` with the real code (`BeaconObservation` fields, `PositionEstimating` members, `RecordingOrigin.resolve`, `TruthTrack` visibility, the replay entry point and the `indooro-position-comparison/2` schema); adapt this change's design, spec and tasks, not EP-03 or EP-05.
- [x] 0.3 Linux toolchain: `swift --version`; `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5`. Record the numbers in the PR description. If Swift is not available, stop and report (class 2 needs it).
- [x] 0.4 Check for overlap: `rg -n -i "offsetDb|device.*offset|DeviceRSSI" openspec/changes swift/indooro-EinkaeuferFinal --glob '!openspec/changes/add-device-rssi-offset-calibration/**' -l`. Read the hits (EP-06 `StoreRadioProfile`, EP-08 `device.offsetDb`, EP-18) and keep names and signs consistent (design D1, D6).
- [x] 0.5 Create branch `eng/add-device-rssi-offset-calibration` from `eng/integration`; commit small, push often; draft PR against `eng/integration`.

## 1. Offset table (tests first)

- [x] 1.1 Add `Tests/IndooroNavigationTests/DeviceRSSIOffsetTableTests.swift`: round trip byte-identical, every rejection of the spec requirement "Device offset table format" (schema, unknown key, origin missing/`unknown`, receiver pattern, duplicate key, non-finite, negative sigma, offset above 30, reference entry non-zero) with the field name in the error, rounding to 0.01, sorted output, `offset(receiver:source:)`, the three `rebased(to:)` scenarios, `acceptedForApp` for the three origins. Tests fail first.
- [x] 1.2 Create `Sources/IndooroNavigation/DeviceRSSIOffsets.swift` (`DeviceRSSIOffsetEntry`, `DeviceRSSIOffsetTable`, error enum with field names). Foundation only, no Apple frameworks. Run `swift test --filter DeviceRSSIOffsetTableTests` until green.

## 2. Estimator (tests first)

- [x] 2.1 Add `Tests/IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests.swift` with the scenarios of the requirement "Paired estimator": exact -8, outlying keys, too little overlap, sources not mixed, truth rule (hold, interpolation within 2.0 s, gap above 2.0 s skipped and counted), invalid RSSI skipped and counted, fewer than 3 samples per key dropped, reference-only input, order independence (shuffle recordings and lines with `SplitMix64`), recovery over 20 seeded inputs within 1.0 dB (true offsets -15...+15, noise 3 dB, at least 200 shared keys). Helper builds `DeviceOffsetInput` values in memory with `IndooroNavigationTestKit`.
- [x] 2.2 Provenance tests in the same file: `mixedOrigins`, `unknownOrigin`, `noSession`, `referenceMissing`, `simulated` stays `simulated`; assert there is no API parameter that declares an origin.
- [x] 2.3 Create `Sources/IndooroNavigation/DeviceRSSIOffsetEstimator.swift` per design D3 (constants `maxTruthGapS`, `minSamplesPerCell`, `minPairs`, `minBeacons`, `minCells` as one `DeviceRSSIOffsetEstimator.Limits` value with the defaults of the spec; median and MAD helpers written locally and unit-tested with even and odd counts). Truth rule: copy the hold rule of `TruthTrack` (use `TruthTrack` itself if EP-05 made it `public` in `IndooroReplay`; `IndooroNavigation` must not depend on `IndooroReplay`, so otherwise reimplement the 25 lines and add a test that both agree on the hold cases). Green: `swift test --filter DeviceRSSIOffsetEstimatorTests`.

## 3. Wrapper and replay

- [x] 3.1 Add `Tests/IndooroNavigationTests/DeviceCalibratedStrategyTests.swift` with a recording probe strategy (test-only, `IndooroNavigationTestKit`): all scenarios of the requirement "Calibrating strategy wrapper" (-80 to -72, +4.4 rounding, 0 and 127 pass through, clamp -20, source-specific entry, forwarding of `estimate`, `calibrate`, `reconfigure`, `reset`, motion observations, unchanged `accuracy`, `proximity`, `txPower`).
- [x] 3.2 Create `Sources/IndooroNavigation/DeviceCalibratedStrategy.swift` per design D5. Green.
- [x] 3.3 In `IndooroReplay` (EP-05): add the optional table parameter to the replay entry point and the `--device-offsets` option; resolve the receiver as `receiver ?? deviceModel`; add `deviceOffsets {reference, origin, applied, offsetDb}` to the output only if the `indooro-position-comparison/2` schema allows extra properties (check the schema file; otherwise print the line in the text summary only and note it in the PR). Tests in `Tests/IndooroReplayTests`: reversible-shift scenario of the requirement "No behaviour change without a table" (RSSI-only recording from `SyntheticRecording` with `source = .rssi`; shifted copy; compare ticks with the tolerance policy of `TESTING.md`), receiver without entry, output states.
- [x] 3.4 Run the golden trace tests of EP-05 unchanged: `swift test --filter GoldenTraceTests` passes with no regenerated file.

## 4. Command line

- [x] 4.1 Add `Tests/IndooroReplayTests/DeviceOffsetsCommandTests.swift` against `DeviceOffsetsCommand.run(arguments:) -> (exitCode: Int32, stdout: String)`: `fit` of two temp-dir `simulated` recordings (written with `NavigationRecordLine.jsonLine()`), exit codes 0, 2 (legacy `/2` input names `unknownOrigin`, mixed origins, missing file, bad arguments) and 3, `check` of valid and invalid files, `rebase`, byte-identical output on a second run. Fixtures only in a temporary directory.
- [x] 4.2 Create `Sources/IndooroReplay/DeviceOffsetsCommand.swift` and `Sources/IndooroDeviceOffsetsCLI/main.swift` (hand-written argument parsing, no new dependency); register the executable product `indooro-device-offsets` in `Packages/IndooroKit/Package.swift` in the portable target set (builds on Linux). `swift build --product indooro-device-offsets` and run it once by hand on the test files.

## 5. Simulated fixture pair (only if EP-08 `add-simulation-lab-core` is merged; otherwise leave unticked and list in the PR)

- [x] 5.1 Generate two short recordings with the EP-08 generator: same layout, 4 beacons, same walk and seed, `device.offsetDb` 0 and -8, at most 60 KB each; commit under `swift/indooro-EinkaeuferFinal/NavigationFixtures/device-offsets/` with `README.md` (origin `simulated`, generator command, seed, "not a calibration of any real phone"). No external dataset, nothing from `research-data/`.
- [x] 5.2 Test `DeviceOffsetFixtureTests`: `fit` on the pair recovers -8 within 1.5 dB (provisional; record the actual value in the PR), the committed expected table decodes with origin `simulated`, and a test scans `NavigationFixtures/device-offsets/*.json` and fails on origin `measured`.

## 6. App wiring (Lokal: macOS/Xcode)

- [ ] 6.1 (Lokal: macOS/Xcode) In `indooroApp/Managers/BeaconManager.swift` (after the EP-05 wiring): if the bundle contains `device-rssi-offsets.json` and `DeviceRSSIOffsetTable.acceptedForApp` accepts it, wrap the selected strategy in `DeviceCalibratedStrategy` with the receiver from `RecordingMetadata.deviceModelString(machine:)`; otherwise no change. Do not add any table to the bundle in this change.
- [ ] 6.2 (Lokal: macOS/Xcode) `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and the Xcode scheme tests on macOS; confirm no new strict-concurrency warnings and that a build without the resource behaves as before.

## 7. Documentation

- [x] 7.1 Create `docs/pilot-readiness/hardware/DEVICE_RSSI_OFFSETS.md` (English): what the table is, sign convention, how to run `indooro-device-offsets fit`, the proposed pairing protocol for real phones (two phones carried together in the same hand or on one holder, same beacons, at least 8 marked cells with 10 s dwell each, both placement orders, same iOS settings, record with the existing marker protocol), what the estimator cannot cancel (body, orientation, OS averaging), and the statement that no measured offset exists. Link it from `docs/pilot-readiness/hardware/README.md` (one line).
- [x] 7.2 Add a section "Device offsets" to `swift/indooro-EinkaeuferFinal/TESTING.md`: test names, fixture directory, command lines.

## 8. Device and human tasks (not done by the routine)

- [ ] 8.1 (Mensch: Team-Entscheid) Choose the reference iPhone and the phone models to measure (open questions 1 and 2 of `design.md`).
- [ ] 8.2 (Gerät: iPhone + Beacons) Record the pairing protocol of task 7.1 with at least two iPhone models in the test room, check that every recording has origin `measured`, run `indooro-device-offsets fit`, review sigma and standard error, and only then commit a table with origin `measured` (never a rounded or hand-edited value).
- [ ] 8.3 (Mensch: Team-Entscheid) Decide whether the app bundle ships the table (task 6.1) and which `reference` it must name.

## 9. Verification

- [x] 9.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build && swift test` on Linux: all pass, golden traces unchanged, count of new tests in the PR description.
- [x] 9.2 `swift build -c release --product indooro-device-offsets && swift build -c release --product indooro-replay` succeed.
- [x] 9.3 `npx -y @fission-ai/openspec@1.3.1 validate add-device-rssi-offset-calibration --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` pass.
- [x] 9.4 `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` still passes (no change expected).
- [x] 9.5 PR description lists the tagged tasks 6.x and 8.x as open, states that no table with origin `measured` exists, and sets `status: review` for EP-35 in `docs/engineering/backlog.yaml`.
