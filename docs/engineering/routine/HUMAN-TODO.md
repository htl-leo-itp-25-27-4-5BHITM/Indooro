# Open tasks for humans

> **2026-12-12: superseded.** This list is no longer regenerated. The current list of open and unverified tasks is generated: `docs/agents/generated/open-tasks.md`.

Maintained by the routine. Open tasks (`- [ ]`) tagged `(Lokal: …)`, `(Gerät: …)`, `(Geraet: …)` or `(Mensch: …)` in `openspec/changes/<id>/tasks.md` of every change whose status in `docs/engineering/backlog.yaml` is `merged` or `merged-open-human-tasks`. `file:line` points at the source line; the file is regenerated from those sources.

## Summary by kind

| Kind | Open tasks | Changes |
|---|---|---|
| macOS/Xcode runs | 97 | port-navigation-core-to-linux, extend-recording-format-provenance, fix-positioning-pipeline-defects, add-positioning-strategy-interface, add-layout-reachability-validation, add-editor-route-preview, add-motion-simulation-for-pdr, optimize-shopping-route-order, add-device-rssi-offset-calibration, add-guidance-instructions-model, add-ios-guidance-banner-ui, add-shopper-list-refresh-by-ids, add-offers-and-promotion-placements, add-recording-anonymisation-tool, add-store-entrance-detection, harden-field-scripts, add-swift-core-property-and-fuzz-tests, add-ios-offline-store-package-client, add-ios-offer-stop-in-route, evaluate-continuous-truth-in-positioning-lab, add-swift-spatial-conformance-runner, ignore-layout-elements-without-coordinates, fix-recording-marker-combining-scalars, ignore-non-positive-element-sizes-in-ios-graph, fix-layout-decoding-number-overflow, bound-code-built-element-geometry-in-ios-graph, stabilize-ios-store-card-opening-in-ui-tests |
| Device/beacon runs | 11 | extend-recording-format-provenance, fix-positioning-pipeline-defects, add-positioning-strategy-interface, import-external-ble-datasets, add-device-rssi-offset-calibration, add-guidance-instructions-model, add-ios-guidance-banner-ui, add-beacon-placement-optimizer, add-store-entrance-detection, add-ios-offline-store-package-client, add-ios-offer-stop-in-route |
| Docker/local runs | 15 | import-external-ble-datasets, add-catalog-import-sessions, add-admin-ui-e2e-suite, add-product-availability-and-relocation, add-backend-observability, add-admin-audit-log, add-local-dev-stack, make-backend-tests-port-safe, strip-punctuation-before-compound-split |
| Team decisions / other human tasks | 121 | extend-recording-format-provenance, fix-positioning-pipeline-defects, add-positioning-strategy-interface, add-simulation-lab-core, add-positioning-benchmark-harness, import-external-ble-datasets, extend-positioning-lab-for-benchmarks, add-floorplan-vector-import, add-catalog-import-sessions, evaluate-beacon-plans-by-simulation, add-editor-bulk-editing-and-templates, add-editor-route-preview, add-editor-undo-redo-and-autosave, add-catalog-stable-product-key, add-belegplan-pdf-catalog-import, add-layout-underlay-calibration, add-motion-simulation-for-pdr, add-crowd-and-body-shadowing-simulation, extend-ci-test-coverage, add-admin-ui-e2e-suite, add-layout-save-concurrency-and-history, add-layout-publish-workflow, add-positioning-lab-headless-cli, optimize-shopping-route-order, add-device-rssi-offset-calibration, add-offline-store-package, add-guidance-instructions-model, add-ios-guidance-banner-ui, add-privacy-and-retention-controls, improve-product-search-relevance, add-product-availability-and-relocation, add-shopper-list-refresh-by-ids, add-offers-and-promotion-placements, add-admin-audit-log, unify-api-error-model, add-store-staff-roles, add-benchmark-report-generator, add-beacon-plan-review-ui, compare-positioning-technologies-study, improve-admin-ui-accessibility, add-beacon-inventory-import, add-recording-anonymisation-tool, add-synthetic-store-generator, add-beacon-placement-optimizer, add-demo-store-seed, add-store-entrance-detection, add-local-dev-stack, harden-field-scripts, add-contract-compatibility-check, add-routing-and-search-performance-benchmarks, add-ios-offline-store-package-client, split-admin-ui-bundle-by-route, wire-generated-store-families-into-benchmark-corpus, add-ios-offer-stop-in-route, add-backend-integration-tests-with-postgres-in-ci, make-backend-tests-port-safe, accept-readiness-enum-additions-in-contract-ledger, bound-pdf-parsing-time-and-memory, extend-pdf-decoded-size-guard-to-patterns-and-type3, improve-search-compound-query-matching, fix-layout-decoding-number-overflow, complete-compound-word-list-for-common-products, extract-search-quality-availability-decision, lazy-load-store-only-editor-panels, add-read-only-editor-mode-for-viewers, record-replay-binary-provenance, add-layout-version-retention, consolidate-backend-test-service-reachability-probes, fix-no-truth-warning-for-continuous-only-recordings, make-aisle-label-at-total-for-non-finite-input, label-lab-aisle-figure-in-csv-export, make-runaway-pdf-parse-threads-visible, add-ci-gates-for-simulated-outputs, stabilize-ios-store-card-opening-in-ui-tests, limit-admin-ui-route-js-in-bundle-budget, add-net-of-initial-route-js-to-bundle-budget, hide-unavailable-products-in-offline-store-package, reject-non-finite-figures-in-positioning-verdict, keep-all-run-origins-in-lab-export-and-reimport, reject-same-beacon-placed-twice-under-alias-ids-in-layout-validator |
| **Total** | **244** | |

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

- (Lokal: macOS/Xcode) 0.2 Record the starting state from the audit or by running it: macOS `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` expects 402 tests, 2 skipped, 0 failures; root `cd swift/indooro-EinkaeuferFinal && swift test` expects 144 tests (these two runs are ; in a Linux session copy the numbers from `docs/engineering/audit/01-ios-positioning.md` section 9.1). Capture `swift test --filter NavigationReplayTests | grep "^REPLAY "` in IndooroKit on macOS before editing for the replay diff. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:4`
- (Lokal: macOS/Xcode) 4.1 Edit `Packages/IndooroKit/Package.swift` as in design D3: `coreOnly` flag (`#if os(Linux)` or `Context.environment["INDOORO_CORE_ONLY"] == "1"`), two target/product lists, no external dependency in core-only mode. Check: `INDOORO_CORE_ONLY=1 swift package describe --type json | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted(t['name'] for t in d['targets']))"` lists exactly Models, TestSupport, NavigationTestKit, Navigation, Upsell and the three test targets. for the macOS check, cloud for the Linux check. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:30`
- (Lokal: macOS/Xcode) 4.1b the `INDOORO_CORE_ONLY=1 swift package describe` check on macOS. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:32`
- (Lokal: macOS/Xcode) 5.2 Delete `Tests/IndooroNavigationCoreTests/{SeededRandom,SyntheticWalk,SyntheticRecording,TestLayouts}.swift` and `Tests/IndooroNavigationCoreTests/Resources/layout-demosupermarkt.json`; add the kit as dependency of `IndooroNavigationCoreTests` in the root `Package.swift` (via the `IndooroKit` package product list; add the kit as a library product) and fix `ArrivalSuggestionDetectorTests`/`ShelfMatchingTests` imports. `swift test` in root: 144 tests green. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:40`
- (Lokal: macOS/Xcode) 5.3 Delete `Positioning/Engine/` (12 files). In root `Package.swift` remove `"Positioning/Engine"` from `sources`, add `.product(name: "IndooroPositioning", package: "IndooroKit")` to `IndooroNavigationCore` and the compare test target, add `import IndooroPositioning` in `Positioning/Compare/*` and `Tests/IndooroPositioningCompareTests/*` where compile errors ask for it. `swift test` in root: `IndooroPositioningCompareTests` 26 tests green with unchanged expectations. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:41`
- (Lokal: macOS/Xcode) 6.2 Record the largest observed Linux vs macOS deviation per class (position, confidence, relative metric) using a one-off `swift test --filter NavigationReplayTests` comparison that prints macOS-generated baseline values vs Linux values for `NavigationReplayTests` scenarios; set the tolerances in `TESTING.md` to ten times the observed maximum (not below 1e-6) and replace the provisional starting values. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:48`
- (Lokal: macOS/Xcode) 9.2 `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test && INDOORO_CORE_ONLY=1 swift test)`, `(cd swift/indooro-EinkaeuferFinal && swift test)`, and `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation`; compare `REPLAY` lines with the baseline from 4.2. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:66`
- (Lokal: macOS/Xcode) 9.2a Scenario "Apple build does not compile the shim": confirm in the macOS build log that `SIMDShim.swift` contributes no symbols (`#if !canImport(simd)`), and that `SIMDShimTests` equivalence tests ran. — `openspec/changes/archive/2026-12-12-port-navigation-core-to-linux/tasks.md:67`

- (Mensch: Team) Decide whether `Swift core (Linux)` becomes a required check once the workflow reaches `main`. (Manual item from the previous file, not a tagged task.)

### extend-recording-format-provenance (EP-03, merged into eng/integration)

- (Lokal: macOS/Xcode) 0.4 Record the baselines for the regression guard: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (expected from audit: 402 tests, 2 skipped; plus any tests already in the base), `python3 -I -m unittest discover -s scripts/field -p 'test_*.py' 2>&1 | tail -3`, `cd tools/beacon-lab && npm ci --no-audit --no-fund && npm test 2>&1 | tail -6` (audit: 530 tests in 48 files). Paste the three results into the PR description. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:6`
- (Lokal: macOS/Xcode) 1.2 Capture replay baselines of all existing recordings: for every `*.jsonl` in `swift/indooro-EinkaeuferFinal/NavigationFixtures/` and `tools/beacon-lab/samples/`, store the `REPLAY` summary lines of the existing replay tests (the `FieldExportTests`/`NavigationReplayTests` output) and the Lab import counts (`npm test -- src/data/samples.test.ts`). Save as `recording/conformance/baseline-replay.txt` in the PR only (not committed) and compare in task 9.2. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:12`
- (Lokal: macOS/Xcode) 3.6b Run `(cd swift/indooro-EinkaeuferFinal && swift test --filter IndooroPositioningCompareTests)`; the Apple-only root package cannot be built on Linux, so the Swift comparison edits of 3.6 (including the `kind: continuous` filter and the `recordingOrigin` tests) are unverified until then. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:34`
- (Lokal: macOS/Xcode) 4.3b Compile check of the root package and the app: `(cd swift/indooro-EinkaeuferFinal && swift build --build-tests)` and `xcodebuild build` from 7.1 (not buildable on Linux: `IndooroPositioning` is Apple-only). — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:41`
- (Lokal: macOS/Xcode) 4.5 Run the full `IndooroKit` suite and the root package suite : counts equal to 0.4 plus the new tests, 0 failures; compare replay lines with 1.2. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:43`
- (Lokal: macOS/Xcode) 7.1 Switch `RecordingMetadata.schema` to `"indooro-recording/3"` and make `RecordingMetadata.sessionRecord` set `origin = .measured`, `receiver = nil`; update `RecordingMetadataTests` (schema string, origin, round trip, no `source`), `NavigationRecorder` doc comments. Run `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test)`, `(cd swift/indooro-EinkaeuferFinal && swift test)` and `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator'`. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:60`
- (Gerät: iPhone + Beacons) 7.2 Run a DEBUG build on an iPhone, record 2 minutes with scenario S1, role evaluation, one marker and one sync mark, export the file, then run `python3 -I scripts/field/check_recording_anonymized.py <file>` (exit 0), `scripts/field/analyze_walk.sh` on it, and import it in the Lab (origin shows `ECHTDATEN`). Attach the checker output, the first line of the file and the Lab screenshot to the PR; do not commit the recording. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:61`
- (Mensch: Team) 7.3 Confirm the merge date of 7.1 is not within a field day and that the laptops used for evaluation have this change merged (design D7). — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:62`
- (Lokal: macOS/Xcode) 9.2 Run the two `swift test` commands and `xcodebuild build` from 7.1, and `diff -u` the replay lines captured with 1.2 against the baseline. — `openspec/changes/archive/2026-12-12-extend-recording-format-provenance/tasks.md:73`

### fix-positioning-pipeline-defects (EP-04, merged into eng/integration)

- (Mensch: offen beim Abschluss) 0.5 Before proceeding, confirm `stabilize-ios-navigation-pipeline` is archived. Compare the full blocks (requirement text and scenarios) for `Positioning pipeline parameters have documented defaults`, `RSSI samples are windowed and filtered per beacon`, and `iBeacon ranging measurements are stabilized` in `openspec/specs/mobile-positioning-navigation/spec.md` against the archived stabilize delta from which this change copied its starting text. If any block differs, or the archive is missing, stop and report the blocker. _Status: the stabilize delta is not archived; per CLOUD-ROUTINE 2b the blocks were compared instead, differences are listed in the PR under "Deviations" (the three blocks differ exactly by the additions of this change). Stays open until the humans archive in order._ — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:8`
- (Lokal: macOS/Xcode) 2.6 `indooroApp/Managers/BeaconManager.swift` `publish(_:)`: switch on `tick.display`; `.unknown` sets `userPosition = nil` and `rawUserPosition = nil` (main thread; `MapView.swift:34` draws `userPosition ?? rawUserPosition`), `isTrusted` false for non-live; status text „Position unbekannt - Standort setzen oder QR-Code scannen“ via the existing status message path used by `untrustedPositionBanner` (`StoreMapPage.swift:774`). — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:25`
- (Lokal: macOS/Xcode) 2.7 Verify the UI states with the simulator and the mock API: start tracking, stop beacons (debug mode „Ohne Ortung“ is not enough: use the recorder-driven replay or a test hook), check that the dot disappears and the banner text is shown. — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:26`
- (Lokal: macOS/Xcode) 3.3 `indooroApp/Managers/BeaconManager.swift`: delete the private `matchingBeaconName(for:)`/`matchingBeaconName(uuid:major:minor:)` copies, call `BeaconCatalog(beacons: beacons).match(...)`; add `unmatchedBeaconCounts` and write the top five into `appendDebugLog`; apply `acceptsNamePath` in `didDiscover` (the frame with an unmatched iBeacon identity returns before the name path). — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:32`
- (Lokal: macOS/Xcode) 4.4 `BeaconManager.didDiscover` and `PositioningEngine.ingest`: pass the byte of the parsed frame into `RSSISampleBuffer.record(... txPower:)` (precedence 2 over the advertised level 3). Replace the private `DetectedStoreBeacon.init(manufacturerData:)` by the shared parser. — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:40`
- (Mensch: Protokoll-Eigner bestaetigt Wortlaut) 7.3 `docs/pilot-readiness/hardware/MEASUREMENT_PROTOCOL.md` section 6 or 7: add the check „unmatched beacons list is empty or explained“ and „measured power of the beacons read from the frame“ to the post-session checklist. — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:62`
- (Lokal: macOS/Xcode) 8.1a Verify the `indooroApp/Managers/ShoppingListManager.swift` wiring (stop target resolution uses `ShoppingStop.routeTarget`): written but not built; and list a shelf without access cell as unreachable in the app (not done, see PR "Found, not fixed", design D6). — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:67`
- (Lokal: macOS/Xcode) 9.3 `xcodebuild build` Debug and Release as in `.github/workflows/ios.yaml`. — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:75`
- (Gerät: iPhone + Beacons) 9.4 Device check: walk 5 minutes with beacons and the debug recorder; cover one aisle without beacons for more than 8 s; confirm the dot disappears and returns without crawling, list the unmatched beacons seen, confirm measured-power bytes in the debug log. — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:76`
- (Mensch: Reihenfolge der Archivierung bestaetigen) 10.3 Archive only after `stabilize-ios-navigation-pipeline` is archived (move its outstanding field tasks to a follow-up first if needed): `npx -y @fission-ai/openspec@1.3.1 archive fix-positioning-pipeline-defects`. — `openspec/changes/archive/2026-12-12-fix-positioning-pipeline-defects/tasks.md:83`

### add-positioning-strategy-interface (EP-05, merged into eng/integration)

- (Lokal: macOS/Xcode) 0.2 Record baselines: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (on Linux and, if available, on macOS), root package `cd swift/indooro-EinkaeuferFinal && swift test 2>&1 | tail -5` `(Lokal: macOS/Xcode)`, `python3 -I -m unittest discover -s scripts/field -p 'test_*.py' 2>&1 | tail -3`. Paste the numbers into the PR description; the root count must later drop by exactly the tests of `IndooroPositioningCompareTests`. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:4`
- (Lokal: macOS/Xcode) 1.3 Record the files on unchanged `eng/integration`: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && UPDATE_GOLDEN=1 swift test --filter GoldenTraceTests` (golden files must come from macOS; a Linux-generated file is not allowed). Commit `NavigationFixtures/golden/*.golden.jsonl` and the tests in ONE commit "test: golden traces of the current pipeline" and run `swift test --filter GoldenTraceTests` again without the variable (must pass, twice in separate processes). — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:13`
- (Lokal: macOS/Xcode) 3.5 Run on macOS : `swift test --filter GoldenTraceTests` (must be bit-identical, no `UPDATE_GOLDEN`), then `swift test` in both `Packages/IndooroKit` and the root Swift package. On Linux run `swift test --filter GoldenTraceTests` in IndooroKit within policy. If a golden differs, fix the strategy, never the golden (design D9). — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:28`
- (Lokal: macOS/Xcode) 5.5 Run `(cd swift/indooro-EinkaeuferFinal && swift test)` and record the new count (old count minus the removed tests; list the removed tests by name in the PR). — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:51`
- (Lokal: macOS/Xcode) 6.1 Re-read `BeaconManager.swift` at the updated `eng/integration` (it may have changed through #226 and EP-04) and list every use of `rssiSamples`, `measurementStore`, `positioningPipeline` in the PR description before editing. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:58`
- (Lokal: macOS/Xcode) 6.2 Replace the three members by `positioningStrategy: (any PositionEstimating)?` created in `rebuildNavigationPipeline` through `PositioningStrategyRegistry.make` with the injected long-lived store (design D4), `reconfigure` on later rebuilds; feed `recordBeaconSample` and the ranging callback via `observe`; replace the pipeline `tick` by `estimate(at:)` and map `PositionEstimate` to the existing `publish`; `calibrate`, `clearBeaconMeasurements` via the interface; `refreshBeaconUI` via `beaconReadings(at:)`. Keep every `NavigationRecorder.shared.record*` call where it is. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:59`
- (Lokal: macOS/Xcode) 6.3 Add `AppEnvironment.positioningStrategyID` (Info.plist key `IndooroPositioningStrategy`, DEBUG environment `INDOORO_POSITIONING_STRATEGY`, design D5) with a test in `MCindooroAppTests/AppEnvironmentTests.swift` or the root `IndooroPilotSupportTests` (whichever already covers `AppEnvironment`); unknown value logs once and falls back. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:60`
- (Lokal: macOS/Xcode) 6.4 Run `(cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test)`, `(cd swift/indooro-EinkaeuferFinal && swift test)` and `xcodebuild -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16' -skipPackagePluginValidation test`. Attach all results to the wiring PR. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:61`
- (Gerät: iPhone + Beacons) 6.5 Walk the test room (same route and scenario S1 or S2) once with a build of `eng/integration` before this PR and once with this PR, DEBUG build, recording on; replay both with `indooro-replay`; attach both `comparison.txt` and the debug beacon list screenshots; the figures (median, P90, outage rate, jump rate) must be within the spread of two walks of the old build (if only one old walk exists, record a second one). Do not commit the recordings. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:62`
- (Mensch: Team) 6.6 Confirm that the default strategy is unchanged on the device and approve merging the wiring PR outside a field day. (Mensch: Team-Entscheid) Task 9.7 of `modernize-ios-client-architecture` still requires on-device evidence of input-delivery and timing parity between the old and new radio paths, plus switching store detection and layout loading, before deleting `BeaconManager`. The team must agree how to collect and accept that evidence. N-strategy replay compares estimator outputs from the same delivered inputs. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:63`
- (Lokal: macOS/Xcode) 7.2 Run `swift test --filter GoldenTraceTests` in `Packages/IndooroKit` for bit-identical traces, both package suites with `swift test` as in 6.4, and `xcodebuild build -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation`. — `openspec/changes/archive/2026-12-12-add-positioning-strategy-interface/tasks.md:68`

### add-simulation-lab-core (EP-08, merged into eng/integration)

- (Mensch: team) 8.4 Review the parameter classification in `docs/MODEL.md`; decide whether the first real recording from the field day is used to check the `accuracy` emulation (see design Open Questions). — `openspec/changes/archive/2026-12-12-add-simulation-lab-core/tasks.md:61`

### add-positioning-benchmark-harness (EP-09, merged into eng/integration)

- (Mensch: offen beim Abschluss) 5.3 Push the branch and confirm both jobs on the pull request; (both jobs confirmed on PR #393, run 47633791033; the deliberately-regressed-branch proof is still open — exit 4 is covered by `tests/bench/test_regression.py`) confirm a deliberately regressed branch (temporary, not merged) makes the smoke job fail with exit 4. — `openspec/changes/archive/2026-12-12-add-positioning-benchmark-harness/tasks.md:47`
- (Mensch: team) 6.2 Review the first report together: provisional tolerances, `jumpSpeedMps`, headline definition, and whether the audit banner is understandable; record decisions in the PR. — `openspec/changes/archive/2026-12-12-add-positioning-benchmark-harness/tasks.md:52`

### import-external-ble-datasets (EP-10, merged into eng/integration)

- (Mensch or network session) 1.4 Download each dataset once with the fetcher of section 2, compute SHA-256, compare with the MD5 from `https://zenodo.org/api/records/<id>` (`files[].checksum`) for UJI and Pascacio, write the pins into `registry.json` (member manifest hash for Pascacio, licence-file hashes for all three), commit. If no network is available, leave the pins null and record that `fetch` is blocked with `E_CHECKSUM_UNPINNED`. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:14`
- (Gerät/Netz: any session with network) 2.5 Run `simlab dataset fetch uji-ble-db`, `uci-ibeacon-waldo`, `pascacio-ble-range` once; run `verify`; note sizes and runtimes in the PR description; do not commit the data. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:22`
- (Lokal or network session) 3.6 With the real data present: run `simlab dataset convert uji-ble-db`, confirm 58 units (24 + 34 points times phones), check the id decoding against `Readme.txt` in the archive, confirm all recordings validate against the schema, and note unit counts and rasterisation fidelity in the PR. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:31`
- (Mensch: team, optional) 3.7 Transcribe beacon and cell coordinates of UCI Waldo from `iBeacon_Layout.jpg` into `research-data/external/uci-ibeacon-waldo/geometry.json`; then run `convert` again. Not required for merging this change. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:32`
- (Lokal or network session) 4.5 Run the three calibration reports on the real data; paste the UJI comparison table into the PR description and list the rows marked `outside` as input for a separate reviewed parameter edit. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:40`
- (Lokal or Linux with Swift) 5.3 Run the mode on the converted UJI evaluation units with the real `indooro-replay`, record runtime per unit and strategy, and the resulting table in the PR; if runtime exceeds 20 minutes for 24 units x strategies, open a request for a batch flag. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:46`
- (Mensch: offen beim Abschluss) 7.2 Run `simlab dataset list`, `verify` for all three datasets and one full `convert` + `calibrate` cycle for UJI; confirm `git status` shows no dataset or converted file. — `openspec/changes/archive/2026-12-12-import-external-ble-datasets/tasks.md:56`

### extend-positioning-lab-for-benchmarks (EP-11, merged into eng/integration)

- (Mensch: team member) 6.2 Open the built Lab, import the sample result and the sample run, and check that the provenance bar and the callouts are understandable; note findings in the PR. — `openspec/changes/archive/2026-12-12-extend-positioning-lab-for-benchmarks/tasks.md:51`

### add-layout-reachability-validation (EP-12, merged into eng/integration, PR #289)

- (Lokal: macOS/Xcode) 0.1b Swift derivation passes the vectors (Swift adoption of the spatial model is owned by EP-04/EP-06, see backlog lane notes). — `openspec/changes/add-layout-reachability-validation/tasks.md:5`
- (Lokal: macOS/Xcode) 0.6 Record the iOS entrance-to-shelf results on the shared vectors and require the new validator to agree. Report any mismatch before enabling enforcement. — `openspec/changes/add-layout-reachability-validation/tasks.md:10`
- (Lokal: macOS/Xcode) 6.1 Locate the target/stop card view with `grep -rn "Regal" swift/indooro-EinkaeuferFinal/indooroApp/Views` and the code path that clears the route target in `NavigationSessionCore.swift`; record the exact files in the PR. — `openspec/changes/add-layout-reachability-validation/tasks.md:53`
- (Lokal: macOS/Xcode) 6.2 Remove the `#if DEBUG` guard around `unreachableShelves` in `BeaconManager.rebuildNavigationPipeline`; store the unreachable ids in the session state; keep the debug log line in DEBUG only. — `openspec/changes/add-layout-reachability-validation/tasks.md:54`
- (Lokal: macOS/Xcode) 6.3 Show "Kein Weg zu diesem Regal" and clear the route for such targets; add a unit test in `UnreachableShelfTests.swift` style and a SwiftUI preview or UI test with the enclosed-shelf fixture. — `openspec/changes/add-layout-reachability-validation/tasks.md:55`
- (Lokal: macOS/Xcode) 6.4 `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and the Xcode scheme tests; confirm no new strict-concurrency warnings. — `openspec/changes/add-layout-reachability-validation/tasks.md:56`

- Note: pre-existing Playwright timing flake `admin-ui/tests/browser/page-states.spec.ts:29` (passes alone).

### add-floorplan-vector-import (EP-13, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.5 Ask the team whether the optional PDF stage (section 7) and the dependency `pdfjs-dist` are wanted; record the answer in `design.md` Open Questions. Sections 1 to 6 do not wait for it. — `openspec/changes/archive/2026-12-12-add-floorplan-vector-import/tasks.md:7`
- (Mensch: offen beim Abschluss) 7.1 Add `pdfjs-dist` at the version current at that day (check the advisory list for script-execution issues and pin a fixed version); no other new dependency. — `openspec/changes/archive/2026-12-12-add-floorplan-vector-import/tasks.md:54`
- (Mensch: offen beim Abschluss) 7.2 `floorplanPdf.ts`: dynamic import, `isEvalSupported:false`, no XFA, page picker (max 20 pages), operator extraction of `re m l h cm q Q`, 2 000 000 operator cap, 20 s watchdog; produce the same shape structure as `floorplanSvg.ts`; always require calibration. — `openspec/changes/archive/2026-12-12-add-floorplan-vector-import/tasks.md:55`
- (Mensch: offen beim Abschluss) 7.3 Generate fixture PDFs by a small writer in `generate-plan-fixtures.mjs` (hand-written PDF objects, no library); tests `floorplanPdf.test.ts` for rectangles, curves unsupported, oversize. — `openspec/changes/archive/2026-12-12-add-floorplan-vector-import/tasks.md:56`
- (Mensch: offen beim Abschluss) 7.4 Playwright case for a PDF fixture and `npm run check:bundle` proving the initial budget is unchanged. — `openspec/changes/archive/2026-12-12-add-floorplan-vector-import/tasks.md:57`
- (Mensch: Team besorgt einen echten Plan als SVG, oder als Vektor-PDF wenn Abschnitt 7 umgesetzt ist) 8.1 Import it locally, record the number of proposals per kind, the accepted share and the time to a usable draft in the PR description; do not generalise from one plan. — `openspec/changes/archive/2026-12-12-add-floorplan-vector-import/tasks.md:61`

### add-catalog-import-sessions (EP-15, merged into eng/integration, PR #288)

- (Mensch: Team-Entscheid) 0.4 Ask the team: default of `indooro.catalog.layout-code-validation` (`enforce` proposed) and whether real retailer article numbers fit an integer id; record answers in `design.md` Open Questions. Neither blocks the implementation. — `openspec/changes/archive/2026-12-12-add-catalog-import-sessions/tasks.md:6`
- (Lokal: Docker) 6.4 Extend `scripts/ops/full_run/run_full_local.sh` payload with a re-import step and run it once; note the result in the PR. — `openspec/changes/archive/2026-12-12-add-catalog-import-sessions/tasks.md:49`
- (Mensch: offen beim Abschluss) 7.3 Fix the stale note in `openspec/changes/archive/2026-12-12-add-store-scoped-catalog/tasks.md` task 4.3 only if that change is still active and the owner agrees; otherwise leave it and mention it in the PR (not part of this change). — `openspec/changes/archive/2026-12-12-add-catalog-import-sessions/tasks.md:55`
- (Mensch) 8.4 First import of a real retailer file through the session path when the data exists; record rejected-row reasons and the time needed in the PR. — `openspec/changes/archive/2026-12-12-add-catalog-import-sessions/tasks.md:62`

- Note: legacy `POST /api/products/bulk` and product indexing now return 409 `STORE_LOCKED` while an import session applies (writer lock, in-process only).
- (Mensch, TD-7) Flyway: this change uses `V21__catalog_import_sessions.sql`; re-check numbering when bringing `eng/integration` to `main`. CI `backend` job now has a Postgres 16 service. (Manual note from the previous file.)

### evaluate-beacon-plans-by-simulation (EP-17, merged into eng/integration)

- (Mensch: offen beim Abschluss) 6.1 Send the evidence envelope field names (design D10) to the owner of `add-staged-store-readiness` through a PR comment on that change and record any change request in `design.md` Open Questions; do not edit that change. — `openspec/changes/archive/2026-12-12-evaluate-beacon-plans-by-simulation/tasks.md:46`
- (Mensch: team) 6.2 Review the report wording ("Modellprognose, keine Messung", remaining field checks, limits) with the person who talks to the store contact; record edits. — `openspec/changes/archive/2026-12-12-evaluate-beacon-plans-by-simulation/tasks.md:47`
- (Mensch: offen beim Abschluss) 6.5 (Integration, needs `add-staged-store-readiness` merged) Verify an advisory report can be attached through its evidence endpoint as `COVERAGE_PLAN`. Report and envelope work can finish independently. — `openspec/changes/archive/2026-12-12-evaluate-beacon-plans-by-simulation/tasks.md:50`

### add-editor-bulk-editing-and-templates (EP-23, merged into eng/integration)

- (Mensch: Baselines prüfen) 4.4 Run `cd admin-ui && npx playwright install chromium` if needed, then `npx playwright test tests/browser/editor-multiselect.spec.ts --project=functional` and the existing editor specs: `npx playwright test tests/browser/editor --project=functional` (pattern runs every `editor*.spec.ts`). Existing visual baselines must not change; if a baseline of the editor changes, stop and fix the cause instead of updating baselines. _Status 2026-12-06: functional part green in CI on 80f68bf9 (PR #370: 424 passed); visual: the editor screenshots were already red on eng/integration before this change, so "baseline unchanged" cannot be shown in the cloud -> stays open with 6.7 ._ — `openspec/changes/archive/2026-12-12-add-editor-bulk-editing-and-templates/tasks.md:37`
- (Mensch: Betreiber des Pilotmarkts) 6.5 Draw one aisle of the real store with the templates and report whether default sizes and numbering fit; adjust defaults in `shelfTemplates.ts` only with that result. — `openspec/changes/archive/2026-12-12-add-editor-bulk-editing-and-templates/tasks.md:50`
- (Mensch: Baselines prüfen) 6.7 Visual project in the cloud sandbox: 49 of 51 screenshot tests differ (all pages, not only the editor; 11 were already red on eng/integration). Not verified against a clean baseline here; baselines are not regenerated (D-10). Check on the team machine. — `openspec/changes/archive/2026-12-12-add-editor-bulk-editing-and-templates/tasks.md:52`

### add-editor-route-preview (EP-24, merged into eng/integration)

- (Mensch: Baselines prüfen) 5.3 Die fünf Visual-Tests `layout-editor` (390, 768, 1440, dark 390, dark 1440) weichen in der Cloud von den Baselines ab, schon vor dieser Änderung (Fonts/Layout der Cloud-Umgebung). Die neue Route-Vorschau-Karte im linken Panel verändert das Bild zusätzlich; Baselines nicht regeneriert, bitte lokal prüfen und über den dokumentierten Workflow aktualisieren. — `openspec/changes/archive/2026-12-12-add-editor-route-preview/tasks.md:37`
- (Lokal: macOS/Xcode) 6.1 Add a Swift test in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests` that loads `route-preview-vectors.json`, builds the graph with `IndoorGraphBuilder.fromLayout`, runs `shortestRoute(fromNodeID:toNodeID:)` with turn penalty 1.5 and compares cost and path including the tie case. On a mismatch correct the TypeScript order rules and the fixture, not the Swift code. Not needed for merge; record the result in the PR or leave the task open. — `openspec/changes/archive/2026-12-12-add-editor-route-preview/tasks.md:41`
- (Mensch) 7.3 Operator look at three real or demo layouts: is the drawn route what a person would walk? Note surprises for EP-04. — `openspec/changes/archive/2026-12-12-add-editor-route-preview/tasks.md:47`

### add-editor-undo-redo-and-autosave (EP-54, merged into eng/integration)

- (Mensch) 5.3 Operator check on a real browser profile: edit, kill the tab, reopen, restore; confirm the wording of the notice and answer open question 1 of design.md (shared computers). — `openspec/changes/archive/2026-12-12-add-editor-undo-redo-and-autosave/tasks.md:37`

### add-catalog-stable-product-key (EP-21, merged into eng/integration)

- (Mensch: Team-Entscheid) 8.2 Answer the open questions in `design.md` (retailer key type, check-digit strictness) before the first real retailer file is imported. — `openspec/changes/archive/2026-12-12-add-catalog-stable-product-key/tasks.md:54`

### add-belegplan-pdf-catalog-import (EP-22, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.5 Answer the open questions of `design.md` (real PDFs as fixtures, price for new products, ALT/NEU document). None blocks the implementation. — `openspec/changes/archive/2026-12-12-add-belegplan-pdf-catalog-import/tasks.md:7`
- (Mensch) 7.4 First real retailer Belegplan through the route when provenance and permission are confirmed; record unparsed lines and rejected reasons in the PR. — `openspec/changes/archive/2026-12-12-add-belegplan-pdf-catalog-import/tasks.md:52`

### add-layout-underlay-calibration (EP-19, merged into eng/integration)

- (Mensch: test with a real store plan and two measured wall corners once the team has one.) 5.4 — `openspec/changes/archive/2026-12-12-add-layout-underlay-calibration/tasks.md:34`

### add-motion-simulation-for-pdr (EP-27, merged into eng/integration)

- (Lokal: macOS/Xcode) 6.3 Replay one generated file (`motion-straight`, seed 1) with the Swift replay once with `motionAided` off and once on, to confirm the app decodes the lines; do not report accuracy as a result, the data is `simulated` and the flag stays off. — `openspec/changes/archive/2026-12-12-add-motion-simulation-for-pdr/tasks.md:45`
- (Mensch: team) 6.4 Decide open question 1 (which real recordings calibrate latency, batching and compass accuracy) and check the parameter table in `docs/MODEL.md`. — `openspec/changes/archive/2026-12-12-add-motion-simulation-for-pdr/tasks.md:46`

### add-crowd-and-body-shadowing-simulation (EP-59, merged into eng/integration)

- (Mensch: Team) 6.4 Check the parameter table in `docs/MODEL.md` and decide open questions 1 and 2 of `design.md` (AR(1) retirement; density values for the pilot store). — `openspec/changes/archive/2026-12-12-add-crowd-and-body-shadowing-simulation/tasks.md:50`

### extend-ci-test-coverage (EP-28, merged into eng/integration)

- (Mensch: open the PR on GitHub and confirm that the jobs `python-scripts`, `legacy-admin-node`, `test-inventory` and the new artifacts appear and are green; decide about required checks, open question 3.) 5.5 — `openspec/changes/archive/2026-12-12-extend-ci-test-coverage/tasks.md:45`

### add-admin-ui-e2e-suite (EP-56, merged into eng/integration)

- (Lokal: Docker oder PostgreSQL 16) 3.1 `tests/e2e/store-setup.spec.ts`: admin creates a store through `/admin/next/stores/new/` (locators as `tests/browser/store-create.spec.ts`), asserts the detail page and the "Einrichtung" checklist (`section` role region, step `store` done), read-back via `getStore`; store-manager context: "Zugriff verweigert" and `POST /api/stores` 403. `cd admin-ui && npx playwright test -c playwright.e2e.config.ts --project=e2e store-setup`. — `openspec/changes/archive/2026-12-12-add-admin-ui-e2e-suite/tasks.md:24`
- (Lokal: Docker oder PostgreSQL 16) 3.4 `tests/e2e/catalog-import.spec.ts` (project `e2e-catalog`): store by API, `/admin/next/products/`, select the store, upload a generated CSV with 3 rows (header from `admin-ui/src/catalogCsv.ts`) via `setInputFiles` on `#product-csv-file`, click "Produkte importieren", assert the "Importergebnis" region reports 3, `listProducts` (`/api/admin/products`) returns 3. `npx playwright test -c playwright.e2e.config.ts --project=e2e-catalog`. — `openspec/changes/archive/2026-12-12-add-admin-ui-e2e-suite/tasks.md:27`
- (Lokal: Docker oder PostgreSQL 16) 3.5 Run all four twice on the same database with different `E2E_RUN_ID` (scenario "Two runs on one database"); fix any assumption on empty tables. — `openspec/changes/archive/2026-12-12-add-admin-ui-e2e-suite/tasks.md:28`
- (Mensch: Team) 5.2 Push the branch and confirm the first workflow run is green in GitHub Actions; record the run time in the PR text and decide open questions 1 and 2 of design.md. — `openspec/changes/archive/2026-12-12-add-admin-ui-e2e-suite/tasks.md:39`

### add-layout-save-concurrency-and-history (EP-20, merged into eng/integration)

- (Mensch: team answers open questions 1 to 4 of `design.md`; none blocks the implementation.) 6.5 — `openspec/changes/archive/2026-12-12-add-layout-save-concurrency-and-history/tasks.md:43`

### add-layout-publish-workflow (EP-52, merged into eng/integration)

- (Mensch: team answers open questions 1 to 3 of `design.md`; none blocks the implementation.) 7.5 — `openspec/changes/archive/2026-12-12-add-layout-publish-workflow/tasks.md:52`

### add-positioning-lab-headless-cli (EP-29, merged into eng/integration)

- (Mensch: first real campaign evaluation with the CLI is not part of this change.) 4.5 Open the PR against `eng/integration`; tick tasks only for what was run. — `openspec/changes/archive/2026-12-12-add-positioning-lab-headless-cli/tasks.md:42`

### optimize-shopping-route-order (EP-38, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.3 Optional: compare the vector cases without checkout with `TourPlanner` on the same grid (tie-break by title differs; use equal titles); report differences in the PR. Not needed for merge. — `openspec/changes/archive/2026-12-12-optimize-shopping-route-order/tasks.md:41`
- (Mensch: Team-Entscheid) 5.4 Answer the open questions 1, 2, 4 and 5 of design.md; record the decision in the PR. — `openspec/changes/archive/2026-12-12-optimize-shopping-route-order/tasks.md:42`

### add-device-rssi-offset-calibration (EP-35, merged into eng/integration)

- (Lokal: macOS/Xcode) 6.1 In `indooroApp/Managers/BeaconManager.swift` (after the EP-05 wiring): if the bundle contains `device-rssi-offsets.json` and `DeviceRSSIOffsetTable.acceptedForApp` accepts it, wrap the selected strategy in `DeviceCalibratedStrategy` with the receiver from `RecordingMetadata.deviceModelString(machine:)`; otherwise no change. Do not add any table to the bundle in this change. — `openspec/changes/add-device-rssi-offset-calibration/tasks.md:39`
- (Lokal: macOS/Xcode) 6.2 `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and the Xcode scheme tests on macOS; confirm no new strict-concurrency warnings and that a build without the resource behaves as before. — `openspec/changes/add-device-rssi-offset-calibration/tasks.md:40`
- (Mensch: Team-Entscheid) 8.1 Choose the reference iPhone and the phone models to measure (open questions 1 and 2 of `design.md`). — `openspec/changes/add-device-rssi-offset-calibration/tasks.md:49`
- (Gerät: iPhone + Beacons) 8.2 Record the pairing protocol of task 7.1 with at least two iPhone models in the test room, check that every recording has origin `measured`, run `indooro-device-offsets fit`, review sigma and standard error, and only then commit a table with origin `measured` (never a rounded or hand-edited value). — `openspec/changes/add-device-rssi-offset-calibration/tasks.md:50`
- (Mensch: Team-Entscheid) 8.3 Decide whether the app bundle ships the table (task 6.1) and which `reference` it must name. — `openspec/changes/add-device-rssi-offset-calibration/tasks.md:51`

### add-offline-store-package (EP-41, merged into eng/integration)

- (Mensch: Team) 7.4 Answer the open questions in `design.md` (released rule, offline store detection directory, cache time to live, GET rate limit, 10 000 product limit against the pilot store) before the Swift client change starts. — `openspec/changes/archive/2026-12-12-add-offline-store-package/tasks.md:49`

### add-guidance-instructions-model (EP-40, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.1 `indooroApp/Utilities/NavigationSession.swift`: own a `GuidanceRoute?` rebuilt where `activeRoute` is assigned (around line 350: when the points differ from the previous route or the active stop changes), the landmarks once per layout, a `GuidanceAnnouncementPolicy` reset on route change; publish `@Published private(set) var guidance: GuidanceInstruction?` computed from `routeProgress` and the existing trust flag of the session. — `openspec/changes/add-guidance-instructions-model/tasks.md:33`
- (Lokal: macOS/Xcode) 5.2 `indooroApp/Views/Main/StoreMapPage.swift`: banner above the map with `text` and `detailText`, `.accessibilityElement(children: .combine)` and `.accessibilityLabel(guidance.accessibilityLabel)`, hidden without guidance; post `UIAccessibility.post(notification: .announcement, argument: guidance.accessibilityLabel)` only when `shouldAnnounce` is true. Use existing design tokens (`IndooroTokens`), no new colours. — `openspec/changes/add-guidance-instructions-model/tasks.md:34`
- (Lokal: macOS/Xcode) 5.3 Unit test in `MCindooroAppTests` for the published `guidance` (route set, progress advanced, route changed resets the policy) using the existing `NavigationSession` test pattern; one UI test identifier `guidanceBanner` checked in `MCindooroAppUITests/AccessibilityUITests.swift` (banner exists during a tour with the test fixture, label non-empty). — `openspec/changes/add-guidance-instructions-model/tasks.md:35`
- (Lokal: macOS/Xcode) 5.4 Build and test: `cd swift/indooro-EinkaeuferFinal && xcodebuild -scheme MCindooroApp -destination 'generic/platform=iOS Simulator' build -skipPackagePluginValidation` (scheme name from `xcodebuild -list`), then `swift test` in the root package. — `openspec/changes/add-guidance-instructions-model/tasks.md:36`
- (Gerät: iPhone + Beacons) 5.5 Optional: walk a route with VoiceOver on in the test room, confirm the announcements come at the expected points and do not repeat. Not claimed by the routine. — `openspec/changes/add-guidance-instructions-model/tasks.md:37`
- (Mensch: Team) 5.6 Review the German wording of design D5 (OQ-1) and decide OQ-2 to OQ-4. — `openspec/changes/add-guidance-instructions-model/tasks.md:38`

### add-ios-guidance-banner-ui (EP-78, merged into eng/integration)

- (Lokal: macOS/Xcode) 3.1 Write the failing app unit tests first: `MCindooroAppTests/GuidanceBannerLayoutTests.swift` per design D6 level 2 (states: turn with detail, approximate turn, imminent arrive; sizes `.large` and `.accessibility5`; light and dark; widths 320 and 390; assertions of the spec scenarios "Large text wraps" and "Both appearances render"). Add a test that every `GuidanceBannerSymbol.rawValue` is a valid SF Symbol (`UIImage(systemName:) != nil`). — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:23`
- (Lokal: macOS/Xcode) 3.2 Create `indooroApp/Views/Components/GuidanceBannerView.swift` per design D3 (tokens from `IndooroTokens`, `Color.a11yWarningText`, no new colour, no background). Add `#Preview` blocks for the states of 3.1 at default and accessibility size. The app target uses synchronized folders (`grep -c PBXFileSystemSynchronizedRootGroup MCindooroApp.xcodeproj/project.pbxproj`); if the new file is not picked up, register it per `TESTING.md`. — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:24`
- (Lokal: macOS/Xcode) 3.3 `indooroApp/Views/Main/StoreMapPage.swift`: replace the inline banner of EP-40 task 5.2 by `GuidanceBannerView(state:)` inside `.background(MapFloatingSurface())`, place it per design D4, keep identifier `guidanceBanner`; hold a `GuidanceAnnouncementScheduler` in `@State`, submit on `navigationSession.guidance` changes with `isBlocked: navigationSession.arrivalSuggestion != nil`, post with `AccessibilityNotification.Announcement(text).post()` (replace any `UIAccessibility.post` from EP-40), `.task(id:)` for `nextDueSeconds`, `reset()` on route change. Do not edit `NavigationSession.swift` unless EP-40 left the reset hook out; then add only that hook and say so in the PR. — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:25`
- (Lokal: macOS/Xcode) 3.4 Create `MCindooroAppUITests/GuidanceBannerUITests.swift` per design D6 level 3 and the page scenarios of the spec (default, XXL via `UITestSupport.launchApp(contentSize:)`, dark via `darkAppearance: true`, no banner without a route); attach `XCUIScreen.main.screenshot()` as `XCTAttachment` with `lifetime = .keepAlways`. If the mock tour never yields guidance in the UI test environment, record that in the PR and test only the no-route and identifier-absent cases; do not fake guidance in production code. — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:26`
- (Lokal: macOS/Xcode) 3.5 `cd swift/indooro-EinkaeuferFinal && xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (scheme and device from `xcodebuild -list` and `TESTING.md`), then `swift test` in the root package. Existing tests must pass unedited. — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:27`
- (Gerät: iPhone + Beacons) 5.1 Optional: walk a route with VoiceOver on in the test room; check announcements do not overlap the arrival suggestion, are spaced, and the banner does not steal focus. Not claimed by the routine. — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:35`
- (Mensch: Team) 5.2 Visual review of the banner at default and accessibility sizes on a small iPhone; decide OQ-1 to OQ-4 of `design.md`. — `openspec/changes/add-ios-guidance-banner-ui/tasks.md:36`

### add-privacy-and-retention-controls (EP-47, merged into eng/integration)

- (Mensch: Team) 5.4 Review the rows for device, field, lab and backup stores (not machine-checked) and fill the legal columns after TD-15. — `openspec/changes/archive/2026-12-12-add-privacy-and-retention-controls/tasks.md:43`
- (Mensch: Team) 6.4 Decide TD-15 (legal wording, periods of the opt-in steps) before any opt-in step is enabled in a real environment; the code ships with both off. — `openspec/changes/archive/2026-12-12-add-privacy-and-retention-controls/tasks.md:50`

### improve-product-search-relevance (EP-42, merged into eng/integration)

- (Mensch: Team) 7.2 Answer the open questions in `design.md` (real shopper queries, ownership of the word lists, category boost). — `openspec/changes/archive/2026-12-12-improve-product-search-relevance/tasks.md:56`
- (Mensch: Betrieb) 7.3 Run reindex and activate on the pilot system after merge; not part of this change's verification. — `openspec/changes/archive/2026-12-12-improve-product-search-relevance/tasks.md:57`

### add-product-availability-and-relocation (EP-44, merged into eng/integration)

- (Lokal: Browser) 7.4 Open the dialog in `npm run dev` against a local backend with a store that has a layout; check keyboard use and the German texts. Not ticked by the routine. — `openspec/changes/archive/2026-12-12-add-product-availability-and-relocation/tasks.md:52`
- (Mensch: Team-Entscheid) 8.2 Answer the open questions of `design.md` (home shelf of unavailable products in the shopper view, expiry date, stock list as import source, role of the "ALT / NEU" list). — `openspec/changes/archive/2026-12-12-add-product-availability-and-relocation/tasks.md:57`

### add-shopper-list-refresh-by-ids (EP-79, merged into eng/integration)

- (Lokal: macOS/Xcode) 3.2b The app target compiles after the move (the app only calls the now public package API; `import IndooroNavigation` is present in `ShoppingListManager.swift`). — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:27`
- (Lokal: macOS/Xcode) 3.3 Tour end: with only unavailable items left the session shows the finished state (existing path of `currentStop == nil`); check `markCurrentStopDone` and `skipCurrentStop` do not touch unavailable items. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:28`
- (Lokal: macOS/Xcode) 4.1 Test first `Packages/IndooroKit/Tests/IndooroNetworkingTests/ProductsByIdsEndpointTests.swift`: path `/products/by-ids`, `ids=3,7` for input `[7,3,3]`, `storeId` and `storeCode` order and trimming as `ProductCollectionEndpoint`, more than 100 ids trapped by a precondition in the initialiser (callers batch), method GET, interactive-read retry policy. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:32`
- (Lokal: macOS/Xcode) 4.2 `IndooroNetworking/ProductsByIdsEndpoint.swift` (`Response = RawJSON`, timeout 10 s). — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:33`
- (Lokal: macOS/Xcode) 4.3 Contract copy per task 0.4 (`IndooroNetworking/openapi.yaml`) and the generated type decode test in `GeneratedContractDecodingTests.swift` for a product with the two fields. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:34`
- (Lokal: macOS/Xcode) 4.5b App adapter implementing `ShoppingListRefreshHost`: `fetchProducts` via `ProductsByIdsEndpoint` and the lossy product decoder (`ProductSearchStore.decodeProducts`), `applyRefresh` as one mutation entry in `ShoppingListManager` (persists once through `mutateList`), `isTourActive`, `replanAfterRefresh` through the existing `sync`/`replan` path. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:37`
- (Lokal: macOS/Xcode) 4.6 Triggers: list screen `onAppear`, `startSession`, `scenePhase == .active` during a tour (`ContentView.swift`). — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:38`
- (Lokal: macOS/Xcode; texts and labels are done and tested in `ShoppingItemNotice`) 5.1 Notice line on list row and stop card from `ShoppingItemNotice`, VoiceOver label, no colour-only signal (`ShoppingFeatureViews.swift`). — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:42`
- (Lokal: macOS/Xcode; strings are done and tested: `ShoppingItemNotice.unavailableSectionTitle`, `ShoppingList.rowSubtitle`) 5.2 Section "Nicht verfügbar" in list and tour view; use `list.rowSubtitle` in the list row (`ShoppingFeatureViews.swift`, line of `openItemCount`). — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:43`
- (Lokal: macOS/Xcode) 5.3 Transfer views: no change expected; confirm `.indoorolist` export does not contain the new keys (`TransferPackageTests`). — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:44`
- (Mensch: Team-Entscheid) 5.4 Answer open questions 1 to 3 of `design.md` before enabling the triggers by default; the defaults in design decision 5 (300 s, three triggers) apply until the team decides otherwise. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:45`
- (Lokal: macOS/Xcode) 6.2 `cd swift/indooro-EinkaeuferFinal && swift test` and `xcodebuild test` for `MCindooroApp` including the new test files; simulator check of the three states (relocated, unavailable, back available) against a stubbed backend. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:50`
- (Mensch: Team-Entscheid, Archivierung) 6.4 Do not archive the change before the `(Lokal)` and `(Mensch)` tasks are done by a human. — `openspec/changes/add-shopper-list-refresh-by-ids/tasks.md:52`

### add-offers-and-promotion-placements (EP-45, merged into eng/integration)

- (Mensch: Baselines prüfen) 7.6 Die Schaltfläche "Angebote" im Kopf von `StoreDetailPage` ändert die visuellen Baselines `store-detail-{390x844,768x1024,1440x900}`; Baselines werden nicht regeneriert (D-10), Team prüft und aktualisiert sie. — `openspec/changes/archive/2026-12-12-add-offers-and-promotion-placements/tasks.md:57`
- (Mensch: Team-Entscheid) 8.2 Answer the open questions in `design.md` (time zone, roles, retention, price display rules) before the first real offer is shown to shoppers. — `openspec/changes/archive/2026-12-12-add-offers-and-promotion-placements/tasks.md:63`
- (Mensch: Contract-Ledger-Freigabe) 8.2b Team approves the block `@accepted 2026-12-06 PR #448` in `api/openapi/oasdiff-accepted-breaking.txt` (seven new `ApiErrorResponse.code` values count as response-enum additions for oasdiff against `eng/integration`; EP-97 procedure). — `openspec/changes/archive/2026-12-12-add-offers-and-promotion-placements/tasks.md:64`
- (Lokal: macOS/Xcode) 8.3 Hand-off for the split-off app change: decode `MobileOffersResponse`, show offers, optional stop. Not part of this change; do not edit `swift/**` here. — `openspec/changes/archive/2026-12-12-add-offers-and-promotion-placements/tasks.md:65`

### add-backend-observability (EP-51, merged into eng/integration)

- (Lokal: Docker) 7.4 Manual local check ( for the compose Keycloak): start the backend, `curl -i` shows `X-Request-Id`, the console line carries the id, `LOG_JSON=true` prints JSON with `mdc.requestId`, `/q/metrics` with an admin token lists the three custom meters after provoking a 429. — `openspec/changes/archive/2026-12-12-add-backend-observability/tasks.md:53`

### add-admin-audit-log (EP-48, merged into eng/integration)

- (Lokal: PostgreSQL) 1.7 `AuditLogGuardPostgresIT` (pattern of `UnderlayPostgresIT`, runs in `mvn verify` via `@RequiresPostgres` against an isolated schema): update rejected; delete rejected; delete with `SET LOCAL indooro.audit_purge = 'on'` succeeds; backfill rows from the spec scenario "Existing rows get their scope" (insert rows, run the backfill statements of the migration through a helper or run Flyway to the previous version first); keyset query returns stable pages. — `openspec/changes/archive/2026-12-12-add-admin-audit-log/tasks.md:16`
- (Lokal: Playwright-Browser) 6.3 `cd admin-ui && npm run typecheck && npm run lint && npm test && npm run build`; `npm run test:browser` for the new spec (Playwright browsers needed; if not installed, tag the run `(Lokal: Playwright-Browser)` and leave it unticked). — `openspec/changes/archive/2026-12-12-add-admin-audit-log/tasks.md:49`
- (Mensch: Baselines prüfen) 6.4 Visual screenshots of store detail (390x844, 768x1024, 1440x900) differ because EP-48 adds the "Alle Änderungen" link to the audit section heading and the page now wraps at narrow widths; check and regenerate in a PR that shows them (D-10, not done in the cloud). — `openspec/changes/archive/2026-12-12-add-admin-audit-log/tasks.md:54`
- (Lokal: PostgreSQL) 7.2 Run `AuditLogGuardPostgresIT` and `UnderlayPostgresIT` against an isolated database with Flyway enabled; record the result in the PR (nobody on Linux without a database may tick this task). — `openspec/changes/archive/2026-12-12-add-admin-audit-log/tasks.md:55`
- (Mensch: Team) 7.3 Decide the open questions in `design.md` (retention, fail-fast for unscoped store entities, export, actor visibility); no task above depends on the answers. — `openspec/changes/archive/2026-12-12-add-admin-audit-log/tasks.md:56`

### unify-api-error-model (EP-50, merged into eng/integration)

- (Mensch: offen beim Abschluss) 5.6 Archive order: `establish-shared-api-contract` before this change; `openspec validate --all --strict` must pass with both deltas (a MODIFIED header must match the archived requirement text). — `openspec/changes/archive/2026-12-12-unify-api-error-model/tasks.md:46`

### add-store-staff-roles (EP-49, merged into eng/integration)

- (Mensch: Contract-Ledger-Freigabe) 3.4 In PR #445 a team member confirms the acceptance block in `api/openapi/oasdiff-accepted-breaking.txt` (marker `# @accepted 2026-12-06 PR #445`, eight `role` enum additions on `GET /api/admin/access-assignments`, `GET /api/admin/access-assignments/{assignmentId}`, `GET /api/admin/me`, `PATCH .../deactivate`): only admin-ui and the legacy admin scripts (`core.js` is checked for unknown-role handling) read these responses, and the block may go to `main` with the release. Not ticked by the routine. — `openspec/changes/archive/2026-12-12-add-store-staff-roles/tasks.md:36`
- (Mensch: offen beim Abschluss) 6.1 `cd backend/indooro_server && ./mvnw -B verify` (Docker-dependent ITs per task 1.7 excepted) and `cd admin-ui && npm test && npm run build` pass. — `./mvnw verify` komplett läuft in der CI; lokal nur gezielte Klassen (siehe PR). Kästchen offen. — `openspec/changes/archive/2026-12-12-add-store-staff-roles/tasks.md:52`
- (Mensch: Keycloak-Konsole) 6.5 Apply the two realm roles to the production realm and create real users; not done by the routine. — `openspec/changes/archive/2026-12-12-add-store-staff-roles/tasks.md:56`

### add-benchmark-report-generator (EP-62, merged into eng/integration)

- (Mensch: team) 5.4 Read the sample report in a browser (also printed to PDF) and confirm that the label is visible and understandable on every figure; note remarks in the PR description. Not claimed by the routine. — `openspec/changes/archive/2026-12-12-add-benchmark-report-generator/tasks.md:38`

### add-beacon-plan-review-ui (EP-53, merged into eng/integration)

- (Mensch) 6.3 Store contact or operator looks at a real EP-17 report for the demo layout in the editor: is the label unmistakable, are the weak zones understandable, which wording is unclear? Note the answers for the open questions in design.md. — `openspec/changes/archive/2026-12-12-add-beacon-plan-review-ui/tasks.md:41`
- (Mensch: Baselines prüfen) 6.5 The visual screenshot `layout-editor` (admin-ui/tests/browser/visual/screens.spec.ts) renders the editor's left panel, which now contains the new section "Plan-Prüfung (simuliert)"; check the diff and regenerate the baselines through the documented workflow (D-10: not regenerated in the cloud). — `openspec/changes/archive/2026-12-12-add-beacon-plan-review-ui/tasks.md:44`

### compare-positioning-technologies-study (EP-63, merged into eng/integration)

- (Mensch: literature access) 6.1 Close `source needed` cells: read the primary sources, add them first to a literature note under `docs/engineering/research/` with their evidence status, then add a reference row and tag in the study. A cell may only change from `source needed` to a tag together with such a note. — `openspec/changes/compare-positioning-technologies-study/tasks.md:43`
- (Mensch: team) 6.2 Decide the open questions of `design.md` (CI wiring, whether AD-2 "Rejected for now" is revisited, owner of the gaps, German summary). — `openspec/changes/compare-positioning-technologies-study/tasks.md:44`

### improve-admin-ui-accessibility (EP-55, merged into eng/integration)

- (Mensch: accessibility lead) 6.1 Keyboard-only walk through the admin (Tab order, skip link, forms, row menu) in Chrome and Firefox; record deviations as new ideas in the planning queue. — `openspec/changes/archive/2026-12-12-improve-admin-ui-accessibility/tasks.md:45`
- (Mensch: accessibility lead) 6.2 Screen reader pass (NVDA or VoiceOver) over titles, field errors and the error states; record the result, do not claim it from automated tests. — `openspec/changes/archive/2026-12-12-improve-admin-ui-accessibility/tasks.md:46`

### add-beacon-inventory-import (EP-66, merged into eng/integration)

- (Mensch: Team) 0.4 Ask the team for a sample vendor export to align the column aliases (design open question 3). Does not block. — `openspec/changes/archive/2026-12-12-add-beacon-inventory-import/tasks.md:6`
- (Mensch: offen beim Abschluss, wartet auf EP-14) 6.1 Re-check the ranges against EP-14's migration and `BeaconDtos`; add a planner test and map `txPowerDbm`, `advIntervalMs` onto the new `BeaconEntity` fields in `importInventory`; remove the `RADIO_NOT_STORED` warning; update scenario "Radio value is echoed as not stored" of the delta spec to storing. — `openspec/changes/archive/2026-12-12-add-beacon-inventory-import/tasks.md:42`
- (Mensch: offen beim Abschluss, wartet auf EP-14) 6.2 Test: imported beacons return the radio values in `BeaconResponse`; an `UNCHANGED` row does not overwrite stored radio values. — `openspec/changes/archive/2026-12-12-add-beacon-inventory-import/tasks.md:43`

### add-recording-anonymisation-tool (EP-65, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.4 Replay one shifted and one original synthetic recording with `swift test --filter FieldExportTests/testFieldReplayOfSingleRecording` and compare the metrics (design risk 1). — `openspec/changes/archive/2026-12-12-add-recording-anonymisation-tool/tasks.md:37`
- (Mensch: team) 5.5 Answer open questions Q1 to Q3 of `design.md`; no code waits for them. — `openspec/changes/archive/2026-12-12-add-recording-anonymisation-tool/tasks.md:38`

### add-synthetic-store-generator (EP-58, merged into eng/integration)

- (Mensch: store operator or team) 4.8 Review the five archetypes for plausibility; record the outcome in `STOREGEN.md` under "Review status". Not required for merge; do not tick without a named reviewer. — `openspec/changes/archive/2026-12-12-add-synthetic-store-generator/tasks.md:43`

### add-beacon-placement-optimizer (EP-60, merged into eng/integration)

- (Mensch) 5.4 Review the provisional values and the open questions of `design.md` with the first real layout; decide whether a global search is needed. — `openspec/changes/archive/2026-12-12-add-beacon-placement-optimizer/tasks.md:43`
- (Gerät: iPhone + Beacons) 5.5 Mounting a proposal and its verification are done by `add-store-commissioning-walk`; this change claims nothing about them. — `openspec/changes/archive/2026-12-12-add-beacon-placement-optimizer/tasks.md:44`

### add-demo-store-seed (EP-72, merged into eng/integration)

- (Mensch: Team) 5.4 Answer the open questions in design.md. — `openspec/changes/archive/2026-12-12-add-demo-store-seed/tasks.md:34`

### add-store-entrance-detection (EP-73, merged into eng/integration)

- (Lokal: macOS/Xcode) 3.1 In `BeaconManager.swift` add `private var storeEntryTracker = StoreEntryTracker()` and an in-memory `[String: UUID]` mapping beacon key to store id (not persisted); add a method that feeds ranged and advertised store beacons with a known mapping (using the same -95 floor value only for the lookup; the tracker ignores non-negative RSSI). — `openspec/changes/add-store-entrance-detection/tasks.md:20`
- (Lokal: macOS/Xcode) 3.2 Change `applyDetectedStore`: register the mapping, feed the observation and act on the decision (`entered` or `switched`: set `detectedStore`, `activeStoreBeaconIdentityKey`, load layout with source `.beacon`, keep the pilot-build `suggestedPilotStore` branch; `suggested`: set new `@Published var suggestedStoreSwitch: MobileStoreSummary?`; `left`: clear `detectedStore` only). Call `tick(now:)` from the existing positioning tick. — `openspec/changes/add-store-entrance-detection/tasks.md:21`
- (Lokal: macOS/Xcode) 3.3 `loadStoreLayout(storeId:)` calls `pin(storeId)`; `selectCurrentServerLayout()` calls `pin(nil)`; 404 handling and cooldown stay unchanged; `clearDetectedStore` also calls `reset()` only when no store is pinned. — `openspec/changes/add-store-entrance-detection/tasks.md:22`
- (Lokal: macOS/Xcode) 3.4 Run the app target tests: `xcodebuild test -project swift/indooro-EinkaeuferFinal/MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (use the scheme and destination listed in `swift/indooro-EinkaeuferFinal/TESTING.md`); existing store-detection tests stay green. Verify by `git diff` that no `Info.plist`, `project.pbxproj` or entitlement line changed. — `openspec/changes/add-store-entrance-detection/tasks.md:23`
- (Gerät: iPhone + Beacons) 4.1 Walk toward and past an entrance with two stores' beacons reachable (or one store and a test beacon with an unknown UUID): the store is activated after a few seconds, not by a single weak reading; record the observed delay in the PR as `measured on device, n = <walks>`, not as a result for the team. — `openspec/changes/add-store-entrance-detection/tasks.md:27`
- (Mensch: Team-Entscheid) 4.2 Decide thresholds from recordings (`establish-pilot-field-measurement`), banner for `suggested`, and TD-16 (background detection). Until then the defaults stay "provisional". — `openspec/changes/add-store-entrance-detection/tasks.md:28`

### add-local-dev-stack (EP-71, merged into eng/integration)

- (Lokal: Docker) 5.1 On a machine with Docker, JDK 21 and Python 3: `scripts/dev/stack.sh up`, `scripts/dev/stack.sh backend` in a second terminal, `scripts/dev/stack.sh seed` twice, `scripts/dev/stack.sh status`, log in to the admin UI (URL as in `docs/admin-rebuild/LIVE_STACK.md`) as the demo admin with the generated password from `.env`, `scripts/dev/stack.sh down`, `up` again and check the seeded store is still there, `scripts/dev/stack.sh reset --yes`. Record the observed result in the PR; do not claim it from Linux CI. — `openspec/changes/archive/2026-12-12-add-local-dev-stack/tasks.md:35`
- (Mensch: Team) 5.2 Decide the open questions 1 to 4 of the design. — `openspec/changes/archive/2026-12-12-add-local-dev-stack/tasks.md:36`

### harden-field-scripts (EP-64, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.3 Run the unchanged tools on the committed fixture: `scripts/field/analyze_walk.sh` needs Swift, so only on macOS : run `scripts/field/analyze_walk.sh swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/synthetic-testraum-2026-10-19-1.jsonl --layout swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json` and confirm the report has no "Aufnahmequalitaet" section and the numbers equal the run before this change. — `openspec/changes/archive/2026-12-12-harden-field-scripts/tasks.md:39`
- (Mensch: Team) 5.4 Answer open questions Q1 to Q3 of design.md after the first real recordings exist; until then limits stay provisional. — `openspec/changes/archive/2026-12-12-harden-field-scripts/tasks.md:40`

### add-contract-compatibility-check (EP-67, merged into eng/integration)

- (Mensch: first GitHub run) 4.4 Open the pull request and confirm the job `contract` step "Breaking-change check against the target branch" runs `npm run contract:breaking`, pulls the pinned image, and the annotations appear (`::error`/`::warning`). A red result caused by a ledger line that the pinned `oasdiff` now words differently is a finding for this change, not for the contract. — `openspec/changes/archive/2026-12-12-add-contract-compatibility-check/tasks.md:32`

### add-swift-core-property-and-fuzz-tests (EP-69, merged into eng/integration)

- (Lokal: macOS/Xcode) 7.6 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && INDOORO_CORE_ONLY=1 swift test` and full `swift test` pass; the Apple-only equivalence test in `SIMDShimTests` still passes; root package `cd swift/indooro-EinkaeuferFinal && swift test` unchanged. — `openspec/changes/archive/2026-12-12-add-swift-core-property-and-fuzz-tests/tasks.md:56`

### add-routing-and-search-performance-benchmarks (EP-70, merged into eng/integration)

- (Mensch: Docker needed for a local OpenSearch; the CI service container runs it without a task here.) 4.5 Record the values with `-Dperf.proposeBudgets=true` against a local OpenSearch 2.9.0 (`docker run` as in the CI service definition) and add them to `budgets.json` (`changeReason` stays at revision 1). Run three times and confirm identical values. Verify: `STORE_ISOLATION_OPENSEARCH_PORT=9200 ./mvnw -B test -Dtest=SearchIndexWorkBenchmarkTest`. Run in the cloud 2026-12-06 against OpenSearch 2.9.0 (Docker): values identical in three runs and after a container restart; values in `budgets.json`. Box stays open (tagged Mensch), in der Cloud ausgeführt, PR #422. — `openspec/changes/archive/2026-12-12-add-routing-and-search-performance-benchmarks/tasks.md:35`

### add-ios-offline-store-package-client (EP-74, merged into eng/integration)

- (Lokal: macOS/Xcode) 3.1 Tests first in `Tests/IndooroNetworkingTests/OfflinePackageEndpointTests.swift` (copy the stub pattern of `StubURLProtocol.swift` in that folder): path with the lowercase store UUID for manifest and the three parts, method GET, no body, no extra header, 404 and 503 (with and without `Retry-After`), timeout and offline map to the core transport errors, bytes are passed through unchanged. — `openspec/changes/add-ios-offline-store-package-client/tasks.md:32`
- (Lokal: macOS/Xcode) 3.2 Create `Sources/IndooroNetworking/OfflinePackageEndpoints.swift` (`OfflinePackageManifestEndpoint`, `OfflinePackagePartEndpoint`, both `RawJSON`, timeout 30 s, `RetryPolicy.none` because the engine owns retries) and `APIClientOfflinePackageTransport`. `APIError.http(status:message:)` carries no response headers (checked in `APIError.swift`), so the transport reports `serverBusy(retryAfter: 30)`, the fixed value of EP-41 design decision 8; do not change `APIClient.swift` or `APIError.swift` in this change. — `openspec/changes/add-ios-offline-store-package-client/tasks.md:33`
- (Lokal: macOS/Xcode) 3.3 Add an Apple-only test that compares `OfflineSHA256` with CryptoKit on 100 random inputs, and the wire contract test of design D11 (fixtures decoded with the generated `Components.Schemas` and with the hand-written types, field by field). — `openspec/changes/add-ios-offline-store-package-client/tasks.md:34`
- (Lokal: macOS/Xcode) 3.4 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (full set) passes. — `openspec/changes/add-ios-offline-store-package-client/tasks.md:35`
- (Lokal: macOS/Xcode) 4.1 Tests first in `MCindooroAppTests`: `OfflinePackageCoordinatorTests` (fake transport; sync after a server layout was applied; not for the default layout; not for a store that is no longer active when the result arrives; schedule honoured), `ProductSearchStoreOfflineTests` (offline fallback only for connectivity errors and 502/503/504, online result wins, 400 keeps the error text, label and counts), `BeaconManagerOfflineLayoutTests` (choice between package and cache, description text). — `openspec/changes/add-ios-offline-store-package-client/tasks.md:39`
- (Lokal: macOS/Xcode) 4.2 Create `indooroApp/Managers/OfflinePackageCoordinator.swift` (`@MainActor`; owns the sync service with the `APIClient` transport and the store under Application Support; `cleanUp()` at start); edit `indooroApp/Managers/BeaconManager.swift` (after a server store layout is applied call the coordinator; `applyOfflineStoreLayoutIfAvailable` uses `OfflineLayoutChoice` and passes the package bytes to the existing `applyOfflineStoreLayout`; description from `OfflineStandText`), edit `indooroApp/Views/Main/ContentView.swift` (scene phase `active` trigger next to the existing handlers; no other change). — `openspec/changes/add-ios-offline-store-package-client/tasks.md:40`
- (Lokal: macOS/Xcode) 4.3 Edit `indooroApp/Managers/ProductSearchStore.swift` (offline fallback in `load`, `isOfflineResult`, `offlineStandText`, `excludedWithoutPriceCount`; online path and `retry` unchanged) and `indooroApp/Views/Components/ProductSearchFeedback.swift` (label lines, incomplete-catalogue line, VoiceOver reads the same text, existing design tokens, no new colour). — `openspec/changes/add-ios-offline-store-package-client/tasks.md:41`
- (Lokal: macOS/Xcode) 4.4 Add the new files to `MCindooroApp.xcodeproj` (File > Add Files in Xcode, not by hand-editing `project.pbxproj`; check `grep -c PBXFileSystemSynchronizedRootGroup MCindooroApp.xcodeproj/project.pbxproj` first, the app target may pick files up automatically). — `openspec/changes/add-ios-offline-store-package-client/tasks.md:42`
- (Lokal: macOS/Xcode) 4.5 `cd swift/indooro-EinkaeuferFinal && xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (scheme and device from `xcodebuild -list` and `TESTING.md`), then `swift test` in the root package. Existing tests, including `ProductSearchStoreTests.testOfflineShowsConnectionTextWithoutRetry`, pass unedited (the test has no package, so the old text stays). — `openspec/changes/add-ios-offline-store-package-client/tasks.md:43`
- (Lokal: macOS/Xcode) 4.6 `grep -rn "offline-package\|OfflinePackage" swift/indooro-EinkaeuferFinal/indooroApp --include=*.swift | grep -i "log\|print\|NSLog"` shows no line that logs a product name or the catalogue content. — `openspec/changes/add-ios-offline-store-package-client/tasks.md:44`
- (Gerät: iPhone) 6.2 Optional: install, open a store online, wait for the sync, enable flight mode, restart the app: the store opens with "Offline-Paket vom ...", search finds products, a list routes to shelves. Not claimed by the routine. — `openspec/changes/add-ios-offline-store-package-client/tasks.md:54`
- (Mensch: Team) 6.3 Answer the open questions of `design.md` (which stores, Wi-Fi only, interval, label threshold, optional price) and review the German texts of `OfflinePackageText.swift`. — `openspec/changes/add-ios-offline-store-package-client/tasks.md:55`

### split-admin-ui-bundle-by-route (EP-100, merged into eng/integration)

- (Mensch: Baselines prüfen) 3.6 Only if 3.5 shows differences: review the new screenshots and approve or fix the cause. Not ticked by the routine. — `openspec/changes/archive/2026-12-12-split-admin-ui-bundle-by-route/tasks.md:25`
- (Mensch: offen beim Abschluss) 5.3 After this change is merged: on every one of the seven blocked branches (EP-19, EP-22, EP-23, EP-44, EP-48, EP-52, EP-55) record the rebased `check:bundle` result in the PR; EP-23 and EP-48 also state the `css` value (design open question 4). The PR that merges the last of the seven resets `totalJS` and `css` to measured + 10 percent rounded up to 5000 (D-14). — `openspec/changes/archive/2026-12-12-split-admin-ui-bundle-by-route/tasks.md:36`

### wire-generated-store-families-into-benchmark-corpus (EP-83, merged into eng/integration)

- (Mensch: Team) 4.5 Review the first per-archetype report: provisional tolerances, the 11-of-13 rule, the eight-store size, Open Questions 1 to 4 of `design.md`; not claimed by the routine. — `openspec/changes/archive/2026-12-12-wire-generated-store-families-into-benchmark-corpus/tasks.md:34`

### add-ios-offer-stop-in-route (EP-80, merged into eng/integration)

- (Lokal: macOS/Xcode) 3.1 Test first in `Tests/IndooroNetworkingTests/StoreOffersEndpointTests.swift` (stub pattern of `StubURLProtocol.swift` in that folder): path with the lowercase store UUID, GET, no body, no query, no `Authorization`, 404 and 503 map to `APIError.http`, bytes pass through. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:25`
- (Lokal: macOS/Xcode) 3.2 Create `Sources/IndooroNetworking/StoreOffersEndpoint.swift` (`RawJSON`, timeout 10 s, `RetryPolicy.idempotentRead`; do not edit `Endpoint.swift` or `APIClient.swift`). — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:26`
- (Lokal: macOS/Xcode) 3.3 Wire contract test: decode the EP-45 OpenAPI example with the generated `Components.Schemas` type and with `StoreOffersResponse`, compare field by field (names, optionality). `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (full set) passes. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:27`
- (Lokal: macOS/Xcode) 4.1 Tests first in `MCindooroAppTests/OffersCoordinatorTests.swift` (fake `APIClientProtocol` and clock): throttle 10 minutes, one request in flight, store change discards the answer, next day hides, 6 hour limit, 503 keeps the previous copy, no fetch for the default layout, triggers (layout applied, tour start, scene active). In `ShoppingListManagerTests` (or a new file): adding an offer item changes only the list, replans through `.listChanged` during an active tour, creates a stop at the offer shelf, completion of that stop marks the offer item done, progress counts include it. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:31`
- (Lokal: macOS/Xcode) 4.2 Create `indooroApp/Managers/OffersService.swift` and `OffersCoordinator.swift` (design D4); edit `BeaconManager.swift` (one call after a server store layout was applied) and `ContentView.swift` (scene phase `active`, tour start); add `ShoppingListManager.addOffer(_:to:)` (one method; uses `OfferStopRules.canBeStop` again before inserting, so a stale UI cannot add against the rules). — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:32`
- (Lokal: macOS/Xcode) 4.3 Create `indooroApp/Views/Components/OfferCardView.swift` and `OfferTexts` (all German strings of design D6 in one place); edit `ShoppingFeatureViews.swift` (section "Aktionen in diesem Markt" in the list view and the tour preview, "Aktion: <label>" and "Aktion beendet" on offer items). Existing tokens, Dynamic Type wrapping, one accessibility element per card with the label of the spec, no markdown rendering of server text. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:33`
- (Lokal: macOS/Xcode) 4.4 Add the new files to `MCindooroApp.xcodeproj` (File > Add Files in Xcode; check `grep -c PBXFileSystemSynchronizedRootGroup MCindooroApp.xcodeproj/project.pbxproj` first). UI test identifiers `offersSection`, `offerAddStop` checked in `MCindooroAppUITests` with a stub API (launch argument as used by `UITestSupport`); screenshots at default and accessibility size as `XCTAttachment`. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:34`
- (Lokal: macOS/Xcode) 4.5 `cd swift/indooro-EinkaeuferFinal && xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (scheme and device from `xcodebuild -list` and `TESTING.md`), then `swift test` in the root package. Existing tests pass unedited. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:35`
- (Lokal: macOS/Xcode) 4.6 `grep -rn "offer" swift/indooro-EinkaeuferFinal/indooroApp --include=*.swift -i | grep -i "log\|print\|NSLog"` shows no line that logs offer text or prices. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:36`
- (Gerät: iPhone + Beacons) 6.2 Optional: with a test store that has one valid offer with a place, open the list, add the stop, start the tour and check that the route passes the offer shelf; end the offer on the server and check the note after the next fetch of a new list. Not claimed by the routine. — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:46`
- (Mensch: Team) 6.3 Answer the open questions of `design.md` (limit of 5, detour display, auto removal, wording "Aktion", offers without a list) and review the German texts of `OfferTexts`; check price display against the legal price indication requirements (team task, not decided here). — `openspec/changes/add-ios-offer-stop-in-route/tasks.md:47`

### add-backend-integration-tests-with-postgres-in-ci (EP-86, merged into eng/integration)

- (Mensch: open the PR against the target branch of CI (a pull request to `main` or a manual run) 4.5 and confirm that the step `Check that integration tests ran` is green and the artifact `backend-failsafe-reports` contains reports of the two ITs; decide about required checks, open question 2.) — `openspec/changes/archive/2026-12-12-add-backend-integration-tests-with-postgres-in-ci/tasks.md:33`

### make-backend-tests-port-safe (EP-92, merged into eng/integration)

- (Mensch: offen beim Abschluss) 0.5 Start state of the two OpenSearch classes that skip in CI: with a local `opensearch:2.9.0` on a free port (see group 5 recipe), `SEARCH_QUALITY_PORT=<port> mvn -B test -Dtest='ProductWriteVisibilityIntegrationTest,ProductReindexIntegrationTest' -Dquarkus.http.test-port=0` (heavy slot) and record the counts. Without Docker, say so in the PR and keep D3 open. Not done as a start-state run: the two classes were only run after the change (task 2.3, 26 tests, none skipped); the old resolution was not measured. — `openspec/changes/archive/2026-12-12-make-backend-tests-port-safe/tasks.md:7`
- (Lokal: Docker) 6.2 Two full runs at the same time: `/tmp/claude-0/heavy.sh` is a two-slot lock, so run `cd backend/indooro_server && mvn -B verify > /tmp/claude-0/ep92-a.log 2>&1` and the same into `-b.log` from a second worktree started within one minute of the first, each with its own Postgres on a free `DB_PORT` and OpenSearch on a free `STORE_ISOLATION_OPENSEARCH_PORT`. Neither log contains "already bound" or "Address already in use"; both end with the same test counts as a single run (record the counts). If Docker or the slots are not available, run the single `mvn -B verify` and list 6.2 as . Not done: only one full run (see 6.1); two concurrent full runs were not tried on the shared machine. — `openspec/changes/archive/2026-12-12-make-backend-tests-port-safe/tasks.md:40`
- (Mensch: offen beim Abschluss) 6.3 `python3 -I -m unittest discover -s scripts/ci -p 'test_*.py'` green (counts in the PR); `cd backend/indooro_server && mvn -B verify` (CI=true as in `ci.yaml`) green with the counts of the start state plus the new tests. Side effect to confirm in the pull request's own CI run (job `backend-test`, `target/surefire-reports`): `ProductWriteVisibilityIntegrationTest` and `ProductReindexIntegrationTest` now report tests run (not skipped) because they resolve 9200 there; say so under "Deviations" in the PR description (D3). Not ticked: local part done (scripts/ci 40 tests green; `./mvnw -B verify` with CI=true: 1305 surefire tests, 0 failures, 1 skipped, plus 8 failsafe ITs; JAVA_TOOL_OPTIONS -Xmx2560m used because of shared-machine memory). Open: the pull request own `backend-test` CI run, not available for PRs against eng/integration. — `openspec/changes/archive/2026-12-12-make-backend-tests-port-safe/tasks.md:41`

### accept-readiness-enum-additions-in-contract-ledger (EP-97, merged into eng/integration)

- (Mensch: approve the acceptance) 3.4 In the pull request a team member confirms: only admin-ui and the legacy admin scripts read `GET /api/stores/{storeId}/readiness` (the legacy scripts `backend/indooro_server/src/main/resources/META-INF/resources/admin/core.js` and `app.js` are checked for unknown-code handling), the marker names the right reference (design open question 1), and the block may go to `main` with the release. Not ticked by the routine. — `openspec/changes/archive/2026-12-12-accept-readiness-enum-additions-in-contract-ledger/tasks.md:25`

### evaluate-continuous-truth-in-positioning-lab (EP-101, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.6 Swift vector test run on a Mac if 1.4 could not run in the cloud session. — `openspec/changes/archive/2026-12-12-evaluate-continuous-truth-in-positioning-lab/tasks.md:49`

### add-swift-spatial-conformance-runner (EP-102, merged into eng/integration)

- (Lokal: macOS/Xcode) 6.5 Optional: `INDOORO_CORE_ONLY=1 swift test --filter 'Spatial'` and the full package suite on macOS give the same compared counts. — `openspec/changes/archive/2026-12-12-add-swift-spatial-conformance-runner/tasks.md:43`

### bound-pdf-parsing-time-and-memory (EP-108, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.3 answer the open questions of `design.md`. None blocks implementation; defaults stay as written. — `openspec/changes/archive/2026-12-12-bound-pdf-parsing-time-and-memory/tasks.md:5`

### extend-pdf-decoded-size-guard-to-patterns-and-type3 (EP-118, merged into eng/integration)

- (Mensch: offen beim Abschluss) 0.2 Re-check the probe of `proposal.md` (about 60 lines, scratch only, not committed): a 150 MiB inflated Type 3 glyph procedure and a 150 MiB `/FontFile2` end in `OutOfMemoryError` with `java -Xmx64m` and a plain `PDFTextStripper`; a 150 MiB tiling pattern and a 150 MiB image do not. If a pattern or image does fail on the then-current PDFBox, add it to group 2 with the same counters before going on. — `openspec/changes/archive/2026-12-12-extend-pdf-decoded-size-guard-to-patterns-and-type3/tasks.md:4`
- (Mensch: Team-Entscheid) 0.3 answer the open questions of `design.md`. None blocks implementation; defaults stay as written. — `openspec/changes/archive/2026-12-12-extend-pdf-decoded-size-guard-to-patterns-and-type3/tasks.md:5`

### improve-search-compound-query-matching (EP-96, merged into eng/integration)

- (Mensch: Team) 5.4 Answer the open questions of `design.md` (real shopper queries, ownership of the word list, Fugen elements, strictness). — `openspec/changes/archive/2026-12-12-improve-search-compound-query-matching/tasks.md:37`
- (Mensch: Betrieb) 5.5 No reindex is needed for this change; after merge, spot check "Erdbeerjoghurt" on the pilot system. — `openspec/changes/archive/2026-12-12-improve-search-compound-query-matching/tasks.md:38`

### ignore-layout-elements-without-coordinates (EP-106, merged into eng/integration)

- (Lokal: macOS/Xcode) 4.3 Run `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` on macOS; the change uses only Foundation API that exists on both platforms. — `openspec/changes/archive/2026-12-12-ignore-layout-elements-without-coordinates/tasks.md:36`

### fix-recording-marker-combining-scalars (EP-105, merged into eng/integration)

- (Lokal: macOS/Xcode) 4.3 Full `swift test` of IndooroKit in docker green. `ios.yaml` macOS job green on the PR. — `openspec/changes/archive/2026-12-12-fix-recording-marker-combining-scalars/tasks.md:33`

### ignore-non-positive-element-sizes-in-ios-graph (EP-109, merged into eng/integration)

- (Lokal: macOS/Xcode) 4.2 Run `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` on macOS and build the app target once; the change adds no platform API (Foundation `isFinite` only). — `openspec/changes/archive/2026-12-12-ignore-non-positive-element-sizes-in-ios-graph/tasks.md:38`
- (Lokal: macOS/Xcode) 4.3 Optional visual check in the simulator with a layout that has a shelf of width 0 (map drawing vs routing, open question 2); write the result into the PR, do not tick on Linux. — `openspec/changes/archive/2026-12-12-ignore-non-positive-element-sizes-in-ios-graph/tasks.md:39`

### fix-layout-decoding-number-overflow (EP-104, merged into eng/integration)

- (Lokal: macOS/Xcode) 5.1 Run `INDOORO_CORE_ONLY=1 swift test` and the full `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`; record how Foundation on macOS handles `"beaconMajor": 1e999` (the test accepts both outcomes; note which one). Optional: the app target builds (`xcodebuild`, no source in `indooroApp/` changed). — `openspec/changes/archive/2026-12-12-fix-layout-decoding-number-overflow/tasks.md:43`
- (Mensch: Team) 5.2 Answer Open questions 1 to 5 of `design.md` (UInt16 range at decode, numeric strings, fractions, footprint loop clamp, element bound); record the decisions in the PR or open follow-up queue rows. — `openspec/changes/archive/2026-12-12-fix-layout-decoding-number-overflow/tasks.md:44`

### complete-compound-word-list-for-common-products (EP-110, merged into eng/integration)

- (Mensch: Budget bestätigen) 4.1a TD-20: only if the team wants the removed lines: raise `tokens.compound` `max` in `budgets.json` in a separate commit (`revision` incremented, `changeReason`, measured value with command and date). Not done by the routine. — `openspec/changes/archive/2026-12-12-complete-compound-word-list-for-common-products/tasks.md:31`
- (Mensch: Betrieb) 5.4 On the pilot after the backend release: build a new index version (`POST /api/admin/index/reindex`), compare counts, check `wasser`, `Mineralwasser`, `Toilettenpapier` in the shopper search, activate the alias, keep the old index until accepted (`SEARCH_REINDEX.md` steps 1 to 4). Combine with the reindex of any other change that alters index settings (EP-44) in the same release if it is due. — `openspec/changes/archive/2026-12-12-complete-compound-word-list-for-common-products/tasks.md:39`
- (Mensch: Team) 5.5 Answer the open questions of `design.md` (pilot product names, ownership of list and fixture, `kuchen` and the other left-out ambiguous words, the budget TD-20). — `openspec/changes/archive/2026-12-12-complete-compound-word-list-for-common-products/tasks.md:40`

### bound-code-built-element-geometry-in-ios-graph (EP-113, merged into eng/integration)

- (Lokal: macOS/Xcode) 3.6 `swift test` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` on macOS (compiles the Apple-only `IndooroPositioning` with the changed `PositioningEngine.swift`), then build the app target once. Do not tick on Linux. — `openspec/changes/archive/2026-12-12-bound-code-built-element-geometry-in-ios-graph/tasks.md:35`

### extract-search-quality-availability-decision (EP-115, merged into eng/integration)

- (Mensch: Team) 4.4 Answer the open questions of `design.md` (`@RequiresOpenSearch`, PostgreSQL copies, shared probe). — `openspec/changes/archive/2026-12-12-extract-search-quality-availability-decision/tasks.md:31`

### lazy-load-store-only-editor-panels (EP-112, merged into eng/integration)

- (Mensch: Baselines prüfen) 5.3 The visual screenshot `layout-editor` (`admin-ui/tests/browser/visual/screens.spec.ts`) must be unchanged: same section order, no layout shift after load. In the cloud sandbox 49 of 51 screenshots differ before any change (EP-111 task 4.3), so a human runs `npm run test:visual` in CI or locally and compares; a changed baseline is a defect of this change unless the person confirms it in the PR. — `openspec/changes/archive/2026-12-12-lazy-load-store-only-editor-panels/tasks.md:39`

### add-read-only-editor-mode-for-viewers (EP-85, merged into eng/integration)

- (Mensch: Rollen prüfen) 4.4 With a real Keycloak user of role `store-viewer` on a test stack: open the editor of the assigned store, confirm the wording of the banner (design open question 1), and that a forced `POST` is still answered 403. — `openspec/changes/archive/2026-12-12-add-read-only-editor-mode-for-viewers/tasks.md:38`

### record-replay-binary-provenance (EP-107, merged into eng/integration)

- (Mensch: check the first `benchmark.yaml` run on the PR in GitHub Actions: `replay-binary` prints a `tree=` that equals the PR checkout and the smoke job passes with `require`) 5.3 . — `openspec/changes/archive/2026-12-12-record-replay-binary-provenance/tasks.md:39`

### add-layout-version-retention (EP-90, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.4 TD-21: value of `indooro.retention.layout-versions-per-store`. Does not block the implementation; the step ships off. — `openspec/changes/archive/2026-12-12-add-layout-version-retention/tasks.md:6`
- (Mensch: offen beim Abschluss) 5.2 Replace "Open question 3" remarks: add one line "Retention: see `add-layout-version-retention` (EP-90)" to `openspec/changes/archive/2026-12-12-add-layout-save-concurrency-and-history/design.md` and `.../add-layout-publish-workflow/design.md` only if those changes are not archived. — `openspec/changes/archive/2026-12-12-add-layout-version-retention/tasks.md:37`
- (Mensch) 6.2 Measure on the pilot database to inform TD-21: `select store_id, count(*), pg_size_pretty(sum(pg_column_size(layout_json))) from layout_versions group by store_id order by 2 desc;`. Record the result in the PR; do not write it into the default. — `openspec/changes/archive/2026-12-12-add-layout-version-retention/tasks.md:42`

### consolidate-backend-test-service-reachability-probes (EP-119, merged into eng/integration)

- (Mensch: Team) 4.4 Answer the open questions of `design.md` (PerfOpenSearch decision, PostgreSQL inline CI decisions, HTTP probes in the guard, `@RequiresOpenSearch`). — `openspec/changes/archive/2026-12-12-consolidate-backend-test-service-reachability-probes/tasks.md:35`

### fix-no-truth-warning-for-continuous-only-recordings (EP-120, merged into eng/integration)

- (Mensch: offen beim Abschluss) 0.3 Archive order (human step): this change MODIFIES a requirement of EP-64 `harden-field-scripts`, which must be archived first. The MODIFIED text copies EP-64's requirement in full and only appends the origin sentences. Before archiving, diff it against EP-64's current delta and note differences in the PR under "Deviations". EP-64's own files are not edited. — `openspec/changes/archive/2026-12-12-fix-no-truth-warning-for-continuous-only-recordings/tasks.md:5`

### make-aisle-label-at-total-for-non-finite-input (EP-131, merged into eng/integration)

- (Mensch: archive order) 3.4 `positioning-lab` exists only in the unarchived change `add-lab-aisle-correctness-metric`. Archive that change first, then this one, so the ADDED requirement merges into an existing capability. Do not run `openspec archive` in this change. — `openspec/changes/archive/2026-12-12-make-aisle-label-at-total-for-non-finite-input/tasks.md:23`

### label-lab-aisle-figure-in-csv-export (EP-137, merged into eng/integration)

- (Mensch: archive order) 3.5 `positioning-lab` exists only in the unarchived change `add-lab-aisle-correctness-metric`. Archive that change first, then this one. Do not run `openspec archive` in this change. — `openspec/changes/archive/2026-12-12-label-lab-aisle-figure-in-csv-export/tasks.md:27`

### make-runaway-pdf-parse-threads-visible (EP-126, merged into eng/integration)

- (Mensch: Team-Entscheid) 0.3 answer the open questions of `design.md`. None blocks implementation. — `openspec/changes/archive/2026-12-12-make-runaway-pdf-parse-threads-visible/tasks.md:5`

### add-ci-gates-for-simulated-outputs (EP-84, merged into eng/integration)

- (Mensch: decide whether the delivered sprint report is updated, open question 1) 6.2 Remove the xfail marker of 2.9. Commit the six regenerated files taken from that artefact (JSON and five PNGs) in a separate commit `chore(research): regenerate simulated beacon-signal results`; re-read section 2 of `RESULTS.md` against the new JSON and correct every changed number (list old and new values in the PR); add the date note from 5.2. Do not edit `SPRINT-BEACON-RESULTS.md`. . — `openspec/changes/add-ci-gates-for-simulated-outputs/tasks.md:48`

### stabilize-ios-store-card-opening-in-ui-tests (EP-121, merged into eng/integration)

- (Mensch: offen beim Abschluss) 6.2 CI-provable: consecutive green runs of `swift-tests` on this branch (how many: open question 4; propose 5 in the PR and let the team decide) (re-run via `gh api -X POST repos/htl-leo-itp-25-27-4-5bhitm/indooro/actions/runs/<id>/rerun`), each log with the `READINESS` lines and the runner load step. Record run ids and, per run, the largest single evaluation duration. If any run is red in `openStoreLayout` or the XXL test, attach its trace to the PR and answer H1 to H3 of `design.md` with it (late card yes/no, card part versus map part); this is a finding, not a failure of the task. — `openspec/changes/archive/2026-12-12-stabilize-ios-store-card-opening-in-ui-tests/tasks.md:42`
- (Lokal: macOS/Xcode) 6.3 Alternative or addition to 6.2 on a Mac: `sh scripts/ios/run-ui-tests.sh` once with `UI_TEST_ONLY=MCindooroAppUITests/AccessibilityUITests`, and `UI_TEST_ONLY=MCindooroAppUITests/AnchorScanUITests`; paste the `READINESS` lines. Not to be ticked by the cloud session. — `openspec/changes/archive/2026-12-12-stabilize-ios-store-card-opening-in-ui-tests/tasks.md:43`
- (Mensch: team) 6.4 Answer the open questions of `design.md` (MapKit-free overview in `-uiTesting`, test retry, symlink target, number of runs, XXL list follow-up). — `openspec/changes/archive/2026-12-12-stabilize-ios-store-card-opening-in-ui-tests/tasks.md:44`

### limit-admin-ui-route-js-in-bundle-budget (EP-142, merged into eng/integration)

- (Mensch: Team bestaetigt die +10 Prozent und die offenen Fragen 1 und 2 aus design.md.) 4.5 — `openspec/changes/archive/2026-12-12-limit-admin-ui-route-js-in-bundle-budget/tasks.md:32`

### add-net-of-initial-route-js-to-bundle-budget (EP-147, merged into eng/integration)

- (Mensch: Team bestaetigt die Rundungsregel (1000 unter 50000, sonst 5000) 4.5 und die Fragen 2 bis 4 aus design.md.) — `openspec/changes/archive/2026-12-12-add-net-of-initial-route-js-to-bundle-budget/tasks.md:36`

### hide-unavailable-products-in-offline-store-package (EP-152, merged into eng/integration)

- (Mensch: Team-Entscheid, does not block 0 to 4.3) 4.4 TD-26: decide A, B or C for `UNAVAILABLE` products; a follow-up change is planned after the answer. — `openspec/changes/archive/2026-12-12-hide-unavailable-products-in-offline-store-package/tasks.md:30`

### reject-non-finite-figures-in-positioning-verdict (EP-163, merged into eng/integration)

- (Mensch: archive order) 3.4 `positioning-strategy` exists only in the unarchived change `add-positioning-strategy-interface`. Archive that change first, then this one. Do not run `openspec archive` in this change. — `openspec/changes/archive/2026-12-12-reject-non-finite-figures-in-positioning-verdict/tasks.md:23`

### strip-punctuation-before-compound-split (EP-172, merged into eng/integration)

- (Lokal: Docker/CI; no Docker in the cloud routine, so the CI run is the measurement.) 3.2 Measure whether a quality row discriminates: with OpenSearch available (CI job `backend` of `.github/workflows/ci.yaml`, or own container `opensearchproject/opensearch:2.9.0`, port via `STORE_ISOLATION_OPENSEARCH_PORT`), run `SearchQualityTest` once before and once after 2.2 with the temporary row `Erdbeerjoghurt! 500g,95,compound-query` (no comma: `SearchQualityData` splits each line on `,` without quoting, so `Erdbeerjoghurt, 500g` would be read as extra columns). If the outcome is identical, do not commit the row and leave `queries.csv` and `baseline.json` untouched (design D4). If it differs, commit the row and raise only the affected `compound-query` figures in `baseline.json` to the measured values (the `queries` count of the kind becomes 14), never lower any figure, and name the shared-gate change in the PR. If the CI measurement cannot be obtained, no row is added and the PR says so. — `openspec/changes/archive/2026-12-12-strip-punctuation-before-compound-split/tasks.md:22`

### keep-all-run-origins-in-lab-export-and-reimport (EP-165, merged into eng/integration)

- (Mensch: archive order) 3.7 `positioning-lab` is not archived yet; archive `add-positioning-lab`, `add-lab-aisle-correctness-metric` and the other earlier Lab changes first, then this one. Do not run `openspec archive` in this change. — `openspec/changes/archive/2026-12-12-keep-all-run-origins-in-lab-export-and-reimport/tasks.md:33`

### reject-same-beacon-placed-twice-under-alias-ids-in-layout-validator (EP-180, merged into eng/integration)

- (Mensch: optional) 4.6 probe stored layouts for alias pairs, for example `select id from layout_versions lv, jsonb_array_elements(lv.layout_json->'elements') e where e->>'type'='beacon' group by id, btrim(coalesce(nullif(btrim(e->>'beaconId'),''),nullif(btrim(e->>'beaconCode'),''),e->>'identityKey')) having count(*) > 1;` (column names to be checked against the Flyway schema; read-only). — `openspec/changes/archive/2026-12-12-reject-same-beacon-placed-twice-under-alias-ids-in-layout-validator/tasks.md:40`

## Merged changes without open tagged tasks

unify-ble-channel-model (EP-25)
add-simulation-sensitivity-studies (EP-26)
fix-engineering-doc-drift (EP-30)
add-backend-property-tests (EP-68)
fix-pdf-export-long-product-ids (EP-99)
return-problem-envelope-for-admin-bulk-and-index-errors (EP-123)
define-spatial-store-model (EP-02, archiviert 2026-12-07)
stabilize-beacon-lab-tests-under-load (EP-103, archiviert 2026-12-07)
fix-remaining-doc-path-drift (EP-98, archiviert 2026-12-07)
fix-ops-script-test-discovery (EP-95, archiviert 2026-12-07)
split-editor-shared-contracts-chunk (EP-111, archiviert 2026-12-07)
add-lab-aisle-correctness-metric (EP-87, archiviert 2026-12-07)
add-generator-validator-parity-check (EP-94, archiviert 2026-12-07)
make-by-ids-endpoint-init-non-trapping (EP-117, archiviert 2026-12-07)
return-problem-envelope-for-availability-bulk-errors (EP-128, archiviert 2026-12-07)
prove-jqwik-shrinking-and-seed-replay (EP-125, archiviert 2026-12-07)
drop-unassertable-process-scenarios-from-specs (EP-127, archiviert 2026-12-07)
scan-benchmark-docs-for-production-claims (EP-136, archiviert 2026-12-07)
keep-items-before-first-header-in-legacy-pdf-to-json (EP-164, archiviert 2026-12-07)

## Added 2026-12-06 16:35 UTC by the orchestrator run (session_01HmikhSU26Uc3a8YjPjnd1i)

- **EP-55 improve-admin-ui-accessibility, PR #376 (Mensch: Baselines prüfen):** CI run 47671858817 (head 3bd881de): functional+a11y 436/0, but 6 visual screenshots differ beyond the 11 already red on eng/integration: dashboard (390x844, 768x1024, 1440x900, dark 390, dark 1440) and store-detail 390x844. The cloud session cannot download CI artifacts (blob storage host blocked by the egress policy), so the routine could not inspect them. Step: open the `admin-ui-playwright` artifact of that run, compare expected/actual/diff; if intended (a11y focus/heading/layout fixes of EP-55), commit the CI actual images as new baselines in #376 and merge; otherwise report the regression. EP-82 waits on EP-55.
- **EP-06 gridBayes (TD-18) and EP-07 aisle confidence (TD-19):** team decisions in backlog.yaml; both PRs (#427, #429) stay draft.
- **EP-48 add-admin-audit-log, PR #371 (Mensch: Baselines prüfen, task 6.4):** CI functional+a11y green (449); 3 store-detail screenshots (390x844, 768x1024, 1440x900) are taller because of the new audit section (width overflow fixed: 390 px). Same step as EP-55: inspect the `admin-ui-playwright` artifact, commit the CI actual images as baselines in #371 if intended, then merge.
- **Process (team decision proposed):** the cloud routine cannot download Actions artifacts (blob host blocked by the egress policy), so every intended visual change waits for a human. Options: allow `*.blob.core.windows.net` for the routine environment, or let the admin-ui-browser job commit the actual/diff PNGs of failing visual tests to an `eng/visual-diffs/<pr>` branch.
- **EP-66 add-beacon-inventory-import, PR #385 (Mensch: Baselines prüfen):** CI functional+a11y green (426); 4 beacons screenshots differ (768x1024 and 1440x900, beacons and beacons empty) from the new "CSV-Import" toolbar button (5.2). Same step: inspect artifact of run 47676476177, commit CI actual images as baselines in #385 if intended, merge.
- **eng/integration visual baseline drift (Mensch: Baselines prüfen):** the `admin-ui-browser` visual project has 11 failures on every branch since before 18:00Z on 2026-12-06 (seen on runs for a37ac6f5, 117a4f93, 92551cfa, e4ecf09b): `products` and `products empty` (390x844, 768x1024, 1440x900) and `layout-editor` (390x844, 768x1024, 1440x900, dark 390, dark 1440). The pages are taller than the baseline (products 390: 1586 -> 1925 px, layout-editor 390: 4272 -> 6107 px), so this looks like intended new sections from merged changes, not rendering noise. Step: open the `admin-ui-playwright` artifact of a recent eng/integration-based run (e.g. job 146237672466), compare expected/actual/diff; if intended, commit the CI actual images as new baselines in one PR against eng/integration; otherwise report the regression. Until then every PR's visual result is read as "only the 11 pre-existing", which can hide a new regression on these two screens.
