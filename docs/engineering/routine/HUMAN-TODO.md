# Open tasks for humans

Maintained by the routine. Open tasks (`- [ ]`) tagged `(Lokal: …)`, `(Gerät: …)`, `(Geraet: …)` or `(Mensch: …)` in `openspec/changes/<id>/tasks.md` of every change whose status in `docs/engineering/backlog.yaml` is `merged` or `merged-open-human-tasks`. `file:line` points at the source line; the file is regenerated from those sources.

## Summary by kind

| Kind | Open tasks | Changes |
|---|---|---|
| macOS/Xcode runs | 34 | port-navigation-core-to-linux, extend-recording-format-provenance, add-positioning-strategy-interface, add-layout-reachability-validation, add-motion-simulation-for-pdr, optimize-shopping-route-order, add-recording-anonymisation-tool, harden-field-scripts |
| Device/beacon runs | 3 | extend-recording-format-provenance, add-positioning-strategy-interface, import-external-ble-datasets |
| Docker/local runs | 20 | import-external-ble-datasets, add-layout-reachability-validation, add-catalog-import-sessions, add-admin-ui-e2e-suite, add-backend-observability, unify-api-error-model, add-local-dev-stack, add-contract-compatibility-check, make-backend-tests-port-safe, accept-readiness-enum-additions-in-contract-ledger |
| Team decisions / other human tasks | 35 | extend-recording-format-provenance, add-positioning-strategy-interface, add-simulation-lab-core, add-positioning-benchmark-harness, import-external-ble-datasets, extend-positioning-lab-for-benchmarks, add-floorplan-vector-import, add-catalog-import-sessions, evaluate-beacon-plans-by-simulation, add-catalog-stable-product-key, add-motion-simulation-for-pdr, add-crowd-and-body-shadowing-simulation, extend-ci-test-coverage, add-admin-ui-e2e-suite, add-layout-save-concurrency-and-history, add-positioning-lab-headless-cli, optimize-shopping-route-order, add-offline-store-package, add-privacy-and-retention-controls, improve-product-search-relevance, compare-positioning-technologies-study, add-recording-anonymisation-tool, add-synthetic-store-generator, add-demo-store-seed, add-local-dev-stack, harden-field-scripts, add-contract-compatibility-check, add-backend-integration-tests-with-postgres-in-ci, accept-readiness-enum-additions-in-contract-ledger |
| **Total** | **92** | |

## Team decisions (open, concerning merged changes)

- **TD-4** (concerns EP-01, EP-03): PR #226 (field-day debug build) is open and conflicting. Whoever merges #226 resolves the conflicts in `NavigationReplay.swift` and the recorder.
- **TD-7** (concerns EP-15, merged with V21; EP-14, EP-16, EP-18 pending): Flyway numbering. The merging person assigns the next free number at merge time.
- **TD-9** (concerns EP-02 and EP-12, both merged): confirm the spatial model decisions (anchor/poi/checkout/cooler blocking, meaning of `accessAngle`; the editor writes 90 everywhere).
- **TD-23** (blocks EP-37, PR #497 draft): outlier gate acceptance 4.2 fails on the simulated walk (kalman 3 vs 2 jumps, max step 4.01 vs 3.97 m; time-constant 4.00 vs 3.53 m). Choose: seed sweep with a statistical criterion, measured new thresholds, or drop/reword 4.2. Details in `backlog.yaml` TD-23 and the PR.
- **TD-24** (blocks EP-32, PR #512 draft): map matching relocates twice on a 5-tick outlier burst (spec: at most once) and crosses the shelf twice for bias west of x 31 (spec: 0). Decide the relocation-back rule / column preference or narrow the scenarios; also default on/off. Details in `backlog.yaml` TD-24.
- **TD-15** (concerns EP-47, merged-open-human-tasks): legal wording, privacy notice, retention justification and data-subject procedure for `docs/privacy/DATA_INVENTORY.md`; periods of the two opt-in steps.

- **Bundle budget (blocks 6 reviewed changes: EP-19 #369, EP-22 #366, EP-23 #370, EP-48 #371, EP-52 #381, EP-55 #376; EP-44 #379 also needs ~2.7 kB for its dialog; EP-66 #385 is reviewed and needs ~6.3 kB raw to mount its import panel, tasks 5.2/5.3)**: admin-ui `check:bundle` budget totalJS 635000 B raw / 202000 B gzip, css 94019 B; eng/integration is at 634045 / 201380. Each PR alone (totalJS raw/gzip): EP-19 639384/203023, EP-22 638979/202473, EP-23 647856/205843 (+css 94258), EP-48 643482/203857 (+css 94407), EP-52 635135/201726, EP-55 635609/201917. All six are independently reviewed and mergeable apart from the budget. Decide: raise totalJS (all together roughly +35 kB raw / +9 kB gzip, css +0.7 kB) or cut features. The routine does not change the gate by itself.
- **EP-41 offline store package (7.4)**: new mobile GET routes check only that a store is ACTIVE (like the layout route); beacons and catalogue of an ACTIVE but not yet released store are readable by UUID. The new GET routes are not rate-limited (out of scope in the proposal). Decide whether to require release state and/or add limits.
- **EP-25 rounding rule (design open question 4)**: the channel spec makes round-half-to-even normative; sim-lab rounds half up (two declared tie vectors fail there) and the lab now rounds half to even on exact ties. Decide: half-up normative (spec edit) or sim-lab to half-to-even (changes its golden digest).
- **Layout save concurrency**: EP-20 delivered history and restore only; optimistic concurrency (version check, 409 on conflicting save) is assigned to EP-16 (blocked-team, TD-2). Until then concurrent editor saves overwrite each other.
- (previous entry) **Bundle budget (EP-19, blocked, PR #369)**: admin-ui `check:bundle` totalJS raw 636494 B > budget 635000 B (gzip within budget). Decide: raise `totalJS.raw` in `admin-ui/scripts/bundle-budget.json` by about 5 kB (already raised once for EP-13), or require a size cut. The routine does not change the gate by itself.
- **EP-13 task 0.5 (Mensch)**: PDF stage decision; tasks 7.1-7.4 of add-floorplan-vector-import wait for it.

## For the release PR to main (copy as is)

- EP-67: the release PR to main needs a new `# @accepted` block in api/openapi/oasdiff-accepted-breaking.txt for 7 readiness enum values (planned as EP-97, PR #399, with a (Mensch) approval task). `info.version` is already 2026.12.06 on eng/integration (R6 settled, checked 2026-12-06).
- EP-03: decide the order of task 7.1 (recorder writes /3 measured) vs. the next field day; until then /2 field recordings count as `unknown`.
- EP-56 / admin-ui: `page-states.spec.ts` flakes under load (pre-existing).
- Backend tests hard-code ports 8081 and OpenSearch 9201 (parallel runs collide); `backend/indooro_server/mvnw` is not executable in git (mode 100644).

## Per change (backlog order)

### port-navigation-core-to-linux (EP-01, merged into eng/integration, PR #286)

Role: person with a Mac and Xcode. macOS CI job `swift-tests` on PR #286 was green, which covers part of this.

- (Lokal: macOS/Xcode) 0.2 Record the starting state from the audit or by running it: macOS `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` expects 402 tests, 2 skipped, 0 failures; root `cd swift/indooro-EinkaeuferFinal && swift test` expects 144 tests (these two runs are ; in a Linux session copy the numbers from `docs/engineering/audit/01-ios-positioning.md` section 9.1). Capture `swift test --filter NavigationReplayTests | grep "^REPLAY "` in IndooroKit on macOS before editing for the replay diff. — `openspec/changes/port-navigation-core-to-linux/tasks.md:4`
- (Lokal: macOS/Xcode) 4.1 Edit `Packages/IndooroKit/Package.swift` as in design D3: `coreOnly` flag (`#if os(Linux)` or `Context.environment["INDOORO_CORE_ONLY"] == "1"`), two target/product lists, no external dependency in core-only mode. Check: `INDOORO_CORE_ONLY=1 swift package describe --type json | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted(t['name'] for t in d['targets']))"` lists exactly Models, TestSupport, NavigationTestKit, Navigation, Upsell and the three test targets. for the macOS check, cloud for the Linux check. — `openspec/changes/port-navigation-core-to-linux/tasks.md:30`
- (Lokal: macOS/Xcode) 4.1b the `INDOORO_CORE_ONLY=1 swift package describe` check on macOS. — `openspec/changes/port-navigation-core-to-linux/tasks.md:32`
- (Lokal: macOS/Xcode) 5.2 Delete `Tests/IndooroNavigationCoreTests/{SeededRandom,SyntheticWalk,SyntheticRecording,TestLayouts}.swift` and `Tests/IndooroNavigationCoreTests/Resources/layout-demosupermarkt.json`; add the kit as dependency of `IndooroNavigationCoreTests` in the root `Package.swift` (via the `IndooroKit` package product list; add the kit as a library product) and fix `ArrivalSuggestionDetectorTests`/`ShelfMatchingTests` imports. `swift test` in root: 144 tests green. — `openspec/changes/port-navigation-core-to-linux/tasks.md:40`
- (Lokal: macOS/Xcode) 5.3 Delete `Positioning/Engine/` (12 files). In root `Package.swift` remove `"Positioning/Engine"` from `sources`, add `.product(name: "IndooroPositioning", package: "IndooroKit")` to `IndooroNavigationCore` and the compare test target, add `import IndooroPositioning` in `Positioning/Compare/*` and `Tests/IndooroPositioningCompareTests/*` where compile errors ask for it. `swift test` in root: `IndooroPositioningCompareTests` 26 tests green with unchanged expectations. — `openspec/changes/port-navigation-core-to-linux/tasks.md:41`
- (Lokal: macOS/Xcode) 6.2 Record the largest observed Linux vs macOS deviation per class (position, confidence, relative metric) using a one-off `swift test --filter NavigationReplayTests` comparison that prints macOS-generated baseline values vs Linux values for `NavigationReplayTests` scenarios; set the tolerances in `TESTING.md` to ten times the observed maximum (not below 1e-6) and replace the provisional starting values. — `openspec/changes/port-navigation-core-to-linux/tasks.md:48`
- (Lokal: macOS/Xcode) 9.2 `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test && INDOORO_CORE_ONLY=1 swift test)`, `(cd swift/indooro-EinkaeuferFinal && swift test)`, and `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation`; compare `REPLAY` lines with the baseline from 4.2. — `openspec/changes/port-navigation-core-to-linux/tasks.md:66`
- (Lokal: macOS/Xcode) 9.2a Scenario "Apple build does not compile the shim": confirm in the macOS build log that `SIMDShim.swift` contributes no symbols (`#if !canImport(simd)`), and that `SIMDShimTests` equivalence tests ran. — `openspec/changes/port-navigation-core-to-linux/tasks.md:67`

- (Mensch: Team) Decide whether `Swift core (Linux)` becomes a required check once the workflow reaches `main`. (Manual item from the previous file, not a tagged task.)

### define-spatial-store-model (EP-02, merged into eng/integration, PR #287)

- Archive order: run `openspec archive define-spatial-store-model` only after the team confirmed the decisions above.

### extend-recording-format-provenance (EP-03, merged into eng/integration)

- (Lokal: macOS/Xcode) 0.4 Record the baselines for the regression guard: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (expected from audit: 402 tests, 2 skipped; plus any tests already in the base), `python3 -I -m unittest discover -s scripts/field -p 'test_*.py' 2>&1 | tail -3`, `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm test 2>&1 | tail -6` (audit: 530 tests in 48 files). Paste the three results into the PR description. — `openspec/changes/extend-recording-format-provenance/tasks.md:6`
- (Lokal: macOS/Xcode) 1.2 Capture replay baselines of all existing recordings: for every `*.jsonl` in `swift/indooro-EinkaeuferFinal/NavigationFixtures/` and `tools/beacon-lab/samples/`, store the `REPLAY` summary lines of the existing replay tests (the `FieldExportTests`/`NavigationReplayTests` output) and the Lab import counts (`npm test -- src/data/samples.test.ts`). Save as `recording/conformance/baseline-replay.txt` in the PR only (not committed) and compare in task 9.2. — `openspec/changes/extend-recording-format-provenance/tasks.md:12`
- (Lokal: macOS/Xcode) 3.6b Run `(cd swift/indooro-EinkaeuferFinal && swift test --filter IndooroPositioningCompareTests)`; the Apple-only root package cannot be built on Linux, so the Swift comparison edits of 3.6 (including the `kind: continuous` filter and the `recordingOrigin` tests) are unverified until then. — `openspec/changes/extend-recording-format-provenance/tasks.md:34`
- (Lokal: macOS/Xcode) 4.3b Compile check of the root package and the app: `(cd swift/indooro-EinkaeuferFinal && swift build --build-tests)` and `xcodebuild build` from 7.1 (not buildable on Linux: `IndooroPositioning` is Apple-only). — `openspec/changes/extend-recording-format-provenance/tasks.md:41`
- (Lokal: macOS/Xcode) 4.5 Run the full `IndooroKit` suite and the root package suite : counts equal to 0.4 plus the new tests, 0 failures; compare replay lines with 1.2. — `openspec/changes/extend-recording-format-provenance/tasks.md:43`
- (Lokal: macOS/Xcode) 7.1 Switch `RecordingMetadata.schema` to `"indooro-recording/3"` and make `RecordingMetadata.sessionRecord` set `origin = .measured`, `receiver = nil`; update `RecordingMetadataTests` (schema string, origin, round trip, no `source`), `NavigationRecorder` doc comments. Run `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test)`, `(cd swift/indooro-EinkaeuferFinal && swift test)` and `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator'`. — `openspec/changes/extend-recording-format-provenance/tasks.md:60`
- (Gerät: iPhone + Beacons) 7.2 Run a DEBUG build on an iPhone, record 2 minutes with scenario S1, role evaluation, one marker and one sync mark, export the file, then run `python3 -I scripts/field/check_recording_anonymized.py <file>` (exit 0), `scripts/field/analyze_walk.sh` on it, and import it in the Lab (origin shows `ECHTDATEN`). Attach the checker output, the first line of the file and the Lab screenshot to the PR; do not commit the recording. — `openspec/changes/extend-recording-format-provenance/tasks.md:61`
- (Mensch: Team) 7.3 Confirm the merge date of 7.1 is not within a field day and that the laptops used for evaluation have this change merged (design D7). — `openspec/changes/extend-recording-format-provenance/tasks.md:62`
- (Lokal: macOS/Xcode) 9.2 Run the two `swift test` commands and `xcodebuild build` from 7.1, and `diff -u` the replay lines captured with 1.2 against the baseline. — `openspec/changes/extend-recording-format-provenance/tasks.md:73`

### add-positioning-strategy-interface (EP-05, merged into eng/integration)

- (Lokal: macOS/Xcode) 0.2 Record baselines: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (on Linux and, if available, on macOS), root package `cd swift/indooro-EinkaeuferFinal && swift test 2>&1 | tail -5` `(Lokal: macOS/Xcode)`, `python3 -I -m unittest discover -s scripts/field -p 'test_*.py' 2>&1 | tail -3`. Paste the numbers into the PR description; the root count must later drop by exactly the tests of `IndooroPositioningCompareTests`. — `openspec/changes/add-positioning-strategy-interface/tasks.md:4`
- (Lokal: macOS/Xcode) 1.3 Record the files on unchanged `eng/integration`: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && UPDATE_GOLDEN=1 swift test --filter GoldenTraceTests` (golden files must come from macOS; a Linux-generated file is not allowed). Commit `NavigationFixtures/golden/*.golden.jsonl` and the tests in ONE commit "test: golden traces of the current pipeline" and run `swift test --filter GoldenTraceTests` again without the variable (must pass, twice in separate processes). — `openspec/changes/add-positioning-strategy-interface/tasks.md:13`
- (Lokal: macOS/Xcode) 3.5 Run on macOS : `swift test --filter GoldenTraceTests` (must be bit-identical, no `UPDATE_GOLDEN`), then `swift test` in both `Packages/IndooroKit` and the root Swift package. On Linux run `swift test --filter GoldenTraceTests` in IndooroKit within policy. If a golden differs, fix the strategy, never the golden (design D9). — `openspec/changes/add-positioning-strategy-interface/tasks.md:28`
- (Lokal: macOS/Xcode) 5.5 Run `(cd swift/indooro-EinkaeuferFinal && swift test)` and record the new count (old count minus the removed tests; list the removed tests by name in the PR). — `openspec/changes/add-positioning-strategy-interface/tasks.md:51`
- (Lokal: macOS/Xcode) 6.1 Re-read `BeaconManager.swift` at the updated `eng/integration` (it may have changed through #226 and EP-04) and list every use of `rssiSamples`, `measurementStore`, `positioningPipeline` in the PR description before editing. — `openspec/changes/add-positioning-strategy-interface/tasks.md:58`
- (Lokal: macOS/Xcode) 6.2 Replace the three members by `positioningStrategy: (any PositionEstimating)?` created in `rebuildNavigationPipeline` through `PositioningStrategyRegistry.make` with the injected long-lived store (design D4), `reconfigure` on later rebuilds; feed `recordBeaconSample` and the ranging callback via `observe`; replace the pipeline `tick` by `estimate(at:)` and map `PositionEstimate` to the existing `publish`; `calibrate`, `clearBeaconMeasurements` via the interface; `refreshBeaconUI` via `beaconReadings(at:)`. Keep every `NavigationRecorder.shared.record*` call where it is. — `openspec/changes/add-positioning-strategy-interface/tasks.md:59`
- (Lokal: macOS/Xcode) 6.3 Add `AppEnvironment.positioningStrategyID` (Info.plist key `IndooroPositioningStrategy`, DEBUG environment `INDOORO_POSITIONING_STRATEGY`, design D5) with a test in `MCindooroAppTests/AppEnvironmentTests.swift` or the root `IndooroPilotSupportTests` (whichever already covers `AppEnvironment`); unknown value logs once and falls back. — `openspec/changes/add-positioning-strategy-interface/tasks.md:60`
- (Lokal: macOS/Xcode) 6.4 Run `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test)`, `(cd swift/indooro-EinkaeuferFinal && swift test)` and `xcodebuild -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16' -skipPackagePluginValidation test`. Attach all results to the wiring PR. — `openspec/changes/add-positioning-strategy-interface/tasks.md:61`
- (Gerät: iPhone + Beacons) 6.5 Walk the test room (same route and scenario S1 or S2) once with a build of `eng/integration` before this PR and once with this PR, DEBUG build, recording on; replay both with `indooro-replay`; attach both `comparison.txt` and the debug beacon list screenshots; the figures (median, P90, outage rate, jump rate) must be within the spread of two walks of the old build (if only one old walk exists, record a second one). Do not commit the recordings. — `openspec/changes/add-positioning-strategy-interface/tasks.md:62`
- (Mensch: Team) 6.6 Confirm that the default strategy is unchanged on the device and approve merging the wiring PR outside a field day. (Mensch: Team-Entscheid) Task 9.7 of `modernize-ios-client-architecture` still requires on-device evidence of input-delivery and timing parity between the old and new radio paths, plus switching store detection and layout loading, before deleting `BeaconManager`. The team must agree how to collect and accept that evidence. N-strategy replay compares estimator outputs from the same delivered inputs. — `openspec/changes/add-positioning-strategy-interface/tasks.md:63`
- (Lokal: macOS/Xcode) 7.2 Run `swift test --filter GoldenTraceTests` in `Packages/IndooroKit` for bit-identical traces, both package suites with `swift test` as in 6.4, and `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation`. — `openspec/changes/add-positioning-strategy-interface/tasks.md:68`

### add-simulation-lab-core (EP-08, merged into eng/integration)

- (Mensch: team) 8.4 Review the parameter classification in `docs/MODEL.md`; decide whether the first real recording from the field day is used to check the `accuracy` emulation (see design Open Questions). — `openspec/changes/add-simulation-lab-core/tasks.md:61`

### add-positioning-benchmark-harness (EP-09, merged into eng/integration)

- (Mensch: team) 6.2 Review the first report together: provisional tolerances, `jumpSpeedMps`, headline definition, and whether the audit banner is understandable; record decisions in the PR. — `openspec/changes/add-positioning-benchmark-harness/tasks.md:52`

### import-external-ble-datasets (EP-10, merged into eng/integration)

- (Mensch or network session) 1.4 Download each dataset once with the fetcher of section 2, compute SHA-256, compare with the MD5 from `https://zenodo.org/api/records/<id>` (`files[].checksum`) for UJI and Pascacio, write the pins into `registry.json` (member manifest hash for Pascacio, licence-file hashes for all three), commit. If no network is available, leave the pins null and record that `fetch` is blocked with `E_CHECKSUM_UNPINNED`. — `openspec/changes/import-external-ble-datasets/tasks.md:14`
- (Gerät/Netz: any session with network) 2.5 Run `simlab dataset fetch uji-ble-db`, `uci-ibeacon-waldo`, `pascacio-ble-range` once; run `verify`; note sizes and runtimes in the PR description; do not commit the data. — `openspec/changes/import-external-ble-datasets/tasks.md:22`
- (Lokal or network session) 3.6 With the real data present: run `simlab dataset convert uji-ble-db`, confirm 58 units (24 + 34 points times phones), check the id decoding against `Readme.txt` in the archive, confirm all recordings validate against the schema, and note unit counts and rasterisation fidelity in the PR. — `openspec/changes/import-external-ble-datasets/tasks.md:31`
- (Mensch: team, optional) 3.7 Transcribe beacon and cell coordinates of UCI Waldo from `iBeacon_Layout.jpg` into `research-data/external/uci-ibeacon-waldo/geometry.json`; then run `convert` again. Not required for merging this change. — `openspec/changes/import-external-ble-datasets/tasks.md:32`
- (Lokal or network session) 4.5 Run the three calibration reports on the real data; paste the UJI comparison table into the PR description and list the rows marked `outside` as input for a separate reviewed parameter edit. — `openspec/changes/import-external-ble-datasets/tasks.md:40`
- (Lokal or Linux with Swift) 5.3 Run the mode on the converted UJI evaluation units with the real `indooro-replay`, record runtime per unit and strategy, and the resulting table in the PR; if runtime exceeds 20 minutes for 24 units x strategies, open a request for a batch flag. — `openspec/changes/import-external-ble-datasets/tasks.md:46`

### extend-positioning-lab-for-benchmarks (EP-11, merged into eng/integration)

- (Mensch: team member) 6.2 Open the built Lab, import the sample result and the sample run, and check that the provenance bar and the callouts are understandable; note findings in the PR. — `openspec/changes/extend-positioning-lab-for-benchmarks/tasks.md:51`

### add-layout-reachability-validation (EP-12, merged into eng/integration, PR #289)

- (Lokal: macOS/Xcode) 0.1b Swift derivation passes the vectors (Swift adoption of the spatial model is owned by EP-04/EP-06, see backlog lane notes). — `openspec/changes/add-layout-reachability-validation/tasks.md:5`
- (Lokal: macOS/Xcode) 0.6 Record the iOS entrance-to-shelf results on the shared vectors and require the new validator to agree. Report any mismatch before enabling enforcement. — `openspec/changes/add-layout-reachability-validation/tasks.md:10`
- (Lokal: Docker) 4.3 Run `scripts/ops/full_run/run_full_local.sh` locally (needs Docker; ) or the equivalent test slice; the synthetic market must stay GREEN or the PR must explain the new findings. Adjust `StoreOnboardingFullRunIT` expectations only for confirmed, fixed layout issues. — `openspec/changes/add-layout-reachability-validation/tasks.md:39`
- (Lokal: macOS/Xcode) 6.1 Locate the target/stop card view with `grep -rn "Regal" swift/indooro-EinkaeuferFinal/indooroApp/Views` and the code path that clears the route target in `NavigationSessionCore.swift`; record the exact files in the PR. — `openspec/changes/add-layout-reachability-validation/tasks.md:53`
- (Lokal: macOS/Xcode) 6.2 Remove the `#if DEBUG` guard around `unreachableShelves` in `BeaconManager.rebuildNavigationPipeline`; store the unreachable ids in the session state; keep the debug log line in DEBUG only. — `openspec/changes/add-layout-reachability-validation/tasks.md:54`
- (Lokal: macOS/Xcode) 6.3 Show "Kein Weg zu diesem Regal" and clear the route for such targets; add a unit test in `UnreachableShelfTests.swift` style and a SwiftUI preview or UI test with the enclosed-shelf fixture. — `openspec/changes/add-layout-reachability-validation/tasks.md:55`
- (Lokal: macOS/Xcode) 6.4 `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and the Xcode scheme tests; confirm no new strict-concurrency warnings. — `openspec/changes/add-layout-reachability-validation/tasks.md:56`

- Note: pre-existing Playwright timing flake `admin-ui/tests/browser/page-states.spec.ts:29` (passes alone).

### add-floorplan-vector-import (EP-13, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.5 Ask the team whether the optional PDF stage (section 7) and the dependency `pdfjs-dist` are wanted; record the answer in `design.md` Open Questions. Sections 1 to 6 do not wait for it. — `openspec/changes/add-floorplan-vector-import/tasks.md:7`
- (Mensch: Team besorgt einen echten Plan als SVG, oder als Vektor-PDF wenn Abschnitt 7 umgesetzt ist) 8.1 Import it locally, record the number of proposals per kind, the accepted share and the time to a usable draft in the PR description; do not generalise from one plan. — `openspec/changes/add-floorplan-vector-import/tasks.md:61`

### add-catalog-import-sessions (EP-15, merged into eng/integration, PR #288)

- (Mensch: Team-Entscheid) 0.4 Ask the team: default of `indooro.catalog.layout-code-validation` (`enforce` proposed) and whether real retailer article numbers fit an integer id; record answers in `design.md` Open Questions. Neither blocks the implementation. — `openspec/changes/add-catalog-import-sessions/tasks.md:6`
- (Lokal: Docker) 6.4 Extend `scripts/ops/full_run/run_full_local.sh` payload with a re-import step and run it once; note the result in the PR. — `openspec/changes/add-catalog-import-sessions/tasks.md:49`
- (Mensch) 8.4 First import of a real retailer file through the session path when the data exists; record rejected-row reasons and the time needed in the PR. — `openspec/changes/add-catalog-import-sessions/tasks.md:62`

- Note: legacy `POST /api/products/bulk` and product indexing now return 409 `STORE_LOCKED` while an import session applies (writer lock, in-process only).
- (Mensch, TD-7) Flyway: this change uses `V21__catalog_import_sessions.sql`; re-check numbering when bringing `eng/integration` to `main`. CI `backend` job now has a Postgres 16 service. (Manual note from the previous file.)

### evaluate-beacon-plans-by-simulation (EP-17, merged into eng/integration)

- (Mensch: team) 6.2 Review the report wording ("Modellprognose, keine Messung", remaining field checks, limits) with the person who talks to the store contact; record edits. — `openspec/changes/evaluate-beacon-plans-by-simulation/tasks.md:47`

### add-catalog-stable-product-key (EP-21, merged into eng/integration)

- (Mensch: Team-Entscheid) 8.2 Answer the open questions in `design.md` (retailer key type, check-digit strictness) before the first real retailer file is imported. — `openspec/changes/add-catalog-stable-product-key/tasks.md:54`

### add-motion-simulation-for-pdr (EP-27, merged into eng/integration)

- (Lokal: macOS/Xcode) 6.3 Replay one generated file (`motion-straight`, seed 1) with the Swift replay once with `motionAided` off and once on, to confirm the app decodes the lines; do not report accuracy as a result, the data is `simulated` and the flag stays off. — `openspec/changes/add-motion-simulation-for-pdr/tasks.md:45`
- (Mensch: team) 6.4 Decide open question 1 (which real recordings calibrate latency, batching and compass accuracy) and check the parameter table in `docs/MODEL.md`. — `openspec/changes/add-motion-simulation-for-pdr/tasks.md:46`

### add-crowd-and-body-shadowing-simulation (EP-59, merged into eng/integration)

- (Mensch: Team) 6.4 Check the parameter table in `docs/MODEL.md` and decide open questions 1 and 2 of `design.md` (AR(1) retirement; density values for the pilot store). — `openspec/changes/add-crowd-and-body-shadowing-simulation/tasks.md:50`

### extend-ci-test-coverage (EP-28, merged into eng/integration)

- (Mensch: open the PR on GitHub and confirm that the jobs `python-scripts`, `legacy-admin-node`, `test-inventory` and the new artifacts appear and are green; decide about required checks, open question 3.) 5.5 — `openspec/changes/extend-ci-test-coverage/tasks.md:45`

### add-admin-ui-e2e-suite (EP-56, merged into eng/integration)

- (Lokal: Docker oder PostgreSQL 16) 0.3 Start PostgreSQL 16 and OpenSearch 2.9 locally (`docker run --rm -p 127.0.0.1:5433:5432 -e POSTGRES_DB=indooro -e POSTGRES_USER=indooro -e POSTGRES_PASSWORD=e2e-only postgres:16`, OpenSearch as in `docker-compose.yml` service `opensearch`). Without Docker only groups 1, 2 and the typecheck/lint steps of group 6 can run; the real-backend tasks stay open. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:5`
- (Lokal: Docker oder PostgreSQL 16) 0.4 Spike: build the bundle and jar (`cd admin-ui && npm run package:candidate`, `cd backend/indooro_server && mvn -B package -DskipTests`), start the jar with the environment of design decision 3 and a manual mock provider (group 1 code), then `curl -H "Authorization: Bearer <token>" http://127.0.0.1:8089/api/admin/me` returns 200 with role `admin`, and `curl` of `/admin/next/` with the header returns 200 HTML. If the HTML answer is a redirect, use the `context.route` fallback of design decision 2 and write that into `support/auth.ts`. If bearer tokens are rejected for another reason, stop and record an open question (do not change `application.properties`). — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:6`
- (Lokal: Docker oder PostgreSQL 16) 3.1 `tests/e2e/store-setup.spec.ts`: admin creates a store through `/admin/next/stores/new/` (locators as `tests/browser/store-create.spec.ts`), asserts the detail page and the "Einrichtung" checklist (`section` role region, step `store` done), read-back via `getStore`; store-manager context: "Zugriff verweigert" and `POST /api/stores` 403. `cd admin-ui && npx playwright test -c playwright.e2e.config.ts --project=e2e store-setup`. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:24`
- (Lokal: Docker oder PostgreSQL 16) 3.4 `tests/e2e/catalog-import.spec.ts` (project `e2e-catalog`): store by API, `/admin/next/products/`, select the store, upload a generated CSV with 3 rows (header from `admin-ui/src/catalogCsv.ts`) via `setInputFiles` on `#product-csv-file`, click "Produkte importieren", assert the "Importergebnis" region reports 3, `listProducts` (`/api/admin/products`) returns 3. `npx playwright test -c playwright.e2e.config.ts --project=e2e-catalog`. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:27`
- (Lokal: Docker oder PostgreSQL 16) 3.5 Run all four twice on the same database with different `E2E_RUN_ID` (scenario "Two runs on one database"); fix any assumption on empty tables. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:28`
- (Mensch: Team) 5.2 Push the branch and confirm the first workflow run is green in GitHub Actions; record the run time in the PR text and decide open questions 1 and 2 of design.md. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:39`
- (Lokal: Docker oder PostgreSQL 16) 6.3 `cd admin-ui && npm run test:e2e` green with PostgreSQL and OpenSearch running; then `E2E_DB_HOST=db.example.org npm run test:e2e` exits non-zero before the backend starts. — `openspec/changes/add-admin-ui-e2e-suite/tasks.md:45`

### add-layout-save-concurrency-and-history (EP-20, merged into eng/integration)

- (Mensch: team answers open questions 1 to 4 of `design.md`; none blocks the implementation.) 6.5 — `openspec/changes/add-layout-save-concurrency-and-history/tasks.md:43`

### add-positioning-lab-headless-cli (EP-29, merged into eng/integration)

- (Mensch: first real campaign evaluation with the CLI is not part of this change.) 4.5 Open the PR against `eng/integration`; tick tasks only for what was run. — `openspec/changes/add-positioning-lab-headless-cli/tasks.md:42`

### optimize-shopping-route-order (EP-38, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.3 Optional: compare the vector cases without checkout with `TourPlanner` on the same grid (tie-break by title differs; use equal titles); report differences in the PR. Not needed for merge. — `openspec/changes/optimize-shopping-route-order/tasks.md:41`
- (Mensch: Team-Entscheid) 5.4 Answer the open questions 1, 2, 4 and 5 of design.md; record the decision in the PR. — `openspec/changes/optimize-shopping-route-order/tasks.md:42`

### add-offline-store-package (EP-41, merged into eng/integration)

- (Mensch: Team) 7.4 Answer the open questions in `design.md` (released rule, offline store detection directory, cache time to live, GET rate limit, 10 000 product limit against the pilot store) before the Swift client change starts. — `openspec/changes/add-offline-store-package/tasks.md:49`

### add-privacy-and-retention-controls (EP-47, merged into eng/integration)

- (Mensch: Team) 5.4 Review the rows for device, field, lab and backup stores (not machine-checked) and fill the legal columns after TD-15. — `openspec/changes/add-privacy-and-retention-controls/tasks.md:43`
- (Mensch: Team) 6.4 Decide TD-15 (legal wording, periods of the opt-in steps) before any opt-in step is enabled in a real environment; the code ships with both off. — `openspec/changes/add-privacy-and-retention-controls/tasks.md:50`

### improve-product-search-relevance (EP-42, merged into eng/integration)

- (Mensch: Team) 7.2 Answer the open questions in `design.md` (real shopper queries, ownership of the word lists, category boost). — `openspec/changes/improve-product-search-relevance/tasks.md:56`
- (Mensch: Betrieb) 7.3 Run reindex and activate on the pilot system after merge; not part of this change's verification. — `openspec/changes/improve-product-search-relevance/tasks.md:57`

### add-backend-observability (EP-51, merged into eng/integration)

- (Lokal: Docker) 7.4 Manual local check ( for the compose Keycloak): start the backend, `curl -i` shows `X-Request-Id`, the console line carries the id, `LOG_JSON=true` prints JSON with `mdc.requestId`, `/q/metrics` with an admin token lists the three custom meters after provoking a 429. — `openspec/changes/add-backend-observability/tasks.md:53`

### unify-api-error-model (EP-50, merged into eng/integration)

- (Lokal: Docker) 5.4 Manual proof in the PR description (local backend, only if the stack is started): `curl -s -H 'Accept: application/problem+json' -i localhost:8080/api/mobile/recipes/00000000-0000-0000-0000-000000000000` shows `application/problem+json`, `code` `NOT_FOUND` and the old `error`. — `openspec/changes/unify-api-error-model/tasks.md:44`

### compare-positioning-technologies-study (EP-63, merged into eng/integration)

- (Mensch: literature access) 6.1 Close `source needed` cells: read the primary sources, add them first to a literature note under `docs/engineering/research/` with their evidence status, then add a reference row and tag in the study. A cell may only change from `source needed` to a tag together with such a note. — `openspec/changes/compare-positioning-technologies-study/tasks.md:43`
- (Mensch: team) 6.2 Decide the open questions of `design.md` (CI wiring, whether AD-2 "Rejected for now" is revisited, owner of the gaps, German summary). — `openspec/changes/compare-positioning-technologies-study/tasks.md:44`

### add-recording-anonymisation-tool (EP-65, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.4 Replay one shifted and one original synthetic recording with `swift test --filter FieldExportTests/testFieldReplayOfSingleRecording` and compare the metrics (design risk 1). — `openspec/changes/add-recording-anonymisation-tool/tasks.md:37`
- (Mensch: team) 5.5 Answer open questions Q1 to Q3 of `design.md`; no code waits for them. — `openspec/changes/add-recording-anonymisation-tool/tasks.md:38`

### add-synthetic-store-generator (EP-58, merged into eng/integration)

- (Mensch: store operator or team) 4.8 Review the five archetypes for plausibility; record the outcome in `STOREGEN.md` under "Review status". Not required for merge; do not tick without a named reviewer. — `openspec/changes/add-synthetic-store-generator/tasks.md:43`

### add-demo-store-seed (EP-72, merged into eng/integration)

- (Mensch: Team) 5.4 Answer the open questions in design.md. — `openspec/changes/add-demo-store-seed/tasks.md:34`

### add-local-dev-stack (EP-71, merged into eng/integration)

- (Lokal: Docker) 5.1 On a machine with Docker, JDK 21 and Python 3: `scripts/dev/stack.sh up`, `scripts/dev/stack.sh backend` in a second terminal, `scripts/dev/stack.sh seed` twice, `scripts/dev/stack.sh status`, log in to the admin UI (URL as in `docs/admin-rebuild/LIVE_STACK.md`) as the demo admin with the generated password from `.env`, `scripts/dev/stack.sh down`, `up` again and check the seeded store is still there, `scripts/dev/stack.sh reset --yes`. Record the observed result in the PR; do not claim it from Linux CI. — `openspec/changes/add-local-dev-stack/tasks.md:35`
- (Mensch: Team) 5.2 Decide the open questions 1 to 4 of the design. — `openspec/changes/add-local-dev-stack/tasks.md:36`

### harden-field-scripts (EP-64, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.3 Run the unchanged tools on the committed fixture: `scripts/field/analyze_walk.sh` needs Swift, so only on macOS : run `scripts/field/analyze_walk.sh swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl --layout swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json` and confirm the report has no "Aufnahmequalitaet" section and the numbers equal the run before this change. — `openspec/changes/harden-field-scripts/tasks.md:39`
- (Mensch: Team) 5.4 Answer open questions Q1 to Q3 of design.md after the first real recordings exist; until then limits stay provisional. — `openspec/changes/harden-field-scripts/tasks.md:40`

### add-contract-compatibility-check (EP-67, merged into eng/integration)

- (Lokal: Docker) 4.3 On a machine with a Docker daemon: `npm run contract:breaking -- --base-ref origin/main` exits `0` or `2` (not `3`), and with a ledger entry removed from the working tree the corresponding finding appears. Record the exit code and the first lines of output in the PR description. — `openspec/changes/add-contract-compatibility-check/tasks.md:31`
- (Mensch: first GitHub run) 4.4 Open the pull request and confirm the job `contract` step "Breaking-change check against the target branch" runs `npm run contract:breaking`, pulls the pinned image, and the annotations appear (`::error`/`::warning`). A red result caused by a ledger line that the pinned `oasdiff` now words differently is a finding for this change, not for the contract. — `openspec/changes/add-contract-compatibility-check/tasks.md:32`

### add-backend-integration-tests-with-postgres-in-ci (EP-86, merged into eng/integration)

- (Mensch: open the PR against the target branch of CI (a pull request to `main` or a manual run) and confirm that the step `Check that integration tests ran` is green and the artifact `backend-failsafe-reports` contains reports of the two ITs; decide about required checks, open question 2.) 4.5 — `openspec/changes/add-backend-integration-tests-with-postgres-in-ci/tasks.md:33`

### make-backend-tests-port-safe (EP-92, merged into eng/integration)

- (Lokal: Docker) 6.1 proof of the claim: start a listener on 8081 (`python3 -c "import socket,time; s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(('127.0.0.1', 8081)); s.listen(); time.sleep(600)"` in a second shell), then run `mvn -B test -Dtest=CorsPolicyTest` and `-Dtest=OpenAiRankingClientTimeoutTest` without any `-D` flag: both green. Record in the PR. Not ticked (tagged Lokal): the full `mvn verify` of 6.3 ran with a listener on 127.0.0.1:8081 and no `-D` flag, green; the single-class runs of 6.1 were not done separately. — `openspec/changes/make-backend-tests-port-safe/tasks.md:39`
- (Lokal: Docker) 6.2 Two full runs at the same time: `/tmp/claude-0/heavy.sh` is a two-slot lock, so run `cd backend/indooro_server && mvn -B verify > /tmp/claude-0/ep92-a.log 2>&1` and the same into `-b.log` from a second worktree started within one minute of the first, each with its own Postgres on a free `DB_PORT` and OpenSearch on a free `STORE_ISOLATION_OPENSEARCH_PORT`. Neither log contains "already bound" or "Address already in use"; both end with the same test counts as a single run (record the counts). If Docker or the slots are not available, run the single `mvn -B verify` and list 6.2 as . Not done: only one full run (see 6.1); two concurrent full runs were not tried on the shared machine. — `openspec/changes/make-backend-tests-port-safe/tasks.md:40`

### accept-readiness-enum-additions-in-contract-ledger (EP-97, merged into eng/integration)

- (Lokal: Docker) 2.1 `npm run contract:breaking:suggest -- --base-ref origin/main` prints exactly the seven lines of task 0.3 (exit `2`). Paste the output into the PR. Compare it byte for byte with the lines of group 3 before committing them. — in der Cloud mit Docker ausgeführt (PR #402); Kästchen offen, weil mit `(Lokal: Docker)` markiert (Kurskontrolle 2026-12-06). — `openspec/changes/accept-readiness-enum-additions-in-contract-ledger/tasks.md:17`
- (Lokal: Docker) 2.2 Scratch proof for the error enum, outside the repository: copy the contract to a scratch path, append one value after `STORE_REQUIRED` in `ApiErrorResponse.code`, run `node scripts/contract/check-breaking.mjs --suggest-ledger --base-ref origin/eng/integration --head-file <scratch>` and note the line count (270 at planning time) in the PR. Do not commit the scratch copy. — in der Cloud mit Docker ausgeführt (PR #402); Kästchen offen, weil mit `(Lokal: Docker)` markiert (Kurskontrolle 2026-12-06). — `openspec/changes/accept-readiness-enum-additions-in-contract-ledger/tasks.md:18`
- (Lokal: Docker) 3.3 `npm run contract:breaking:static -- --base-ref origin/eng/integration` exits `0` (R3: the new block is new). `npm run contract:breaking -- --base-ref origin/main` exits `0`; paste the last lines of the output into the PR. With one of the seven entries removed from a scratch copy of the ledger (`--head-ledger <copy>`), the same command exits `2`. — in der Cloud mit Docker ausgeführt (PR #402); Kästchen offen, weil mit `(Lokal: Docker)` markiert (Kurskontrolle 2026-12-06). — `openspec/changes/accept-readiness-enum-additions-in-contract-ledger/tasks.md:24`
- (Mensch: approve the acceptance) 3.4 In the pull request a team member confirms: only admin-ui and the legacy admin scripts read `GET /api/stores/{storeId}/readiness` (the legacy scripts `backend/indooro_server/src/main/resources/META-INF/resources/admin/core.js` and `app.js` are checked for unknown-code handling), the marker names the right reference (design open question 1), and the block may go to `main` with the release. Not ticked by the routine. — `openspec/changes/accept-readiness-enum-additions-in-contract-ledger/tasks.md:25`

## Merged changes without open tagged tasks

unify-ble-channel-model (EP-25)
add-simulation-sensitivity-studies (EP-26)
fix-engineering-doc-drift (EP-30)
add-backend-property-tests (EP-68)
fix-pdf-export-long-product-ids (EP-99)

## Added 2026-12-06 16:35 UTC by the orchestrator run (session_01HmikhSU26Uc3a8YjPjnd1i)

- **EP-55 improve-admin-ui-accessibility, PR #376 (Mensch: Baselines prüfen):** CI run 47671858817 (head 3bd881de): functional+a11y 436/0, but 6 visual screenshots differ beyond the 11 already red on eng/integration: dashboard (390x844, 768x1024, 1440x900, dark 390, dark 1440) and store-detail 390x844. The cloud session cannot download CI artifacts (blob storage host blocked by the egress policy), so the routine could not inspect them. Step: open the `admin-ui-playwright` artifact of that run, compare expected/actual/diff; if intended (a11y focus/heading/layout fixes of EP-55), commit the CI actual images as new baselines in #376 and merge; otherwise report the regression. EP-82 waits on EP-55.
- **EP-06 gridBayes (TD-18) and EP-07 aisle confidence (TD-19):** team decisions in backlog.yaml; both PRs (#427, #429) stay draft.
- **EP-48 add-admin-audit-log, PR #371 (Mensch: Baselines prüfen, task 6.4):** CI functional+a11y green (449); 3 store-detail screenshots (390x844, 768x1024, 1440x900) are taller because of the new audit section (width overflow fixed: 390 px). Same step as EP-55: inspect the `admin-ui-playwright` artifact, commit the CI actual images as baselines in #371 if intended, then merge.
- **Process (team decision proposed):** the cloud routine cannot download Actions artifacts (blob host blocked by the egress policy), so every intended visual change waits for a human. Options: allow `*.blob.core.windows.net` for the routine environment, or let the admin-ui-browser job commit the actual/diff PNGs of failing visual tests to an `eng/visual-diffs/<pr>` branch.
- **EP-66 add-beacon-inventory-import, PR #385 (Mensch: Baselines prüfen):** CI functional+a11y green (426); 4 beacons screenshots differ (768x1024 and 1440x900, beacons and beacons empty) from the new "CSV-Import" toolbar button (5.2). Same step: inspect artifact of run 47676476177, commit CI actual images as baselines in #385 if intended, merge.
- **eng/integration visual baseline drift (Mensch: Baselines prüfen):** the `admin-ui-browser` visual project has 11 failures on every branch since before 18:00Z on 2026-12-06 (seen on runs for a37ac6f5, 117a4f93, 92551cfa, e4ecf09b): `products` and `products empty` (390x844, 768x1024, 1440x900) and `layout-editor` (390x844, 768x1024, 1440x900, dark 390, dark 1440). The pages are taller than the baseline (products 390: 1586 -> 1925 px, layout-editor 390: 4272 -> 6107 px), so this looks like intended new sections from merged changes, not rendering noise. Step: open the `admin-ui-playwright` artifact of a recent eng/integration-based run (e.g. job 146237672466), compare expected/actual/diff; if intended, commit the CI actual images as new baselines in one PR against eng/integration; otherwise report the regression. Until then every PR's visual result is read as "only the 11 pre-existing", which can hide a new regression on these two screens.
