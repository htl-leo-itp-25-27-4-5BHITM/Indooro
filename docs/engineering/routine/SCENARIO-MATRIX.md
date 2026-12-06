# Scenario matrix of merged changes

Owner rule: `docs/engineering/CLOUD-ROUTINE.md` section 3e. One row per `#### Scenario:` of every change with backlog status `merged` or `merged-open-human-tasks`. A `fehlt` row becomes a test task for the lane's next writer. Maintained by the scenario-matrix support agent; the course check samples this file.

Legend: `fehlt` = no test asserts the THEN. Tagged = an open `(Lokal/Geraet/Mensch)` task or another change owns the scenario (task number named). `partial` = a test exists but does not assert the whole THEN. `CI-Schritt` = a workflow step checks it, no test.

Test paths are relative to `backend/indooro_server/src/test/java/at/htl/` for Java names without a path, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/` for Swift names without a path; the audit sections abbreviate classes as explained in their header line (source audits under `docs/engineering/review/`).

## Summary

| Change | Scenarios | Covered | Tagged | fehlt | partial |
|---|---|---|---|---|---|
| EP-01 port-navigation-core-to-linux | 22 | 17 | 4 | 1 | 0 |
| EP-02 define-spatial-store-model | 39 | 37 | 1 | 0 | 1 |
| EP-03 extend-recording-format-provenance | 32 | 32 | 0 | 0 | 0 |
| EP-05 add-positioning-strategy-interface | 27 | 25 | 2 | 0 | 0 |
| EP-08 add-simulation-lab-core | 30 | 30 | 0 | 0 | 0 |
| EP-09 add-positioning-benchmark-harness | 34 | 34 | 0 | 0 | 0 |
| EP-10 import-external-ble-datasets | 23 | 23 | 0 | 0 | 0 |
| EP-12 add-layout-reachability-validation | 24 | 21 | 3 | 0 | 0 |
| EP-13 add-floorplan-vector-import | 22 | 21 | 1 | 0 | 0 |
| EP-15 add-catalog-import-sessions | 27 | 27 | 0 | 0 | 0 |
| EP-17 evaluate-beacon-plans-by-simulation | 26 | 26 | 0 | 0 | 0 |
| EP-20 add-layout-save-concurrency-and-history | 12 | 11 | 0 | 0 | 1 |
| EP-21 add-catalog-stable-product-key | 20 | 20 | 0 | 0 | 0 |
| EP-25 unify-ble-channel-model | 18 | 18 | 0 | 0 | 0 |
| EP-27 add-motion-simulation-for-pdr | 23 | 23 | 0 | 0 | 0 |
| EP-28 extend-ci-test-coverage | 15 | 14 | 1 | 0 | 0 |
| EP-29 add-positioning-lab-headless-cli | 22 | 22 | 0 | 0 | 0 |
| EP-30 fix-engineering-doc-drift | 12 | 12 | 0 | 0 | 0 |
| EP-38 optimize-shopping-route-order | 25 | 25 | 0 | 0 | 0 |
| EP-41 add-offline-store-package | 28 | 25 | 2 | 0 | 1 |
| EP-42 improve-product-search-relevance | 16 | 13 | 0 | 0 | 3 |
| EP-47 add-privacy-and-retention-controls | 20 | 20 | 0 | 0 | 0 |
| EP-50 unify-api-error-model | 19 | 18 | 0 | 0 | 1 |
| EP-56 add-admin-ui-e2e-suite | 10 | 3 | 6 | 1 | 0 |
| EP-58 add-synthetic-store-generator | 21 | 21 | 0 | 0 | 0 |
| EP-63 compare-positioning-technologies-study | 16 | 14 | 0 | 1 | 1 |
| EP-64 harden-field-scripts | 22 | 22 | 0 | 0 | 0 |
| EP-65 add-recording-anonymisation-tool | 18 | 18 | 0 | 0 | 0 |
| EP-67 add-contract-compatibility-check | 16 | 16 | 0 | 0 | 0 |
| EP-68 add-backend-property-tests | 16 | 13 | 0 | 3 | 0 |
| EP-71 add-local-dev-stack | 14 | 10 | 3 | 0 | 1 |
| EP-86 add-backend-integration-tests-with-postgres-in-ci | 15 | 15 | 0 | 0 | 0 |
| EP-97 accept-readiness-enum-additions-in-contract-ledger | 12 | 7 | 5 | 0 | 0 |
| **Total** | 696 | 653 | 28 | 6 | 9 |

Not yet recorded: none

## EP-01 port-navigation-core-to-linux

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-01 | App logic is covered by an XCTest target and CI | Decoding regression | swift/.../IndooroNetworkingTests/GeneratedContractDecodingTests (decodes `MobileLayoutResponse` from fixtures, fails on a renamed field); run by ios.yaml macOS job |
| EP-01 | App logic is covered by an XCTest target and CI | Windows contributor | CI-Schritt: `.github/workflows/ios.yaml` macOS job runs `swift test` (workflow, no test) |
| EP-01 | App logic is covered by an XCTest target and CI | Navigation logic change without a Mac | CI-Schritt: `.github/workflows/swift-linux.yaml` (path filter `Packages/IndooroKit/**`, job `swift-core-linux`) plus ios.yaml; workflow, no test |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Linux build of the portable set | CI-Schritt: swift-linux.yaml "Build including tests"; manifest `Package.swift` `coreOnly` target list (no test asserts `swift package describe`) |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Replay parser and core on Linux | IndooroNavigationTests/NavigationReplayTests::testRecordLinesRoundTripThroughJSONLines, ::testWrongAisleCausesExactlyOneReroute (run in swift-linux.yaml) |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Forbidden import reintroduced | **fehlt** (Linux build fails on an Apple-only import by compiler behaviour; no test or script asserts it) |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Apple target set unchanged | Lokal 9.2 (macOS `swift test`, count >= 402) |
| EP-01 | Vector helper functions come from a shim only where the simd module is missing | Equivalence with the system module | IndooroModelsTests/SIMDShimTests::testEquivalenceWithSystemSIMD (compares with `simd` on Apple only) |
| EP-01 | Vector helper functions come from a shim only where the simd module is missing | Zero vector | IndooroModelsTests/SIMDShimTests::testZeroVector |
| EP-01 | Vector helper functions come from a shim only where the simd module is missing | Apple build does not compile the shim | IndooroModelsTests/SIMDShimTests::testGlobalFunctionsResolve (partial: resolution is not asserted per module); Lokal 9.2 |
| EP-01 | Nearest graph node selection is deterministic | Point between two free cells | IndooroNavigationTests/NearestNodeTieBreakTests::testPointBetweenTwoFreeCellsReturnsSmallerId; `swift-linux.yaml` step "Repeat navigation tests in separate processes" |
| EP-01 | Nearest graph node selection is deterministic | Four equidistant cells | IndooroNavigationTests/NearestNodeTieBreakTests::testCornerSharedByFourCellsReturnsSmallestRowMajorId |
| EP-01 | Nearest graph node selection is deterministic | Strictly nearer node wins | IndooroNavigationTests/NearestNodeTieBreakTests::testStrictlyNearerNodeWinsRegardlessOfId, ::testNodesInsideToleranceResolveToSmallerIdAndOutsideToNearer |
| EP-01 | Linux CI job gates the portable package | Failing test | CI-Schritt: swift-linux.yaml "Test summary is present and has no failures" (workflow, no test) |
| EP-01 | Linux CI job gates the portable package | Silent test loss | CI-Schritt: swift-linux.yaml "Executed test count is at least 200" (workflow, no test) |
| EP-01 | Linux CI job gates the portable package | Unrelated change | CI-Schritt: swift-linux.yaml `paths:` filter (workflow, no test) |
| EP-01 | Cross-platform float tolerances are documented and used by baseline tests | Replay determinism stays exact | IndooroNavigationTests/NavigationReplayTests::testReplayingTheSameFixtureTwiceYieldsIdenticalMetrics |
| EP-01 | Cross-platform float tolerances are documented and used by baseline tests | Cross-platform baseline | IndooroNavigationTests/ReplayToleranceTests::testEqualAndWithinTolerancePass, ::testOutsideToleranceIsReportedWithToleranceClass |
| EP-01 | Engine sources and test helpers exist once | Duplicate scan | scripts/ci/test_scenario_gaps.py::SwiftDuplicateScan::test_no_identical_swift_files_across_test_trees, ::test_scan_reports_identical_helper_files (failing fixture) |
| EP-01 | Engine sources and test helpers exist once | Root package still compares pipelines | Lokal 9.2 (macOS root `swift test`, `IndooroPositioningCompareTests`) |
| EP-01 | Navigation core behaviour is unchanged by the port | Replay metrics before and after | Lokal 6.2 / 9.2 (macOS before/after comparison of `REPLAY` lines) |
| EP-01 | Navigation core behaviour is unchanged by the port | App still builds | Lokal 9.2 (`xcodebuild build` on macOS) |

## EP-02 define-spatial-store-model

Status merged. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-02 | The spatial model is derived from the layout JSON and never stored | Element order does not matter | DerivationScenarios::test_element_order_does_not_matter |
| EP-02 | The spatial model is derived from the layout JSON and never stored | No stored graph | DerivationScenarios::test_no_stored_graph |
| EP-02 | Coordinate frame, unit and grid | Fractional grid size | DerivationScenarios::test_fractional_grid_size |
| EP-02 | Coordinate frame, unit and grid | Degenerate grid | DerivationScenarios::test_degenerate_grid |
| EP-02 | Blocking depends on the element type | Types on a 6 by 3 grid | DerivationScenarios::test_types_on_6x3_grid |
| EP-02 | Blocking depends on the element type | Invalid size | DerivationScenarios::test_invalid_size |
| EP-02 | Footprint of an element | Unrotated fractional position | DerivationScenarios::test_unrotated_fractional_position |
| EP-02 | Footprint of an element | Thin wall | DerivationScenarios::test_thin_wall |
| EP-02 | Footprint of an element | Shelf rotated by 90 degrees | DerivationScenarios::test_shelf_rotated_90 |
| EP-02 | Footprint of an element | Shelf rotated 45 degrees about a grid corner | DerivationScenarios::test_shelf_rotated_45_about_grid_corner |
| EP-02 | Footprint of an element | Thin rotated wall between two columns | DerivationScenarios::test_thin_rotated_wall_between_two_columns |
| EP-02 | Footprint of an element | Diagonal obstacle | DerivationScenarios::test_diagonal_obstacle |
| EP-02 | Footprint of an element | Exact edge contact | DerivationScenarios::test_exact_edge_contact |
| EP-02 | Footprint of an element | Element outside the grid | DerivationScenarios::test_element_outside_grid |
| EP-02 | Walkable cells and graph | Single shelf | DerivationScenarios::test_single_shelf |
| EP-02 | Walkable cells and graph | Cells outside the store boundary | DerivationScenarios::test_cells_outside_store_boundary |
| EP-02 | Walkable cells and graph | Partial plan with unfinished walls | DerivationScenarios::test_partial_plan_with_unfinished_walls |
| EP-02 | Connected components | Wall splits the floor | DerivationScenarios::test_wall_splits_the_floor |
| EP-02 | Entrance cells | Entrance on free floor | DerivationScenarios::test_entrance_on_free_floor |
| EP-02 | Entrance cells | Entrance walled in | DerivationScenarios::test_entrance_walled_in |
| EP-02 | Target elements and shelf access cells | Long side, tie by node id | DerivationScenarios::test_long_side_tie_by_node_id |
| EP-02 | Target elements and shelf access cells | Access angle selects the side | DerivationScenarios::test_access_angle_selects_side |
| EP-02 | Target elements and shelf access cells | Shelf behind a wall | DerivationScenarios::test_shelf_behind_wall |
| EP-02 | Target elements and shelf access cells | Reachable side preferred | DerivationScenarios::test_reachable_side_preferred |
| EP-02 | Aisle segments | Two shelf blocks form one vertical aisle | DerivationScenarios::test_two_shelf_blocks_form_one_vertical_aisle |
| EP-02 | Aisle segments | Open room has no aisle | DerivationScenarios::test_open_room_has_no_aisle |
| EP-02 | Aisle segments | Id stays stable when another aisle is added | DerivationScenarios::test_aisle_id_stays_stable |
| EP-02 | Conformance vectors are the contract between implementations | Reference runs all vectors | VectorScenarios::test_reference_runs_all_vectors (+ CI step `run_vectors.py --check`) |
| EP-02 | Conformance vectors are the contract between implementations | Malformed vector file | VectorScenarios::test_malformed_vector_missing_expected_fails, ::test_malformed_vector_unknown_provenance_fails |
| EP-02 | Conformance vectors are the contract between implementations | Rule change without vector change | VectorScenarios::test_rule_change_without_vector_change_fails |
| EP-02 | Reference implementation and CI | Pull request touches a vector | VectorScenarios::test_workflow_runs_on_spatial_paths (structural, see Notes) |
| EP-02 | Divergences of existing implementations are recorded | Divergence scan | DivergenceScenarios::test_divergence_scan_lists_layouts_and_exits_zero |
| EP-02 | Divergences of existing implementations are recorded | Known defect documented | DivergenceScenarios::test_known_defect_anchor_is_blocked_by_java_rule_only |
| EP-02 | Layout grid and scale are explicit | Layout is loaded by mobile app | Lokal (Swift): `LayoutGraphSnapshotTests`, `RoutingTests`; not run here |
| EP-02 | Layout grid and scale are explicit | Physical scale is needed | Documentation rule only (README/spec convention, no behaviour); `spatial/README.md` states the scale |
| EP-02 | Layout grid and scale are explicit | Distance in metres from layout units | PARTIAL: DerivationScenarios::test_grid_cell_size_is_one_layout_unit (grid has no scale factor); the client distance computation is not tested here — gap stays open |
| EP-02 | Layout objects include routable access semantics | Product maps to shelf slot | Vectors `components-and-access.json` via Python, Java and TypeScript runners (access cell next to the shelf, never inside); iOS part Lokal (`UnreachableShelfTests`) |
| EP-02 | Layout objects include routable access semantics | Shelf has access angle metadata | DerivationScenarios::test_access_angle_selects_side + vector `access-angle-0-90-180-270` |
| EP-02 | Layout objects include routable access semantics | Access cell is derived, not stored | test_no_stored_graph + all three vector runners agree on the same vectors |

## EP-03 extend-recording-format-provenance

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-03 | Recordings carry anonymous session metadata | Recording with scenario, marker and sync mark | RecordingMetadataTests::testSessionSyncAndMarkerRoundTrip, ::testMetadataHelpersProduceFormatConformValues |
| EP-03 | Recordings carry anonymous session metadata | Old recording without session line | RPT::testV2SessionStillDecodesWithoutProvenance; valid/v2-no-session in all runners |
| EP-03 | Recordings carry anonymous session metadata | Anonymization check of the new lines | CK::test_session_sync_and_marker_lines_are_accepted, ::test_every_valid_sample_passes |
| EP-03 | Recordings carry anonymous session metadata | Provenance does not change the replay | RPT::testReplayEqualForV2AndV3SessionVariants; RecordingMetadataTests::testReplayIgnoresSessionAndSyncLines |
| EP-03 | Version 3 keeps the JSON Lines structure | Minimal valid file | RC::test_every_valid_sample_passes_and_matches_its_summary (valid/v3-measured-minimal) |
| EP-03 | Version 3 keeps the JSON Lines structure | Session is not the first line | RC::test_every_invalid_sample... (invalid/v3-session-not-first); CK::test_session_must_be_first_and_unique_in_v3 |
| EP-03 | Version 3 keeps the JSON Lines structure | Two session lines | RC (invalid/v3-two-sessions); CK::test_session_must_be_first_and_unique_in_v3 |
| EP-03 | Every version 3 recording declares its origin | Missing origin | RC (invalid/v3-missing-origin); CK::test_origin_is_required_and_must_be_known |
| EP-03 | Every version 3 recording declares its origin | Unknown origin | RC (invalid/v3-unknown-origin); LAB "an unrecognized declared origin is an error and never guessed as real"; RPT::testUnrecognizedOriginRawValueThrows |
| EP-03 | Provenance block per origin | Simulated recording | RC (valid/v3-simulated); CK::test_session_per_origin_passes; RPT::testSimulatedSessionDecodesSourceEnvironmentAndBeacons |
| EP-03 | Provenance block per origin | Simulated recording without source | RC (invalid/v3-simulated-without-source); CK::test_provenance_block_rules |
| EP-03 | Provenance block per origin | External recording without licence | RC (invalid/v3-external-without-licence); CK::test_provenance_block_rules |
| EP-03 | Provenance block per origin | Measured recording carrying a source | RC (invalid/v3-measured-with-source); CK::test_provenance_block_rules |
| EP-03 | Provenance block per origin | Bad parameter hash | RC (invalid/v3-bad-parameter-hash); CK::test_provenance_block_rules; AG::test_origin_blocks_agree_on_generated_variants |
| EP-03 | Receiver and environment | Environment with free text | RC (invalid/v3-environment-extra-key); CK::test_receiver_environment_and_beacons |
| EP-03 | Declared beacon configuration | Beacon item without position | RC (invalid/v3-beacons-item-without-x); CK::test_receiver_environment_and_beacons |
| EP-03 | Declared beacon configuration | Replay ignores the declaration | RPT::testReplayIgnoresDeclaredBeaconsThatDifferFromTheLayout |
| EP-03 | Truth kind | Continuous truth with marker | RC (invalid/v3-truth-continuous-with-marker); CK::test_truth_kind |
| EP-03 | Truth kind | Marker count | LAB "scenario Marker count..."; RC::test_simulated_sample_counts_markers_not_continuous_truth; RPT::testContinuousTruthLinesDoNotFeedMarkerBasedMetrics |
| EP-03 | Anonymity holds for every origin | Device name in a measured recording | RC (invalid/v3-denied-key-device-name); CK::test_denied_keys_are_named_in_every_provenance_object; AG::test_denied_keys_are_rejected_by_both |
| EP-03 | Anonymity holds for every origin | E-mail address in a citation | RC (invalid/v3-citation-with-email); CK::test_citation_is_the_only_free_text_and_is_guarded |
| EP-03 | Readers accept version 2 and resolve its origin | Renaming a legacy recording | RC::test_file_name_never_changes_the_origin; LAB origin-resolution table; RPT::testOriginResolutionTable; ReplayOutputTests::testIdenticalBytesUnderTwoNamesResolveTheSame |
| EP-03 | Readers accept version 2 and resolve its origin | Nameless streamed input | origin-resolution.json case `v3-measured-nameless-stream` (RC::test_shared_origin_table_passes, LAB, RPT::testOriginResolutionTable); scripts/field/test_analyze_walk.py (UNBEKANNT in report) |
| EP-03 | Readers accept version 2 and resolve its origin | File name does not override version 3 | RC::test_file_name_never_changes_the_origin; table case `v3-measured-with-synthetic-prefix` |
| EP-03 | Readers accept version 2 and resolve its origin | Unknown schema version | LAB "an unknown schema version keeps the warning and is read like version 3"; RC (invalid/v3-schema-version-4) |
| EP-03 | Conformance samples and runners | All runners agree | RC::test_every_valid_sample_passes_and_matches_its_summary; RCT::testValidSamplesParseAndMatchTheSummary; LAB valid sample tests |
| EP-03 | Conformance samples and runners | A new rule without a sample | RC::test_every_rule_has_an_invalid_sample |
| EP-03 | Conformance samples and runners | Reader tolerates what the schema rejects | RCT::testInvalidSamplesFollowTheSwiftReaderExpectation (invalid/v3-unknown-line-type); AG::test_unknown_line_type_is_rejected_by_both |
| EP-03 | Writers emit the origin that matches their data | Rehearsal generator | scripts/field/test_make_synthetic_recordings.py::test_session_declares_the_simulated_origin_and_a_complete_source, ::test_rerun_is_byte_identical_including_the_hash, ::test_every_file_passes_the_anonymization_check |
| EP-03 | Writers emit the origin that matches their data | Anonymizing keeps origin | scripts/field/test_anonymize_recording.py::test_v3_sessions_keep_origin_and_source_unchanged |
| EP-03 | Lab data origin and roles cover all origins | Import of an external recording | LAB "the source of a /3 file is shown in the summary and kept in the provenance"; valid/v3-external |
| EP-03 | Lab data origin and roles cover all origins | Shadow lines | LAB "shadow lines are counted, produce an info issue and no unknown-type warning" |

## EP-05 add-positioning-strategy-interface

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-05 | Positioning strategies implement one interface | Estimate without observations | TS::testEstimateWithoutObservations; PE::testEstimateWithoutObservationsIsEmptyForEveryStrategy |
| EP-05 | Positioning strategies implement one interface | Optional uncertainty fields stay empty for the baseline | TS::testOptionalFieldsStayEmpty |
| EP-05 | Positioning strategies implement one interface | Interface builds on Linux | swift-linux.yaml job (build + 200+ tests); all of the above run in it |
| EP-05 | The current pipeline is the strategy trilateration without behaviour change | Golden trace of the synthetic test room | GT::testSyntheticTestraumFixture (+ 11 further traces) |
| EP-05 | The current pipeline is the strategy trilateration without behaviour change | Golden traces on Linux | GT (tolerance policy of TESTING.md), run in swift-linux.yaml |
| EP-05 | The current pipeline is the strategy trilateration without behaviour change | Layout rebuild keeps measurements | TS::testReconfigureKeepsMeasurementsAndRestartsFilter |
| EP-05 | The current pipeline is the strategy trilateration without behaviour change | Calibration | TS::testCalibrateEqualsPipelineCalibrate |
| EP-05 | The strategy is selected by configuration and the default does not change | No configuration | PE::testResolveDefault, ::testResolvePrecedence |
| EP-05 | The strategy is selected by configuration and the default does not change | Unknown id in the app | PE::testAppFallsBackForUnknownAndReferenceOnly |
| EP-05 | The strategy is selected by configuration and the default does not change | Unknown id on the command line | RO::testUnknownStrategyErrorListsKnownIDs (library); exit code 2: swift-linux.yaml smoke step; **NEW** CLI::testUnknownStrategyExitsWith2AndNamesTheKnownIDs |
| EP-05 | The app obtains its strategy from the registry | Device walk with the default strategy | tagged: task 6.5 (Geraet: iPhone + Beacons), 6.6 (Mensch) |
| EP-05 | The app obtains its strategy from the registry | Debug beacon list | tagged: task 6.2 (Lokal: macOS/Xcode, app wiring); PE::testBeaconObservationFromMeasurementRecord covers the observation type only |
| EP-05 | Headless replay runs any number of strategies over one recording | One strategy on Linux | swift-linux.yaml smoke + determinism step; **NEW** CLI::testOneStrategyWritesTheFourFileKindsAndExitsWith0 |
| EP-05 | Headless replay runs any number of strategies over one recording | Two strategies on the same epochs | SR::testTwoStrategiesSeeTheSameObservations; RO::testTwoStrategiesGiveTwoEstimatesPerEpoch; PE::testTestRegistryInstanceHoldsASecondStrategyWithoutTouchingProduction |
| EP-05 | Headless replay runs any number of strategies over one recording | Existing field script invocation | CP::test_command_runs_indooro_replay_from_the_indoorokit_package, ::test_subprocess_receives_the_command_and_its_exit_code (stub Swift) |
| EP-05 | Headless replay runs any number of strategies over one recording | Wrong call | **NEW** CLI::testWithoutLayoutTheUsageIsPrintedAndTheExitCodeIs2 |
| EP-05 | Replay output uses the schema indooro-position-comparison/2 | Example epoch | RO::testEpochShapeOfTheSpecExample |
| EP-05 | Replay output uses the schema indooro-position-comparison/2 | Origin of a renamed legacy recording | RO::testIdenticalBytesUnderTwoNamesResolveTheSame, ::testLegacyAndNamelessRecordingsAreUnknown |
| EP-05 | Truth reference and figures of the replay | Hold between equal markers | IndooroReplayTests/TruthTrackTests::testIdenticalConsecutiveMarkersFormAHold |
| EP-05 | Truth reference and figures of the replay | Missing truth | RO::testRecordingWithoutTruthHasNoFiguresAndNoEvaluableEpochs (library); **NEW** CLI::testRecordingWithoutTruthWritesFilesAndExitsWith3 (exit code 3) |
| EP-05 | Replay output is deterministic and labelled | Same input twice | RO::testSameInputGivesByteIdenticalOutput; swift-linux.yaml `diff -r` |
| EP-05 | Replay output is deterministic and labelled | Synthetic label | RO::testSimulatedOriginIsLabelledInEveryOutput |
| EP-05 | Replay output is deterministic and labelled | SHA-256 without CryptoKit | SHA256Tests::testAbc (+ NIST vectors) |
| EP-05 | Pre-registered decision rule compares strategies | Fewer than three evaluation runs | PV::test_fewer_than_three_runs_is_exploratory_even_if_the_engine_is_better |
| EP-05 | Pre-registered decision rule compares strategies | Single strategy in the output | PV::test_single_strategy_prints_figures_and_no_decision_line_and_exits_zero |
| EP-05 | A weighted-centroid reference strategy exists for benchmarks | Centroid of two equal beacons | WC::testCentroidOfTwoEqualBeaconsIsTheNearestWalkableCellToTheMidpoint |
| EP-05 | A weighted-centroid reference strategy exists for benchmarks | Not selectable in the app | WC::testAppRejectsWeightedCentroid; PE::testAppFallsBackForUnknownAndReferenceOnly |

## EP-08 add-simulation-lab-core

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-08 | Simulation lab is an installable, offline, pinned Python package | Clean install on Linux | tools/sim-lab/tests/test_packaging.py::test_pyproject_contract, ::test_constraints_pin_runs_numpy_version |
| EP-08 | Simulation lab is an installable, offline, pinned Python package | Unpinned dependency | tools/sim-lab/tests/test_packaging.py::test_every_dependency_is_pinned_exactly, ::test_unpinned_dependency_is_named |
| EP-08 | Every model parameter has a value, a range and a source class | Parameter table | tools/sim-lab/tests/test_params.py::test_every_entry_complete; test_cli.py::test_describe_params_json_entries_complete |
| EP-08 | Every model parameter has a value, a range and a source class | Documentation drift | tools/sim-lab/tests/test_model_doc.py::test_parameter_table_matches_registry, ::test_every_parameter_is_in_the_table |
| EP-08 | Every model parameter has a value, a range and a source class | Default outside every cited range | tools/sim-lab/tests/test_params.py::test_literature_default_outside_cited_range_is_named |
| EP-08 | Signal model terms are implemented as specified | Path-loss slope without randomness | tools/sim-lab/tests/test_signal_statistics.py::test_path_loss_slope_without_randomness |
| EP-08 | Signal model terms are implemented as specified | Shadowing autocorrelation | tools/sim-lab/tests/test_signal_statistics.py::test_shadow_field_autocorrelation_and_variance |
| EP-08 | Signal model terms are implemented as specified | Packet loss and sensitivity | tools/sim-lab/tests/test_signal_statistics.py::test_packet_loss_binomial_interval, ::test_sensitivity_cut_off |
| EP-08 | Signal model terms are implemented as specified | Shelf attenuation on the direct line | tools/sim-lab/tests/test_signal_statistics.py::test_shelf_attenuation_on_direct_line; test_layout.py::test_blocked_length_and_crossings_vectorised |
| EP-08 | Ranging output emulates the iOS observation chain | Pipeline-valid ranging line | tools/sim-lab/tests/test_observation.py::test_every_ranging_line_is_pipeline_valid |
| EP-08 | Ranging output emulates the iOS observation chain | Silent window | tools/sim-lab/tests/test_recording.py::test_silent_window_for_dead_beacon; test_catalogue.py::test_beacons_dead_events_silence_beacons |
| EP-08 | Ranging output emulates the iOS observation chain | Wrong declared measured power | tools/sim-lab/tests/test_observation.py::test_wrong_measured_power_changes_accuracy_only |
| EP-08 | Generation is deterministic and beacon-independent | Byte-identical rerun | tools/sim-lab/tests/test_determinism.py::test_byte_identical_rerun, ::test_byte_identical_via_cli |
| EP-08 | Generation is deterministic and beacon-independent | Removing a beacon | tools/sim-lab/tests/test_determinism.py::test_removing_a_beacon_leaves_other_beacons_draws_unchanged, ::test_scenario_run_without_one_beacon_keeps_other_measurements |
| EP-08 | Generation is deterministic and beacon-independent | Seed changes output | tools/sim-lab/tests/test_determinism.py::test_seed_changes_output_but_not_truth |
| EP-08 | Scenario files are validated and separate what the estimator is told from what the radio does | Mis-placed beacon | tools/sim-lab/tests/test_recording.py::test_misplaced_beacon_declares_offset_but_radiates_from_truth |
| EP-08 | Scenario files are validated and separate what the estimator is told from what the radio does | Unknown key | tools/sim-lab/tests/test_scenario_schema.py::test_unknown_key_cli_exit_2_and_path |
| EP-08 | The scenario catalogue covers the defined behaviours | All scenarios generate | tools/sim-lab/tests/test_catalogue.py::test_scenario_generates_and_validates, ::test_catalogue_is_the_defined_set |
| EP-08 | The scenario catalogue covers the defined behaviours | Pause scenario has standing windows | tools/sim-lab/tests/test_catalogue.py::test_pause_has_standing_windows |
| EP-08 | Walkers move only on the derived walkable space | Truth stays walkable | tools/sim-lab/tests/test_walker.py::test_every_truth_point_is_walkable_and_speed_in_range; test_catalogue.py::test_truth_is_walkable |
| EP-08 | Walkers move only on the derived walkable space | Aisle change crosses a connection | tools/sim-lab/tests/test_catalogue.py::test_aisle_change_visits_two_aisles_in_order |
| EP-08 | Walkers move only on the derived walkable space | Unreachable target | tools/sim-lab/tests/test_walker.py::test_unreachable_waypoint_is_an_error_with_code, ::test_unreachable_target_via_cli |
| EP-08 | Output is an indooro-recording/3 file labelled simulated | Origin label | tools/sim-lab/tests/test_recording.py::test_origin_label_and_source |
| EP-08 | Output is an indooro-recording/3 file labelled simulated | Parameter hash changes with the world | tools/sim-lab/tests/test_recording.py::test_parameter_hash_changes_with_n; test_cli.py::test_named_world_changes_the_parameter_hash |
| EP-08 | Output is an indooro-recording/3 file labelled simulated | Replay layout | tools/sim-lab/tests/test_recording.py::test_replay_layout_has_declared_beacons_matching_measurements |
| EP-08 | The command line is stable and has defined exit codes | Missing scenario | tools/sim-lab/tests/test_cli.py::test_missing_scenario_lists_ids, ::test_missing_arguments_exit_2 |
| EP-08 | The command line is stable and has defined exit codes | Limits are printable | tools/sim-lab/tests/test_cli.py::test_describe_limits_markdown_has_the_section |
| EP-08 | The simulator states what it cannot represent | Limits section present | tools/sim-lab/tests/test_model_doc.py::test_limits_section_present_and_complete, ::test_limits_section_equals_cli_output |
| EP-08 | Research estimators are labelled prototypes and are not a data source for claims | CLI independence | tools/sim-lab/tests/test_cli.py::test_cli_does_not_import_research_prototypes; test_packaging.py::test_prototype_shadow_field_smoke |
| EP-08 | Continuous integration runs the package tests on every relevant change | Stale model documentation | tools/sim-lab/tests/test_model_doc.py::test_parameter_table_matches_registry (CI step runs the package tests on relevant changes) |

## EP-09 add-positioning-benchmark-harness

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-09 | The benchmark runs the real Swift estimators on blind recordings | Truth never reaches the estimator | tools/sim-lab/tests/bench/test_runner.py::test_truth_never_reaches_the_estimator, ::test_strip_for_estimator_removes_truth_and_simulator_parameters |
| EP-09 | The benchmark runs the real Swift estimators on blind recordings | Replay crash | tools/sim-lab/tests/bench/test_runner.py::test_replay_crash_exits_3_and_names_recording_and_strategy, ::test_keep_going_collects_all_failures_and_still_exits_3 |
| EP-09 | The benchmark runs the real Swift estimators on blind recordings | Unknown strategy | tools/sim-lab/tests/bench/test_runner.py::test_unknown_strategy_exits_2_before_generating; test_real_replay.py::test_real_binary_unknown_strategy_exit_2 |
| EP-09 | The corpus is versioned and the tuning and scoring suites are disjoint | Disjointness check | tools/sim-lab/tests/bench/test_corpus.py::test_scoring_and_tuning_are_disjoint; test_audit.py::test_shared_seed_fails_held_out_and_audit_exits_2 |
| EP-09 | The corpus is versioned and the tuning and scoring suites are disjoint | Corpus hash changes with a plan file | tools/sim-lab/tests/bench/test_corpus.py::test_hash_changes_with_a_plan_file; test_regression.py::test_changed_plan_file_changes_the_corpus_hash_and_check_exits_5 |
| EP-09 | Metrics follow one authoritative definition | Aisle partition with a failure | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vector `aisle-partition-with-failure.json`) |
| EP-09 | Metrics follow one authoritative definition | Truth outside every aisle | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vectors `truth-outside-aisle.json`, `truth-never-in-aisle.json`) |
| EP-09 | Metrics follow one authoritative definition | Jump rate | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vector `jump-rate.json`) |
| EP-09 | Metrics follow one authoritative definition | No fix at all | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vector `no-fix.json`) |
| EP-09 | Metrics follow one authoritative definition | Jump across an outage | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vector `jump-across-outage.json`) |
| EP-09 | Metrics follow one authoritative definition | Point emitted in silence | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vector `point-in-silence.json`) |
| EP-09 | Reported aisle probabilities and spread radii are evaluated for calibration | Overconfident aisle probability | tools/sim-lab/tests/bench/test_metric_vectors.py::test_metric_vector (vector `calibration-overconfident.json`); test_report.py::test_aisle_shares_are_shown_together_and_calibration_counts_appear |
| EP-09 | Results are aggregated over seeds with uncertainty | Interval reproducibility | tools/sim-lab/tests/bench/test_stats.py::test_interval_is_reproducible_and_depends_on_the_seed |
| EP-09 | Results are aggregated over seeds with uncertainty | Too few seeds | tools/sim-lab/tests/bench/test_stats.py::test_exploratory_flag_below_ten_seeds; test_report.py::test_exploratory_cells_are_listed |
| EP-09 | Results are aggregated over seeds with uncertainty | Paired difference | tools/sim-lab/tests/bench/test_stats.py::test_paired_difference_mean_of_per_run_differences, ::test_paired_difference_matches_by_seed; test_report.py::test_paired_differences_section |
| EP-09 | Result files have a schema and always name their origin | Schema conformance | tools/sim-lab/tests/bench/test_result_schema.py::test_valid_samples_pass, ::test_invalid_samples_fail, ::test_fresh_stub_result_conforms |
| EP-09 | Result files have a schema and always name their origin | Mixed origins | tools/sim-lab/tests/bench/test_report.py::test_mixed_origins_exit_2 |
| EP-09 | Result files have a schema and always name their origin | Identical inputs identical output | tools/sim-lab/tests/bench/test_runner.py::test_identical_inputs_give_byte_identical_results |
| EP-09 | A committed baseline and an explicit update protocol guard quality | Silent baseline edit | tools/sim-lab/tests/bench/test_regression.py::test_silent_baseline_edit_fails |
| EP-09 | A committed baseline and an explicit update protocol guard quality | Update with reason | tools/sim-lab/tests/bench/test_regression.py::test_edit_with_higher_revision_and_reason_passes, ::test_edit_with_higher_revision_but_empty_reason_fails, ::test_baseline_requires_a_reason_and_refuses_other_origins |
| EP-09 | Regressions beyond the tolerance fail the check | Regression detected | tools/sim-lab/tests/bench/test_regression.py::test_regression_detected_lists_every_violated_metric, ::test_deliberately_worsened_stub_strategy_makes_check_exit_4 |
| EP-09 | Regressions beyond the tolerance fail the check | Within tolerance | tools/sim-lab/tests/bench/test_regression.py::test_within_tolerance_passes, ::test_result_equal_to_baseline_passes |
| EP-09 | Regressions beyond the tolerance fail the check | Stale baseline | tools/sim-lab/tests/bench/test_regression.py::test_stale_corpus_hash_exits_5_and_names_both_hashes |
| EP-09 | Regressions beyond the tolerance fail the check | Pipeline changed after baseline freeze | tools/sim-lab/tests/bench/test_regression.py::test_pipeline_revision_mismatch_exits_5 |
| EP-09 | Anti-circularity rules are executable checks stored in every result | Missing estimator defaults | tools/sim-lab/tests/bench/test_audit.py::test_missing_estimator_defaults_fail_no_shared_parameters, ::test_world_value_equal_to_an_estimator_default_fails |
| EP-09 | Anti-circularity rules are executable checks stored in every result | Matched-only headline is impossible | tools/sim-lab/tests/bench/test_audit.py::test_families_needs_one_matched_and_three_mismatched; test_report.py::test_headline_is_the_worse_family_and_labelled |
| EP-09 | Anti-circularity rules are executable checks stored in every result | External cross-check missing | tools/sim-lab/tests/bench/test_audit.py::test_external_cross_check_status; test_report.py::test_external_cross_check_present_removes_the_missing_banner |
| EP-09 | Generated scoring layouts are valid and structurally different from the tuning layouts | Determinism | tools/sim-lab/tests/bench/test_layoutgen.py::test_same_arguments_give_byte_identical_files |
| EP-09 | Generated scoring layouts are valid and structurally different from the tuning layouts | Unreachable shelf | tools/sim-lab/tests/bench/test_layoutgen.py::test_enclosed_shelf_is_rejected_and_named |
| EP-09 | Single runs can be kept for inspection | Kept artefacts | tools/sim-lab/tests/bench/test_runner.py::test_keep_replay_writes_three_files_per_run |
| EP-09 | Single runs can be kept for inspection | Default | tools/sim-lab/tests/bench/test_runner.py::test_default_keeps_nothing_outside_the_work_directory |
| EP-09 | Reports are generated, labelled and complete | Banner and tables | tools/sim-lab/tests/bench/test_report.py::test_banner_starts_with_the_label_and_the_audit_status, ::test_every_table_row_shows_the_number_of_seeds, ::test_golden_report_of_the_stub_result |
| EP-09 | Continuous integration gates pull requests with the smoke suite and runs the scoring suite on schedule | Pull request without relevant changes | tools/sim-lab/tests/bench/test_workflow.py::test_path_filters_are_the_specified_ones, ::test_triggers_and_jobs |
| EP-09 | Continuous integration gates pull requests with the smoke suite and runs the scoring suite on schedule | Regression blocks the pull request | tools/sim-lab/tests/bench/test_workflow.py::test_no_step_swallows_a_failing_exit_code; test_regression.py::test_deliberately_worsened_stub_strategy_makes_check_exit_4 |

## EP-10 import-external-ble-datasets

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-10 | Only datasets with a recorded licence are in scope | Dataset with unclear licence | tools/sim-lab/tests/datasets/test_registry.py::test_unknown_id_is_refused_with_exit_2_for_every_command, ::test_scope_is_exactly_the_three_datasets |
| EP-10 | Only datasets with a recorded licence are in scope | Licence discrepancy visible | tools/sim-lab/tests/datasets/test_registry.py::test_licence_discrepancy_of_uji_is_visible_in_list_json |
| EP-10 | Only datasets with a recorded licence are in scope | Table drift | tools/sim-lab/tests/datasets/test_registry_doc.py::test_datasets_md_equals_generated_text, ::test_registry_edit_is_detected_as_drift |
| EP-10 | Datasets are downloaded by script, never committed | Ignored directory | tools/sim-lab/tests/datasets/test_git_hygiene.py::test_research_data_is_git_ignored |
| EP-10 | Datasets are downloaded by script, never committed | Tracked dataset file | tools/sim-lab/tests/datasets/test_git_hygiene.py::test_tracked_dataset_file_fails_and_is_named, ::test_no_tracked_dataset_file_in_this_repository |
| EP-10 | Downloads are restricted, verified and safe to extract | Checksum mismatch | tools/sim-lab/tests/datasets/test_fetch.py::test_checksum_mismatch_deletes_the_file_and_extracts_nothing |
| EP-10 | Downloads are restricted, verified and safe to extract | Zip slip | tools/sim-lab/tests/datasets/test_extract.py::test_zip_slip_is_refused_and_nothing_is_written, ::test_absolute_and_dotdot_names_are_refused |
| EP-10 | Downloads are restricted, verified and safe to extract | Foreign host | tools/sim-lab/tests/datasets/test_fetch.py::test_redirect_to_a_foreign_host_is_refused_without_requesting_it |
| EP-10 | Downloads are restricted, verified and safe to extract | Partial Pascacio extraction | tools/sim-lab/tests/datasets/test_fetch.py::test_partial_pascacio_extraction_reads_only_wanted_members_by_range, ::test_pascacio_crc_mismatch_is_refused |
| EP-10 | Verification gates conversion and calibration | Changed licence file | tools/sim-lab/tests/datasets/test_fetch.py::test_verify_detects_changed_licence_file_changed_data_and_missing_pins; test_convert_common.py::test_convert_refuses_when_the_licence_file_changed |
| EP-10 | Converters write indooro-recording/3 with origin external, citation and licence | UJI unit | tools/sim-lab/tests/datasets/test_convert_uji.py::test_units_epochs_roles_and_markers |
| EP-10 | Converters write indooro-recording/3 with origin external, citation and licence | Out-of-range values counted | tools/sim-lab/tests/datasets/test_convert_uji.py::test_only_detected_beacons_are_written_and_out_of_range_values_are_counted |
| EP-10 | Converters write indooro-recording/3 with origin external, citation and licence | Determinism | tools/sim-lab/tests/datasets/test_convert_common.py::test_rerun_is_byte_identical |
| EP-10 | Mapping limits are enforced and documented per dataset | UCI without geometry | tools/sim-lab/tests/datasets/test_convert_uci.py::test_without_sidecar_only_statistics_are_written_and_the_warning_is_printed |
| EP-10 | Mapping limits are enforced and documented per dataset | Pascacio is not a positioning dataset | tools/sim-lab/tests/datasets/test_static_points.py::test_pascacio_is_refused_with_e_no_positioning; test_convert_pascacio.py::test_report_declares_the_limits |
| EP-10 | Calibration and evaluation units are separated | Leakage guard | tools/sim-lab/tests/datasets/test_calibrate.py::test_changing_only_evaluation_detections_cannot_change_fitted_parameters, ::test_fit_is_on_calibration_campaign_only_and_says_so; test_static_points.py::test_loader_returns_evaluation_units_only |
| EP-10 | The calibration report compares the simulator with real data and never changes it | Known-parameter recovery | tools/sim-lab/tests/datasets/test_calibrate.py::test_known_parameters_are_recovered_inside_the_interval |
| EP-10 | The calibration report compares the simulator with real data and never changes it | Comparison table | tools/sim-lab/tests/datasets/test_calibrate.py::test_comparison_table_has_the_five_rows_with_verdicts |
| EP-10 | The calibration report compares the simulator with real data and never changes it | Defaults untouched | tools/sim-lab/tests/datasets/test_calibrate.py::test_calibrate_command_writes_reports_and_leaves_defaults_untouched |
| EP-10 | A static-point benchmark mode runs the real strategies on external evaluation points | Result labelling | tools/sim-lab/tests/datasets/test_static_points.py::test_result_is_external_labelled_and_schema_valid |
| EP-10 | A static-point benchmark mode runs the real strategies on external evaluation points | Truth stripped | tools/sim-lab/tests/datasets/test_static_points.py::test_truth_stripped_the_replay_saw_zero_truth_lines |
| EP-10 | A static-point benchmark mode runs the real strategies on external evaluation points | Temporal metrics not applicable | tools/sim-lab/tests/datasets/test_static_points.py::test_metrics_use_the_last_ten_epochs_and_temporal_metrics_are_null |
| EP-10 | Tests run without network and without dataset content | CI without data | tools/sim-lab/tests/conftest.py (socket blocked; tests run on committed fixtures under tests/datasets/fixtures); real-data tests such as test_calibrate.py::test_real_uji_fit_equals_the_stored_sprint_result skip without data |

## EP-12 add-layout-reachability-validation

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-12 | iOS shows an explicit no-route state for unreachable shelves | Target on an unreachable shelf | Lokal (task 6.x, open) |
| EP-12 | iOS shows an explicit no-route state for unreachable shelves | Release build | Lokal (task 6.2, open) |
| EP-12 | iOS shows an explicit no-route state for unreachable shelves | Reachable shelf | Lokal (task 6.x, open) |
| EP-12 | Readiness reports shelves that cannot be reached from the entrance | Shelf enclosed by other shelves | vector `shelf-enclosed` (Java + TS) |
| EP-12 | Readiness reports shelves that cannot be reached from the entrance | Wall splits the store | vector `wall-splits-store` |
| EP-12 | Readiness reports shelves that cannot be reached from the entrance | Order independence | `LayoutReachabilityAnalyzerTest::randomLayoutsAgreeWithNaiveFloodFillAndAreOrderIndependent`; `reachability.test.ts::element order does not change the findings` |
| EP-12 | Readiness reports isolated walkable regions | Region with a target shelf | vector `wall-splits-store-target`; `StoreReadinessReachabilityTest::productMatchedShelfMakesTheIsolatedRegionBlockingAndTheReportRed` |
| EP-12 | Readiness reports isolated walkable regions | Empty region outside the building | vector `empty-region-outside-building`; `StoreReadinessReachabilityTest::withoutAMatchingProductTheRegionIsOnlyAWarning` |
| EP-12 | Readiness reports isolated walkable regions | Three-cell pocket | vector `pocket-three-cells` |
| EP-12 | Readiness reports a disconnected entrance and unreachable checkouts | Entrance opens into a shelf | vector `entrance-blocked-by-shelf` |
| EP-12 | Readiness reports a disconnected entrance and unreachable checkouts | Checkout behind a counter | vector `checkout-enclosed` |
| EP-12 | Readiness warns about corridors narrower than the minimum aisle width | Gap of 0.6 m between two shelf rows | vector `aisle-gap-half-metre` (0.6 m raw gap rounds to 0.5 m) |
| EP-12 | Readiness warns about corridors narrower than the minimum aisle width | Normal 2 m aisle | vector `aisle-two-metres` |
| EP-12 | Readiness warns when the designated access side of a shelf is blocked | accessAngle points into a wall | vector `access-angle-into-wall` |
| EP-12 | Reachability findings carry element ids and coordinates | Location of a shelf finding | vector `location-of-shelf-finding`; `StoreReadinessReachabilityTest::jsonKeepsOldFieldsAndOldClientsCanReadIt` |
| EP-12 | Reachability findings carry element ids and coordinates | Old client | `StoreReadinessReachabilityTest::jsonKeepsOldFieldsAndOldClientsCanReadIt` |
| EP-12 | Reachability analysis is bounded and states when it did not run | Oversized grid | vector `grid-too-large`; `LayoutReachabilityAnalyzerTest::largeGridFinishesWithinBudgetAndOversizedGridReturnsImmediately`; browser `editor-reachability.spec.ts::oversized grid says ...` |
| EP-12 | Reachability analysis is bounded and states when it did not run | Time bound | `LayoutReachabilityAnalyzerTest::largeGridFinishesWithinBudgetAndOversizedGridReturnsImmediately` |
| EP-12 | Save and activation responses carry reachability findings without blocking | Activation with an unreachable shelf | `StoreLayoutDraftLifecycleTest::activationWithEnclosedShelfSucceedsAndCarriesFindings` |
| EP-12 | Save and activation responses carry reachability findings without blocking | Draft save | `StoreLayoutDraftLifecycleTest::draftWithEnclosedShelfReturnsReachabilityFindingsAndIsStored` |
| EP-12 | Reachability rule is checked by shared conformance vectors | Divergence between implementations | vector `rotated-gap-bounding-box-closes` in the Java and TypeScript runners |
| EP-12 | Editor shows reachability as an overlay | Closing an aisle | `editor-reachability.spec.ts::enclosed shelf is listed ...` loads the enclosed state (panel, overlay, 1 s) but never moves a shelf. ADDED: `reachability.test.ts::closing an aisle by moving a shelf reports the enclosed shelf within one second` (analysis part of the drag; drag gesture itself still untested) |
| EP-12 | Editor shows reachability as an overlay | Link from the readiness page | `readiness.spec.ts::readiness page shows a red summary ...` (href with elementId) + `editor-reachability.spec.ts::elementId in the URL selects the element on load` |
| EP-12 | Readiness page shows reachability findings | Unreachable shelf on the page | `readiness.spec.ts::readiness page groups reachability findings with coordinates and says so when not computed`; `readiness.test.ts::reachability findings: location text, grouping ...` |

## EP-13 add-floorplan-vector-import

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-13 | Editor imports vector floor plans as reviewable proposals | Import of a generated plan | RT "round trip <plan>: every element is reproduced within one snap step"; E2E "a generated plan is imported..." (one undo) |
| EP-13 | Editor imports vector floor plans as reviewable proposals | Unsupported file | A "only svg files are accepted; other formats name SVG as the supported one"; E2E "a DXF file is refused..." |
| EP-13 | SVG reading is limited to a defined, hardened subset | Entity expansion attack | H "each hostile fixture is rejected with its specific error in under 1 s and without network"; X "rejects DOCTYPE and ENTITY declarations"; E2E hostile |
| EP-13 | SVG reading is limited to a defined, hardened subset | Oversized or deeply nested file | H "60 nested groups hit the depth limit", "a 6 MiB file hits the size limit" |
| EP-13 | SVG reading is limited to a defined, hardened subset | Curves | S "unsupported elements, path commands and transforms are listed with counts" (UNSUPPORTED_PATH_COMMAND C and Q) |
| EP-13 | Scale comes from a confirmed absolute unit or two reference points | Declared millimetres | SC "declared millimetres give metres per user unit" (32 x 25 m); E2E confirm-scale step |
| EP-13 | Scale comes from a confirmed absolute unit or two reference points | Unitless plan | SC "two-point calibration: distance divided by drawn length"; E2E "a unitless plan needs two calibration points" |
| EP-13 | Scale comes from a confirmed absolute unit or two reference points | Identical calibration points | SC "calibration rejects identical points and distances outside 0.5 to 500 m"; E2E same test |
| EP-13 | Shapes are classified by documented, deterministic rules | Layer decides | C "the layer decides over the size (cooler of 6 x 0.9 m in layer Kuehlung)" |
| EP-13 | Shapes are classified by documented, deterministic rules | Room outline | C "a room outline without layer is ignored as SIZE_OUT_OF_RANGE" |
| EP-13 | Proposals are snapped to the grid with visible displacement | Shelf of 0.6 m depth | I "a shelf of 0.6 m depth gets 1 m at step 1 and is flagged..." |
| EP-13 | Proposals are snapped to the grid with visible displacement | Snapping off | I "snapping off leaves the scaled coordinates untouched" |
| EP-13 | Review decides what is added and everything is undoable | Reject a layer | E2E "reject a layer" (126 -> 125 accepted, 125 elements added) |
| EP-13 | Review decides what is added and everything is undoable | Element limit | A "the element limit is named and nothing is applied" (4900 + 200) |
| EP-13 | Imported content is saved as a draft and never published by the import | Publish after import | E2E (publish disabled, hint "Import zuerst als Entwurf speichern") |
| EP-13 | Imported content is saved as a draft and never published by the import | Save draft | E2E (save with `activate=false` and `importSource`); backend G::draftWithImportSourceKeepsTheActiveVersionAndAuditsTheSource |
| EP-13 | Shelves can be repeated along a line | Row of 5 modules | R "12 m line with 2.4 m modules gives 5 proposals of width 2.4" |
| EP-13 | Shelves can be repeated along a line | Too many modules | R "201 modules are refused with the limit named, 200 are fine" |
| EP-13 | Optional vector PDF stage follows the same rules | PDF with curves | not implemented: section 7 (7.1 to 7.4) is gated by task 0.5 `(Mensch: Team-Entscheid)`; no code exists to test |
| EP-13 | Imported layouts are saved only as drafts | Activation attempt with import source | G::activationAttemptWithImportSourceIsRejectedWhenActivateIsOmitted, ::...WhenActivateIsTrue |
| EP-13 | Imported layouts are saved only as drafts | Draft with import source | G::draftWithImportSourceKeepsTheActiveVersionAndAuditsTheSource |
| EP-13 | Imported layouts are saved only as drafts | Legacy client | G::legacyClientWithoutImportSourceStillActivatesTheFirstSave |

## EP-15 add-catalog-import-sessions

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-15 | Catalogue imports run as sessions with a server-side preview | Preview of an updated file | `ci/CatalogImportApplyTest::createComputesTheSummaryAndWritesNothing`; `CatalogImportPlannerTest::updatedFileHasNewChangedUnchangedMissing`; browser `catalog-import-session.spec.ts::preview shows all five classes ...` |
| EP-15 | Catalogue imports run as sessions with a server-side preview | Store without layout | `CatalogImportApplyTest::storeWithoutActiveLayoutIsRefusedAndNoSessionExists`; `CatalogImportSessionResourceTest::noActiveLayoutIs409WithCodePrefix` |
| EP-15 | Catalogue imports run as sessions with a server-side preview | Out-of-scope manager | `CatalogImportSessionResourceTest::foreignStoreIs403`, `::everyEndpointRejectsAForeignStoreWith403` |
| EP-15 | Catalogue imports run as sessions with a server-side preview | Too many rows | `CatalogImportApplyTest::tooManyRowsAreRefusedAndNothingIsStored` (10 001 -> 400, 10 000 ok) |
| EP-15 | Import rows are validated with documented reasons | Unknown shelf | `CatalogImportPlannerTest::everyReasonCodeIsReportedWithGermanText`; browser `a row with an unknown shelf is sent to the server ...` |
| EP-15 | Import rows are validated with documented reasons | Duplicate ids in the file | `CatalogImportPlannerTest::everyReasonCodeIsReportedWithGermanText` (asserts `ID_DUPLICATE_IN_FILE` on both rows) |
| EP-15 | Import rows are validated with documented reasons | Prefix is not a match | `CatalogImportPlannerTest::prefixOfACategoryIsNotAShelf` |
| EP-15 | Product identity within an import follows a fixed rule | Re-import without ids | `CatalogImportPlannerTest::rowWithoutIdAdoptsTheUniqueMatchByNameAndLayoutCode`, `::sameFileTwiceIsAllUnchanged`; `CatalogImportSessionOpenSearchTest::importingTheSame205ProductsTwiceWritesNothingTheSecondTime` |
| EP-15 | Product identity within an import follows a fixed rule | Rejected row does not remove | `CatalogImportPlannerTest::rejectedRowNeverMakesItsProductMissing` |
| EP-15 | Apply is confirmed, asynchronous, resumable and detects staleness | Apply with removal | `CatalogImportApplyTest::applyWithRemovalLeavesTheExpectedCatalogue`; `CatalogImportSessionOpenSearchTest::missingProductsAreRemovedAndRestoredByRollback` |
| EP-15 | Apply is confirmed, asynchronous, resumable and detects staleness | Wrong confirmation | `CatalogImportApplyTest::wrongConfirmationIsRefusedAndNothingIsWritten`; `catalogImportSession.test.ts::a wrong typed removal count ...`; browser `a wrong removal confirmation blocks apply ...` |
| EP-15 | Apply is confirmed, asynchronous, resumable and detects staleness | Catalogue changed meanwhile | `CatalogImportApplyTest::catalogueChangedMeanwhileMarksTheSessionStale`, `::layoutChangedMeanwhileMarksTheSessionStale`; resource `staleSessionIs409` |
| EP-15 | Apply is confirmed, asynchronous, resumable and detects staleness | Repeat after success | `CatalogImportApplyTest::applyingAnAppliedSessionReplaysWithoutWriting`; resource `applyOfAppliedSessionReplays200` |
| EP-15 | Apply is confirmed, asynchronous, resumable and detects staleness | Resume after failure | `CatalogImportApplyTest::interruptedApplyResumesWithOnlyTheRemainingRows`; `CatalogImportSessionOpenSearchTest::resumeAfterAForcedFailureCompletesWithoutDuplicates` |
| EP-15 | Apply is confirmed, asynchronous, resumable and detects staleness | OpenSearch commits before timing out | `CatalogImportApplyTest::writeThatCommittedBeforeTimingOutIsVerifiedNotRewritten` |
| EP-15 | The newest applied session can be rolled back in one step | Rollback restores prices | `CatalogImportRollbackTest::rollbackRestoresTheCatalogueByHash`; `CatalogImportSessionOpenSearchTest::priceChangeAppliesAndRollbackRestoresTheIdenticalHash` |
| EP-15 | The newest applied session can be rolled back in one step | Edited after apply | `CatalogImportRollbackTest::productEditedAfterApplyIsPreservedAndReported` |
| EP-15 | The newest applied session can be rolled back in one step | Older session | `CatalogImportRollbackTest::onlyTheNewestAppliedSessionCanBeRolledBack` |
| EP-15 | Import sessions are idempotent, audited and retained for a bounded time | Retry of a lost create response | `CatalogImportApplyTest::sameKeyAndRowsReplayDifferentRowsConflict`, `::parallelCreateWithTheSameKeyAnswersWithTheWinnersSession`; resource `createReplayAnswers200WithHeader` |
| EP-15 | Import sessions are idempotent, audited and retained for a bounded time | Restart | `CatalogImportSessionPostgresTest::sessionRowsAndSnapshotRoundTrip` (state is read from PostgreSQL; no JVM restart, see Notes) |
| EP-15 | The bulk endpoint validates layout codes against the active layout | Script posts an unknown shelf | `AdminProductBulkLayoutCheckTest` |
| EP-15 | The bulk endpoint validates layout codes against the active layout | Validation switched off | `AdminProductBulkLayoutCheckOffTest` |
| EP-15 | Store staff can import product spreadsheets safely | Row without shelf | `catalog-import-session.spec.ts::a row with an unknown shelf ...`, `catalogImportSession.test.ts::rejected rows block apply until they are skipped ...`, `CatalogImportApplyTest::rejectedRowsBlockApplyUntilSkippedExplicitly` |
| EP-15 | Store staff can import product spreadsheets safely | Retry after network loss | `catalogImportRunner.test.ts::a 503 block is unknown, a retry reuses its key ...`; `CatalogImportApplyTest::writeThatDidNotCommitIsRetriedOnResume` |
| EP-15 | Store staff can import product spreadsheets safely | Wrong file imported | `CatalogImportRollbackTest::rollbackRestoresTheCatalogueByHash`; browser `apply shows progress, then the result and offers rollback ...` |
| EP-15 | Product identity within a store is the article id | Same id in two stores | `OpenSearchStoreScopeTest::indexUsesStoreScopedDocumentIdAndSameProductIdInTwoStoresDoesNotCollide`, `::searchWithStoreCodeAddsFilterAndNeverReturnsOtherStore` |
| EP-15 | Product identity within a store is the article id | Replace by id | `CatalogImportSessionOpenSearchTest::priceChangeAppliesAndRollbackRestoresTheIdenticalHash`; `CatalogImportApplyTest::createComputesTheSummaryAndWritesNothing`/apply tests (CHANGED row keeps id) |

## EP-17 evaluate-beacon-plans-by-simulation

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-17 | Plans are read from planner CSV, Lab export or layout beacon elements and validated | Planner output | tools/sim-lab/tests/plan_eval/test_inputs.py::test_planner_csv_is_read; test_cli.py::test_planner_output_on_the_demo_layout |
| EP-17 | Plans are read from planner CSV, Lab export or layout beacon elements and validated | Beacon outside the layout | tools/sim-lab/tests/plan_eval/test_inputs.py::test_beacon_outside_the_layout |
| EP-17 | Plans are read from planner CSV, Lab export or layout beacon elements and validated | Input files unchanged | tools/sim-lab/tests/plan_eval/test_inputs.py::test_files_are_not_modified; test_cli.py::test_input_files_are_unchanged |
| EP-17 | Coverage by the planner rule matches the planner and readiness vectors | Vector conformance | tools/sim-lab/tests/plan_eval/test_coverage_vectors.py::test_vector, ::test_rule_file_is_read_and_profile_override; test_cli.py::test_rule_coverage_equals_the_planner_value |
| EP-17 | Coverage by the planner rule matches the planner and readiness vectors | Density figure | tools/sim-lab/tests/plan_eval/test_coverage_vectors.py::test_density_figure |
| EP-17 | Model coverage is reported per world next to rule coverage | Single beacon | tools/sim-lab/tests/plan_eval/test_model_coverage.py::test_single_beacon_matches_a_hand_calculation |
| EP-17 | Model coverage is reported per world next to rule coverage | Pessimistic world covers less | tools/sim-lab/tests/plan_eval/test_model_coverage.py::test_pessimistic_world_covers_less |
| EP-17 | Walking evaluation uses the real strategies on identical walks under swept worlds | Worst world is the headline | tools/sim-lab/tests/plan_eval/test_sweep.py::test_worst_world_is_the_headline_not_nominal |
| EP-17 | Walking evaluation uses the real strategies on identical walks under swept worlds | Same walks for all plans | tools/sim-lab/tests/plan_eval/test_sweep.py::test_same_walks_for_all_plans_and_blind_input |
| EP-17 | Walking evaluation uses the real strategies on identical walks under swept worlds | Blind input | tools/sim-lab/tests/plan_eval/test_sweep.py::test_same_walks_for_all_plans_and_blind_input |
| EP-17 | Wrong-aisle hot spots are mapped with a minimum-sample rule | Insufficient cell | tools/sim-lab/tests/plan_eval/test_hotspots.py::test_insufficient_cell_is_marked_not_zero_and_not_listed |
| EP-17 | Wrong-aisle hot spots are mapped with a minimum-sample rule | Hot-spot ordering | tools/sim-lab/tests/plan_eval/test_hotspots.py::test_ordering_of_the_top_list |
| EP-17 | Wrong-aisle hot spots are mapped with a minimum-sample rule | Deterministic map | tools/sim-lab/tests/plan_eval/test_hotspots.py::test_svg_is_deterministic_and_carries_the_label; test_model_coverage.py::test_map_documents_are_labelled_and_deterministic |
| EP-17 | Robustness is measured by leave-one-beacon-out with dead beacons the app still expects | Dead but declared | tools/sim-lab/tests/plan_eval/test_loo.py::test_dead_but_declared_recording |
| EP-17 | Robustness is measured by leave-one-beacon-out with dead beacons the app still expects | Critical beacon | tools/sim-lab/tests/plan_eval/test_loo.py::test_critical_beacon_arithmetic, ::test_threshold_is_inclusive_and_provisional_value_is_5pp |
| EP-17 | Robustness is measured by leave-one-beacon-out with dead beacons the app still expects | Sampling flag | tools/sim-lab/tests/plan_eval/test_loo.py::test_sampling_is_deterministic_and_flagged |
| EP-17 | Plans are compared with intervals and without a recommendation | Not distinguishable | tools/sim-lab/tests/plan_eval/test_compare.py::test_equal_plans_are_not_distinguishable |
| EP-17 | Plans are compared with intervals and without a recommendation | No verdict wording | tools/sim-lab/tests/plan_eval/test_compare.py::test_no_verdict_wording_in_generated_text |
| EP-17 | Every output is labelled as a model prediction and lists the remaining field checks | Labels present | tools/sim-lab/tests/plan_eval/test_cli.py::test_report_labels_everywhere |
| EP-17 | Every output is labelled as a model prediction and lists the remaining field checks | Field checks section | tools/sim-lab/tests/plan_eval/test_cli.py::test_field_checks_and_limits_sections |
| EP-17 | The report carries an evidence envelope for staged readiness without a verdict | No verdict field | tools/sim-lab/tests/plan_eval/test_report_schema.py::test_schema_forbids_verdict_fields_in_the_evidence, ::test_evidence_text_never_says_field_verified |
| EP-17 | The report carries an evidence envelope for staged readiness without a verdict | Stale detection | tools/sim-lab/tests/plan_eval/test_report_schema.py::test_stale_evidence_is_detected_by_hash_comparison |
| EP-17 | Report files are schema-valid and deterministic | Schema samples | tools/sim-lab/tests/plan_eval/test_report_schema.py::test_valid_samples_pass, ::test_invalid_samples_fail |
| EP-17 | Report files are schema-valid and deterministic | Rerun | tools/sim-lab/tests/plan_eval/test_cli.py::test_rerun_is_byte_identical; test_report_golden.py::test_coverage_only_report_matches_golden |
| EP-17 | Modes and failures are explicit | Coverage only | tools/sim-lab/tests/plan_eval/test_cli.py::test_no_replay_mode_needs_no_binary, ::test_two_beacons_are_coverage_only_with_a_warning |
| EP-17 | Modes and failures are explicit | Replay failure | tools/sim-lab/tests/plan_eval/test_cli.py::test_replay_failure_names_the_combination; test_sweep.py::test_replay_failure_names_plan_scenario_world_seed |

## EP-20 add-layout-save-concurrency-and-history

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-20 | Layout version history shows author, note and size | Summary carries author and note | LC::versionListCarriesAuthorNoteAndElementCount; PW "history lists author, date, note and size and passes an accessibility check" |
| EP-20 | Layout version history shows author, note and size | Version without note | LC::versionListCarriesAuthorNoteAndElementCount (second entry: changeNote null, elementCount 0) |
| EP-20 | A layout version can be restored as a new draft | Restore an archived version | LC::restoreOfArchivedVersionCreatesNewDraftAndLeavesActiveUntouched (version 6, note, ACTIVE unchanged, `lockStore`, audit), ::restoreAcceptsActiveAndDraftSources, ::restoreCopiesTheDocumentInsteadOfSharingIt |
| EP-20 | A layout version can be restored as a new draft | Restore with a note | LC::restoreWithNoteAppendsIt, ::restoreIgnoresABlankNote, ::restoreRejectsANoteOfMoreThan1500Characters |
| EP-20 | A layout version can be restored as a new draft | Version of another store | partial: LC::restoreOfUnknownOrForeignVersionIsNotFound only uses an unknown id; store scoping is the query `store.id = ?1 and id = ?2` in `LayoutVersionRepository.findByStoreAndId`, which the test mock answers by id alone, so a test with a foreign version through the mock would be tautological. Needs a database test. |
| EP-20 | A layout version can be restored as a new draft | Caller without access | SCOPE::restoreLayoutVersionIsDeniedWithoutRestoring; ROLE::storeManagerIsForbiddenOnForeignStoreLayout, ::roleWithoutAdminAccessIsForbiddenOnEveryStoreLayoutEndpoint |
| EP-20 | A layout version can be restored as a new draft | Stored document fails validation | LC::restoreOfInvalidStoredDocumentIsRejectedWithoutWriting (400, no persist, count unchanged) |
| EP-20 | A layout version can be restored as a new draft | Audit entry | LC::restoreOfArchivedVersionCreatesNewDraftAndLeavesActiveUntouched (`log("LAYOUT", id, "RESTORE", ...)`) |
| EP-20 | Editor route offers history, comparison and restore | Restore from the history panel | PW "restore as draft asks for confirmation and opens the new draft" |
| EP-20 | Editor route offers history, comparison and restore | Restore declined | PW same test (first dialog dismissed, `restoreCalls` is 0) |
| EP-20 | Editor route offers history, comparison and restore | Restore fails | PW "a failing restore shows an alert and keeps the list" |
| EP-20 | Editor route offers history, comparison and restore | Compare with active version | VD "added, removed and changed elements are matched by id" (1 added "11", 1 removed "1", 1 changed "4"); PW "compare shows added, removed and changed elements against the active version" |

## EP-21 add-catalog-stable-product-key

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-21 | Re-import matches products by stable key | Re-import with unchanged file | PK (UNCHANGED by key, by id and by single row, lines 52, 55, 142) |
| EP-21 | Re-import matches products by stable key | Product moved to another shelf | KOS::keyedReImportKeepsIdsMovesTheShelfAndTheIdReferenceStillResolves; KA::rollbackRestoresThePreviousKeyOfAMovedProduct |
| EP-21 | Re-import matches products by stable key | Key adopted by an existing product | PK::noOwnerNoIdAdoptsUniqueKeylessProductByNameAndCode; KA::applyAdoptsKeyKeepsIdAndRollbackRestoresTheKeylessDocument |
| EP-21 | Re-import matches products by stable key | Ambiguous adoption | PK::noOwnerNoIdWithTwoCandidatesIsAmbiguousAndNotMissing (ID_AMBIGUOUS) |
| EP-21 | Re-import matches products by stable key | Id and key disagree | PK::ownerWithOtherIdIsKeyIdMismatchAndOwnerIsNotMissing, ::keyIdMismatchAlsoProtectsTheProductNamedByTheRowId |
| EP-21 | Re-import matches products by stable key | Same key twice in the file | PK::keyTwiceInFileRejectsEveryOccurrence |
| EP-21 | Re-import matches products by stable key | Row without key keeps the stored key | PK::absentKeyKeepsStoredKeyAndKeyedProductIsNotMissing |
| EP-21 | Re-import matches products by stable key | Keyed product is not removed as missing | PK::absentKeyKeepsStoredKeyAndKeyedProductIsNotMissing, ::ownerWithOtherIdIs... |
| EP-21 | Product write endpoints check the product key | Bulk with one conflicting row | ABT::keyOwnedByOtherProductFailsRowAndOthersAreSaved |
| EP-21 | Product write endpoints check the product key | Invalid key in single upsert | ARC::upsertWithInvalidOrWrongCheckDigitKeyAnswers400 |
| EP-21 | Product key mapping is added without reindex | Existing index without the field | OpenSearchProductKeyMappingTest::absentFieldIsAddedAsKeyword; KOS::mappingUpdateAddsKeywordFieldToAnIndexCreatedWithoutIt |
| EP-21 | Product key mapping is added without reindex | Mapping clash | OpenSearchStartupTest::productKeyMappingIsEnsuredAndAClashKeepsReadinessDown |
| EP-21 | Product documents may carry a stable product key | GTIN is canonicalised | PKT (vector `4006381333931` -> `04006381333931`); ARC::upsertWithOwnKeyOverwritesAndStoresCanonicalKey |
| EP-21 | Product documents may carry a stable product key | UPC-A and EAN-13 spellings are the same key | PKT (vectors); PBS::normalizeKeyInPlaceCanonicalisesOrReturnsMessage |
| EP-21 | Product documents may carry a stable product key | Wrong check digit | PKT::checkDigitFailureNamesTheKey; ABT::invalidKeyAndWrongCheckDigitFailOnlyTheirRows |
| EP-21 | Product documents may carry a stable product key | Retailer article number keeps leading zeros | PKT (vector `001234`) |
| EP-21 | Product documents may carry a stable product key | Products without key keep working | ProductTest::oldJsonWithoutKeyDeserialises; PBS::productWithoutKeyIsWrittenAsBeforeWithoutLookup; ARC::upsertWithoutKeyIsUnchangedAndSkipsTheKeyIndex |
| EP-21 | Product keys are unique within a store | Same key in two stores | PBS::sameKeyInTwoStoresIsAllowed; KOS::ownersAreLookedUpPerStoreAndTheSameKeyMayExistInTwoStores |
| EP-21 | Product keys are unique within a store | Second product with the same key in one store | ARC::upsertWithKeyOwnedByOtherProductAnswers409NamingTheOwner; ABT::keyOwnedByOtherProductFailsRowAndOthersAreSaved |
| EP-21 | Product keys are unique within a store | Key attribute is searchable only by exact match | ProductIndexDefinitionTest::productKeyIsAKeywordField |

## EP-25 unify-ble-channel-model

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-25 | One written channel model with common parameter names | Legacy name is mapped | channel/reference/test_channel_model.py::Readme::test_legacy_names_map_to_sigma_fast_db |
| EP-25 | One written channel model with common parameter names | Every generator constant has a home | channel/reference/test_channel_model.py::DataFiles::test_legacy_profiles_keep_the_legacy_numbers; tools/beacon-lab/src/channel/model.test.ts "lab-synthetic equals the base values of defaultScenarioConfig", "DEFAULT_SIM_MODEL equals lab-placement"; tools/sim-lab/tests/test_channel_profile_drift.py::test_sim_default_profile_matches_the_registry |
| EP-25 | Named parameter profiles | Profile file is valid | channel/reference/test_channel_model.py::DataFiles::test_profile_file_is_valid_and_simulated, ::test_profile_without_origin_or_not_simulated_fails |
| EP-25 | Named parameter profiles | Registry drift is detected | tools/sim-lab/tests/test_channel_profile_drift.py::test_drift_names_the_changed_parameter, ::test_export_check_exits_zero_on_the_committed_file |
| EP-25 | Named parameter profiles | A term that is not modelled is declared | channel/reference/test_channel_model.py::DataFiles::test_field_profile_declares_unmodelled_terms; tools/beacon-lab/src/channel/model.test.ts "does not model spatially correlated shadowing" |
| EP-25 | Conformance vectors for the deterministic mean model | Path loss at reference and clamped distances | channel/reference/test_channel_model.py::MeanModelScenarios::test_path_loss_at_reference_and_clamped_distances (+ vector runner in Python, sim-lab test_channel_vectors.py::test_case_passes, beacon-lab model.test.ts "case <id>") |
| EP-25 | Conformance vectors for the deterministic mean model | Obstacle loss is capped | channel/reference/test_channel_model.py::MeanModelScenarios::test_obstacle_loss_is_capped |
| EP-25 | Conformance vectors for the deterministic mean model | Body loss rises smoothly behind the user | channel/reference/test_channel_model.py::MeanModelScenarios::test_body_loss_rises_smoothly_behind_the_user |
| EP-25 | Conformance vectors for the deterministic mean model | Equality at the sensitivity limit is received | channel/reference/test_channel_model.py::MeanModelScenarios::test_equality_at_the_sensitivity_limit_is_received |
| EP-25 | Conformance vectors for the deterministic mean model | Quantisation rounds half to even | channel/reference/test_channel_model.py::MeanModelScenarios::test_quantisation_rounds_half_to_even; tools/beacon-lab/src/channel/model.test.ts "rounds half to even" |
| EP-25 | Statistical conformance for random terms | Fast fading moments | tools/sim-lab/tests/test_channel_statistics.py::test_fast_fading_moments; tools/beacon-lab/src/channel/model.test.ts "fast fading: mean 0 and standard deviation sigma_fast_db" |
| EP-25 | Statistical conformance for random terms | No cross-language draw comparison | tools/sim-lab/tests/test_channel_statistics.py::test_no_cross_language_draw_comparison; channel/reference/test_channel_model.py::Readme::test_no_cross_language_draw_comparison_in_reference |
| EP-25 | Adoption preserves generator output | Lab synthetic runs are unchanged | tools/beacon-lab/src/channel/golden.test.ts "scenario <id> produces the recorded samples", "the six demo campaign runs are unchanged" |
| EP-25 | Adoption preserves generator output | Field fixtures are unchanged | scripts/field/test_make_synthetic_walk.py::test_output_is_byte_identical_to_the_committed_fixtures; test_make_synthetic_recordings.py::test_committed_layout_fixture_matches_the_generator |
| EP-25 | Adoption preserves generator output | Placement simulation is unchanged | tools/beacon-lab/src/channel/golden.test.ts "golden: placement simulation on the demo plan" (default model, obstacle penalty 4 dB) |
| EP-25 | Generator and estimator parameters stay separate | Estimator default does not come from a profile | tools/beacon-lab/src/channel/model.test.ts "core/defaults.ts does not import the channel module or read the profile file", "no positioning (estimator) module imports the channel module" |
| EP-25 | Generator and estimator parameters stay separate | Prototype estimator is independent | tools/sim-lab/tests/test_channel_separation.py::test_estimators_import_neither_registry_nor_channel_module, ::test_estimators_do_not_read_the_profile_file |
| EP-25 | Simulated data stays labelled | Profile text | channel/reference/test_channel_model.py::Readme::test_profile_table_does_not_call_a_profile_measured; tools/beacon-lab/src/channel/model.test.ts "every profile is simulated and no profile is measured" |

## EP-27 add-motion-simulation-for-pdr

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-27 | Motion synthesis is opt-in and leaves BLE output unchanged | Motion absent | tools/sim-lab/tests/test_motion_integration.py::test_no_motion_key_is_byte_identical_to_the_ep08_output; test_catalogue.py::test_non_motion_scenarios_have_no_motion_key_and_no_motion_lines |
| EP-27 | Motion synthesis is opt-in and leaves BLE output unchanged | Motion does not change BLE draws | tools/sim-lab/tests/test_motion_integration.py::test_motion_leaves_ble_and_truth_lines_byte_identical; test_rng.py::test_motion_stream_is_independent_of_ble_streams |
| EP-27 | Motion synthesis is opt-in and leaves BLE output unchanged | Command line overrides the file | tools/sim-lab/tests/test_motion_integration.py::test_cli_off_overrides_the_file_and_profile_overrides_the_profile, ::test_cli_motion_flag |
| EP-27 | Step lines follow the pedometer contract | Standing produces no steps | tools/sim-lab/tests/test_motion_steps.py::test_standing_gives_only_the_zero_line |
| EP-27 | Step lines follow the pedometer contract | Step count follows path length | tools/sim-lab/tests/test_motion_steps.py::test_mean_count_follows_path_length |
| EP-27 | Step lines follow the pedometer contract | Cumulative and monotone | tools/sim-lab/tests/test_motion_steps.py::test_steps_and_distance_are_monotone_and_lines_only_on_change |
| EP-27 | Step lines follow the pedometer contract | Counter reset | tools/sim-lab/tests/test_motion_steps.py::test_counter_reset_restarts_the_count; test_motion_integration.py::test_counter_reset_event_through_the_scenario |
| EP-27 | Step error model is explicit and parameterised | Missed steps | tools/sim-lab/tests/test_motion_steps.py::test_cart_p_miss_undercounts |
| EP-27 | Step error model is explicit and parameterised | Latency and batching | tools/sim-lab/tests/test_motion_steps.py::test_latency_and_batching_with_zero_jitter |
| EP-27 | Step error model is explicit and parameterised | Out-of-range parameter | tools/sim-lab/tests/test_motion_params.py::test_out_of_range_override_names_parameter_and_range, ::test_cli_exit_code_2_for_out_of_range_and_unknown_motion_key |
| EP-27 | Heading lines follow the compass contract | Bearing convention | tools/sim-lab/tests/test_motion_heading.py::test_bearing_convention_plus_x_is_90_and_up_is_0 |
| EP-27 | Heading lines follow the compass contract | North offset | tools/sim-lab/tests/test_motion_heading.py::test_north_offset_shifts_every_bearing |
| EP-27 | Heading lines follow the compass contract | Invalid zone | tools/sim-lab/tests/test_motion_heading.py::test_invalid_zone_gives_accuracy_minus_one |
| EP-27 | Heading error model is explicit, bounded and lagged | Turn response | tools/sim-lab/tests/test_motion_heading.py::test_turn_response_of_the_lag_filter, ::test_turn_takes_the_short_way_around_north |
| EP-27 | Heading error model is explicit, bounded and lagged | Bounded drift | tools/sim-lab/tests/test_motion_heading.py::test_drift_is_bounded_with_the_set_standard_deviation |
| EP-27 | Heading error model is explicit, bounded and lagged | Disturbance zone | tools/sim-lab/tests/test_motion_heading.py::test_disturbance_zone_bias_and_accuracy |
| EP-27 | Motion generation is deterministic and independent of other streams | Rerun | tools/sim-lab/tests/test_motion_integration.py::test_rerun_is_byte_identical_and_seed_changes_motion |
| EP-27 | Motion generation is deterministic and independent of other streams | BLE plan change | tools/sim-lab/tests/test_motion_integration.py::test_ble_plan_change_leaves_motion_lines_unchanged |
| EP-27 | Provenance and labels of motion data | Hash changes with parameters | tools/sim-lab/tests/test_motion_integration.py::test_hash_changes_with_a_motion_parameter |
| EP-27 | Provenance and labels of motion data | Documentation drift | tools/sim-lab/tests/test_motion_params.py::test_model_doc_lists_every_motion_parameter_and_states_the_labels |
| EP-27 | Catalogue scenarios with motion validate and are walkable | Catalogue generation | tools/sim-lab/tests/test_catalogue.py::test_motion_scenarios_have_heading_and_step_lines, ::test_motion_scenarios_are_motion_scenarios; test_motion_integration.py::test_motion_recordings_pass_conformance_and_anonymization |
| EP-27 | Catalogue scenarios with motion validate and are walkable | Unknown motion key | tools/sim-lab/tests/test_motion_integration.py::test_unknown_motion_key_and_out_of_range_are_invalid_input |
| EP-27 | Catalogue scenarios with motion validate and are walkable | Field names match the app records | tools/sim-lab/tests/test_motion_integration.py::test_motion_lines_use_the_app_record_keys; test_motion_steps.py::test_step_keys_equal_app_record_keys |

## EP-28 extend-ci-test-coverage

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-28 | Every automated test suite is run by CI or exempt with a reason | New test file without a suite | scripts/ci/test_check_test_inventory.py::test_file_without_suite |
| EP-28 | Every automated test suite is run by CI or exempt with a reason | Command missing from the workflow | scripts/ci/test_check_test_inventory.py::test_command_missing_in_workflow, ::test_missing_workflow_file |
| EP-28 | Every automated test suite is run by CI or exempt with a reason | Stale entry | scripts/ci/test_check_test_inventory.py::test_stale_suite_prefix, ::test_stale_exempt_prefix |
| EP-28 | Every automated test suite is run by CI or exempt with a reason | Exempt entry needs a reason | scripts/ci/test_check_test_inventory.py::test_exempt_reason_empty, ::test_exempt_reason_19_characters, ::test_exempt_reason_20_characters_is_valid |
| EP-28 | Every automated test suite is run by CI or exempt with a reason | Repository is consistent | scripts/ci/test_check_test_inventory.py::test_consistent_repository_returns_0; CI job `test-inventory` runs the checker on the repository |
| EP-28 | Script and legacy admin suites run in CI | Planner test fails | CI-Schritt: `.github/workflows/extra-tests.yaml` job `python-scripts` (matrix entry, coverage step with `if: always()`); workflow structure, no test |
| EP-28 | Script and legacy admin suites run in CI | Beacon-planner test fails | CI-Schritt: extra-tests.yaml `python-scripts` matrix entry without coverage (comment on coverage.py shadowing); no test |
| EP-28 | Script and legacy admin suites run in CI | Beacon-planner suite is green on the committed layout | scripts/beacon-planner/test_planner.py, test_units.py (run by `python-scripts`) |
| EP-28 | Script and legacy admin suites run in CI | Missing layout fixture is reported once | scripts/beacon-planner/test_planner.py module-level `AssertionError("Layout fixture missing: ...")` (import-time check, itself not tested) |
| EP-28 | Script and legacy admin suites run in CI | Legacy admin tests run with their dependencies | CI-Schritt: extra-tests.yaml job `legacy-admin-node` (`npm ci` before tests); no test |
| EP-28 | Coverage reports are produced and never gate | Backend report is uploaded | CI-Schritt: `.github/workflows/ci.yaml` artifact `backend-jacoco`; no test |
| EP-28 | Coverage reports are produced and never gate | Low coverage does not fail the build | CI-Schritt: ci.yaml / extra-tests.yaml coverage steps carry no threshold ("informational"); no test |
| EP-28 | Coverage reports are produced and never gate | Existing gate unchanged | Mensch 5.5 (review of the workflow diff in the PR); no test |
| EP-28 | Coverage tooling is pinned, free and development-only | Vitest coverage package matches vitest | scripts/ci/test_scenario_gaps.py::VitestCoveragePackageMatchesVitest (reads both package-lock.json files: vitest and @vitest/coverage-v8 resolve to the same version in each project and across both) |
| EP-28 | Coverage tooling is pinned, free and development-only | Bundle unchanged | CI-Schritt: `npm run check:bundle` in pilot-showcase (scripts/check-bundle-budget.mjs); build output not asserted by a test |

## EP-29 add-positioning-lab-headless-cli

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-29 | Lab offers a headless evaluation command | Evaluate the synthetic sample recording | tools/beacon-lab/src/cli/main.test.ts "exit 0: stdout holds exactly the JSON"; smoke.test.ts "evaluates the synthetic sample in a real process" |
| EP-29 | Lab offers a headless evaluation command | Same numbers as the pipeline | tools/beacon-lab/src/cli/headless.test.ts "equals a direct runPositioning call" |
| EP-29 | Lab offers a headless evaluation command | Browser-only code is not loaded | tools/beacon-lab/src/cli/closure.test.ts "reaches no browser-only module", "imports no react and no DOM-bound package", "touches no browser globals in src/cli" |
| EP-29 | Headless results keep origin, unit, warnings and the engine label | Unconfirmed scale stays in layout units | tools/beacon-lab/src/cli/headless.test.ts "keeps the scale unconfirmed without a note and reports layout units"; main.test.ts "--confirm-scale switches the unit to metres" |
| EP-29 | Headless results keep origin, unit, warnings and the engine label | Confirmation needs a note | tools/beacon-lab/src/cli/args.test.ts "rejects an empty --confirm-scale note" |
| EP-29 | Headless results keep origin, unit, warnings and the engine label | Synthetic data is labelled | tools/beacon-lab/src/cli/main.test.ts "labels synthetic input" |
| EP-29 | Headless results keep origin, unit, warnings and the engine label | Undeclared origin is unknown | tools/beacon-lab/src/cli/main.test.ts "an undeclared recording is unknown, not real, whatever its file name says (EP-03)" |
| EP-29 | Headless results keep origin, unit, warnings and the engine label | Every DataOrigin is accepted and simulated is derived | tools/beacon-lab/src/cli/args.test.ts "accepts every DataOrigin for --origin"; main.test.ts "sets simulated for synthetic and simulated only; no non-measured origin reads as real" |
| EP-29 | Headless results keep origin, unit, warnings and the engine label | Engine label is always present | tools/beacon-lab/src/cli/main.test.ts "exit 0: stdout holds exactly the JSON" (`cli.engine` equals lab-approximation, line 17), "--out writes the file ...", "--demo-plan with the synthetic lab example" |
| EP-29 | Headless evaluation is deterministic when the clock is fixed | Two runs with a fixed clock | tools/beacon-lab/src/cli/headless.test.ts "is deterministic with a fixed clock (ids, timestamps, result)"; main.test.ts "two runs with the same --now are byte-identical; without --now only timestamps differ" |
| EP-29 | Headless evaluation is deterministic when the clock is fixed | Golden file | tools/beacon-lab/src/cli/golden.test.ts "weighted-centroid on the synthetic sample matches samples/cli/expected-weighted-centroid.json" |
| EP-29 | Exit codes and streams are fixed | Blocking import issue | tools/beacon-lab/src/cli/headless.test.ts "raises CliDataError for a blocking import issue"; main.test.ts "exit 2: unreadable and invalid inputs, nothing on stdout" |
| EP-29 | Exit codes and streams are fixed | Unknown flag | tools/beacon-lab/src/cli/args.test.ts "rejects unknown flags, commands and stray arguments"; smoke.test.ts "exits 1 for an unknown flag and prints nothing on stdout"; main.test.ts "exit 1: usage errors write only to stderr" |
| EP-29 | Exit codes and streams are fixed | Calibration overlaps evaluation | tools/beacon-lab/src/cli/main.test.ts "exit 3: calibration overlapping the evaluation file"; headless.test.ts "overlapping calibration raises LeakageError" |
| EP-29 | Exit codes and streams are fixed | Fingerprint algorithm without calibration | tools/beacon-lab/src/cli/main.test.ts "exit 2: knn-fingerprint without calibration, no result"; headless.test.ts "knn-fingerprint without calibration raises CliDataError" |
| EP-29 | Quality gates fail on bad or missing values | Gate passes | tools/beacon-lab/src/cli/gates.test.ts "passes and records value and unit (LE)"; main.test.ts "exit 0: passing gates are recorded" |
| EP-29 | Quality gates fail on bad or missing values | Gate fails | tools/beacon-lab/src/cli/gates.test.ts "fails when the limit is violated and keeps the unit m"; main.test.ts "exit 4: failed gate still writes the result and records every gate" |
| EP-29 | Quality gates fail on bad or missing values | No reference points | tools/beacon-lab/src/cli/gates.test.ts "no epoch with reference: rates and distances never pass"; main.test.ts "exit 4: a recording without reference points fails the gate with value null" |
| EP-29 | Quality gates fail on bad or missing values | Several failing gates | tools/beacon-lab/src/cli/gates.test.ts "evaluates every gate, not only the first failing one" |
| EP-29 | Configuration overrides are strict | Unknown key | tools/beacon-lab/src/cli/args.test.ts "names unknown keys with their path"; main.test.ts "--config: override applied and visible; strict errors exit 1" |
| EP-29 | Configuration overrides are strict | Override is applied and visible | tools/beacon-lab/src/cli/headless.test.ts "applies config overrides and an explicit algorithm"; main.test.ts "--config: override applied and visible; strict errors exit 1" |
| EP-29 | Configuration overrides are strict | Half a path-loss model | tools/beacon-lab/src/cli/args.test.ts "rejects half a path-loss model"; headless.test.ts "uses a manual path-loss model only as a pair" |

## EP-30 fix-engineering-doc-drift

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-30 | Living documents reference only existing repository paths | Moved file is named with its old path | scripts/docs/check-doc-references.test.mjs "moved file named with its old path is reported" |
| EP-30 | Living documents reference only existing repository paths | Relative reference inside the documented folder | scripts/docs/check-doc-references.test.mjs "relative reference resolves through an ancestor directory" |
| EP-30 | Living documents reference only existing repository paths | Line and symbol suffixes | scripts/docs/check-doc-references.test.mjs "line and symbol suffixes are stripped" |
| EP-30 | Living documents reference only existing repository paths | Placeholders, globs and code fences are skipped | scripts/docs/check-doc-references.test.mjs "placeholders, globs and code fences are skipped" |
| EP-30 | Markdown links in living documents resolve | Broken relative link | scripts/docs/check-doc-references.test.mjs "broken relative link is reported, fragment stripped" |
| EP-30 | Markdown links in living documents resolve | External link and anchor | scripts/docs/check-doc-references.test.mjs "external links and anchors are ignored" |
| EP-30 | Exceptions are explicit, justified and cannot rot | Allowed branch name | scripts/docs/check-doc-references.test.mjs "allow entry silences a token" |
| EP-30 | Exceptions are explicit, justified and cannot rot | Allow entry no longer needed | scripts/docs/check-doc-references.test.mjs "unused allow entry is STALE_ALLOW" |
| EP-30 | Exceptions are explicit, justified and cannot rot | Entry without reason | scripts/docs/check-doc-references.test.mjs "empty reason is a config error", "exclude entry without reason is a config error" |
| EP-30 | Check output is deterministic and offline | Two runs on the same tree | scripts/docs/check-doc-references.test.mjs "output is deterministic and sorted" |
| EP-30 | Pull requests that change documentation run the check | Pull request breaks a path | CI-Schritt: `.github/workflows/docs-check.yaml` step `node scripts/docs/check-doc-references.mjs` (workflow, no test) |
| EP-30 | Known contradictions stay fixed | Regression of a fixed sentence | scripts/docs/known-contradictions.test.mjs (4 tests: STORE_DATA_ENTRY.md, spar-markt README, IOS_INTEGRATION_SPEC.md, TESTING.md counts) |

## EP-38 optimize-shopping-route-order

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-38 | The backend orders shopping stops as a tour on the walkable graph | Products are ordered along the walkable graph | VEC route-open-room-order; RES::ordersTheStopsAlongTheWalkableGraph; PL::distanceInAnOpenRoomIsTheManhattanLength |
| EP-38 | The backend orders shopping stops as a tour on the walkable graph | Two items on the same shelf are one visit | VEC route-two-stops-one-shelf; PL::stopsOnTheSameCellAreOneVisit |
| EP-38 | The backend orders shopping stops as a tour on the walkable graph | Unknown store | RES::unknownAndInactiveStoresAre404 |
| EP-38 | The backend orders shopping stops as a tour on the walkable graph | Invalid request is rejected without echoing its content | RES::invalidRequestsAre400AndDoNotEchoSubmittedValues (61 stops, empty, duplicate id, blank id, non-finite start, bad mode); SV::invalidRequestsAreRejectedWithGermanMessagesThatDoNotEchoValues |
| EP-38 | The backend orders shopping stops as a tour on the walkable graph | Nothing is stored | RES::aSuccessfulRequestWithAStartPointLeavesNoRowBehind (no error-log or audit repository call); no logger exists in the planner, service or resource classes (checked by reading, not by a test) |
| EP-38 | The tour is built deterministically by nearest neighbour and 2-opt | 2-opt shortens a nearest-neighbour tour | VEC route-two-opt-crossing; PL::twoOptRemovesTheCrossingOfNearestNeighbour |
| EP-38 | The tour is built deterministically by nearest neighbour and 2-opt | Equal distances keep list order | VEC route-tie-keeps-request-order; PL::equalDistancesKeepTheLowerRequestIndex |
| EP-38 | The tour is built deterministically by nearest neighbour and 2-opt | Repeated request gives the same body | RES::repeatedRequestsGiveByteIdenticalBodies; PL::theSameInputGivesTheSameOutput |
| EP-38 | The tour starts at the given point or the entrance and may end at a checkout | Tour ends at the nearest sensible checkout | VEC route-two-checkouts-near-one; PL::theNearerSensibleCheckoutWinsAndTiesKeepTheLowerIndex; RES::theCheckoutLegIsPartOfTheTotal |
| EP-38 | The tour starts at the given point or the entrance and may end at a checkout | The end influences the order | VEC route-checkout-end-aware; PL::theFixedEndChangesTheOrder |
| EP-38 | The tour starts at the given point or the entrance and may end at a checkout | Start inside a shelf | VEC route-start-inside-shelf; SV::aStartPointInTheFreeAreaIsUsedAndAStartOutsideTheGridFallsBackToTheEntrance |
| EP-38 | The tour starts at the given point or the entrance and may end at a checkout | No start and no entrance | VEC route-no-entrance-no-start, route-no-entrance-with-start; SV::withoutStartAndEntranceTheListOrderIsAnsweredWithNoStart; PL::withoutAStartTheListOrderIsReturned |
| EP-38 | The tour starts at the given point or the entrance and may end at a checkout | Unknown checkout id | VEC route-unknown-checkout-id, route-named-checkout; SV::checkoutSelectionAndIgnoredCheckoutIds |
| EP-38 | The tour starts at the given point or the entrance and may end at a checkout | Layout without checkout | VEC route-layout-without-checkout; PL::noStopsStillRoutesStartToCheckout |
| EP-38 | Stops that cannot be visited are reported, never dropped | Shelf behind a wall | VEC route-unreachable-pocket; PL::aDisconnectedPocketIsReportedNotConnectedAndDoesNotChangeTheRest; SV::shelfWithoutAccessCellAndShelfBehindAWallAreReported |
| EP-38 | Stops that cannot be visited are reported, never dropped | Unknown layout code | VEC route-unknown-layout-code; SV::theFirstShelfInElementOrderWinsAndAShorterBaseNeverMatchesALongerOne |
| EP-38 | Stops that cannot be visited are reported, never dropped | Every stop is accounted for | PRP::randomLayoutsKeepTheInvariants (every stop exactly once in order or unreachable); SV::everyRepositoryLayoutAnswersTwentyStopsWithoutException |
| EP-38 | Work is bounded by counted limits and the result says when a limit applied | Budget exhausted | VEC route-budget-exhausted; PL::anExhaustedBudgetReturnsAValidOrderAndSaysSo |
| EP-38 | Work is bounded by counted limits and the result says when a limit applied | Grid too large | VEC route-grid-too-large; SV::aGrid600By500AnswersTheListOrderWithGridTooLarge; PL::aGridAboveTheLimitGivesTheRequestOrderWithoutDistances |
| EP-38 | Work is bounded by counted limits and the result says when a limit applied | List order requested | VEC route-list-order-mode; PL::listOrderKeepsTheRequestOrderAndStillReportsTheCheckoutLeg |
| EP-38 | Work is bounded by counted limits and the result says when a limit applied | Realistic list stays fast | PERF::sixtyStopsOnTheDefaultLayoutStayWithinTheRecordedBudget (60 stops, 2 s budget, determinism) |
| EP-38 | The route-order request is rate limited | Limit reached | RL::routeOrderOverTheLimitGets429WithRetryAfterAndTheLayoutReadStays200; MobileRateLimitFilterTest::mapsLimitedRoutesToRuleGroups |
| EP-38 | The route-order request is rate limited | Other mobile routes are unaffected | RL::routeOrderOverTheLimitGets429... (layout read stays 200, other client has its own budget) |
| EP-38 | Route-order behaviour is verified by shared vectors | All vector cases pass | VEC::everyCaseMatchesItsExpectedValues |
| EP-38 | Route-order behaviour is verified by shared vectors | Rule drift is caught | VEC::ruleBlockEqualsResource (one assertion per key, message names the key; also fails on a key-count mismatch); RUL::resourceHasTheDocumentedValues |

## EP-41 add-offline-store-package

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-41 | Store offline package manifest | Manifest of an active store | RES::manifestReturns200WithStrongEtagAndNoCache; SVC::beaconAssignmentChange... (counts 1 and 2); OSI::catalogueHoldsExactlyTheOwnProductsSortedById (205) |
| EP-41 | Store offline package manifest | Nothing changed since the last manifest | RES::manifestAnswers304ForQuotedWeakListAndWildcard; ::manifestWithOtherEtagReturns200 |
| EP-41 | Store offline package manifest | Identical data gives an identical manifest | SVC::identicalDataGivesIdenticalManifestBytes; BLD::manifestBytesAreStableForIdenticalParts; CAC::reusesWithinTimeToLiveAndRebuildsAfterIt (after expiry) |
| EP-41 | Store offline package manifest | Unknown or inactive store | RES::unknownStoreIs404; SVC::inactiveOrUnknownStoreGivesNotFound |
| EP-41 | Offline package parts are canonical and verifiable | Client verifies a part | RES::partReturns200WithBodyHashEqualToVersionAndEtag; BLD::versionIsTheSha256OfTheBytes; CAN::sha256OfFixedDocumentEqualsHandComputedConstant |
| EP-41 | Offline package parts are canonical and verifiable | Only the changed part differs | SVC::beaconAssignmentChangeChangesOnlyTheBeaconsVersionAndThePackageVersion |
| EP-41 | Offline package parts are canonical and verifiable | Unknown part name | RES::unknownPartIs404; SVC::unknownPartGivesNotFound |
| EP-41 | Offline package parts are canonical and verifiable | Key order does not change the version | BLD::layoutKeyOrderDoesNotChangeTheVersion; CAN::keyOrderDoesNotChangeTheBytes |
| EP-41 | Layout part equals the layout route | Active layout | SVC::layoutPartEqualsTheLayoutRouteBodyForAnActiveStore; BLD::layoutPartForActiveAndDefaultResponses |
| EP-41 | Layout part equals the layout route | Store without active layout | SVC::layoutPartForADefaultStore |
| EP-41 | Layout part equals the layout route | Layout content changes behind the same layout id | SVC::sameLayoutIdWithChangedLayoutJsonGivesANewLayoutVersion |
| EP-41 | Beacons part lists the active beacons of the store | Assigned and archived beacons | partial: SVC::archivedBeaconsAreLeftOut, BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised, ::beaconTieIsBrokenByBeaconCode cover archive and sort; "beacon of another store" and "released assignment" rest on the query `store.id = ?1 and isActive = true` in `BeaconAssignmentRepository.listActiveByStoreId`, which no test runs (the repository is mocked everywhere, no database test exists in the backend) |
| EP-41 | Beacons part lists the active beacons of the store | UUID-only registration | BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised |
| EP-41 | Beacons part lists the active beacons of the store | Hyphenated UUID in the registry | BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised; ::invalidUuidIsSkippedAndCounted |
| EP-41 | Catalogue part contains the store's own products within a limit | Store with its own catalogue | OSI::catalogueHoldsExactlyTheOwnProductsSortedById; RDR::searchAfterIsForwardedAndRequestFiltersByStoreCodeAndSortsById; SVC::cataloguePartIsSortedAndUsesTheStoreCode |
| EP-41 | Catalogue part contains the store's own products within a limit | Store without own products | OSI::storeWithoutOwnProductsGetsAnEmptyCatalogue; BLD::emptyCatalogueIsValid; RDR::emptyStore |
| EP-41 | Catalogue part contains the store's own products within a limit | More products than the limit | OSI::oneProductAboveTheLimitIsTruncated; RDR::twentyFullPagesFollowedByNonEmptyProbeIsTruncated; BLD::catalogueExposesOnlyFourFieldsAndPassesTruncatedThrough; BLD::manifestEntryMapsCountAndTruncated |
| EP-41 | Catalogue part contains the store's own products within a limit | Exactly the limit | OSI::exactlyTheLimitIsNotTruncated; RDR::twentyFullPagesFollowedByEmptyProbeIsNotTruncated |
| EP-41 | Catalogue part contains the store's own products within a limit | Invalid documents | BLD::catalogueIsSortedByIdAndSkipsInvalidDocuments |
| EP-41 | Catalogue reads are bounded and cached | Repeated manifest requests | CAC::reusesWithinTimeToLiveAndRebuildsAfterIt (one build inside the time to live) |
| EP-41 | Catalogue reads are bounded and cached | Concurrent first requests | CAC::concurrentCallersShareOneBuild |
| EP-41 | Catalogue reads are bounded and cached | Cache store limit | CAC::evictsTheOldestStoreAtTheLimit |
| EP-41 | Search index failure does not block layout and beacons | Index unreachable | RES::indexOutageAnswers503WithRetryAfterForManifestAndCatalogue; SVC::catalogueFailureDoesNotBlockLayoutAndBeacons; RDR::ioExceptionBecomesCatalogueUnavailable; CAC::failedBuildIsNotCached |
| EP-41 | Search index failure does not block layout and beacons | Layout during index outage | RES::layoutAndBeaconsAreServedWhileTheCatalogueFails; SVC::catalogueFailureDoesNotBlockLayoutAndBeacons |
| EP-41 | Offline package routes are anonymous and contain no personal data | Anonymous request | RES::anonymousRequestIsAllowed |
| EP-41 | Offline package routes are anonymous and contain no personal data | Write method | RES::writeMethodsAre405 |
| EP-41 | Clients store the package as a verified set | Part changed between manifest and download | deferred: client behaviour, owned by `add-ios-offline-store-package-client` ("Data changed between manifest and part", "Permanent drift"); no Swift client exists yet |
| EP-41 | Clients store the package as a verified set | Download interrupted | deferred: same change ("Interrupted replacement") |

## EP-42 improve-product-search-relevance

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-42 | Search quality is an enforced gate with per-kind floors | A change makes a kind worse | **NEW** SQB::aKindThatLosesARelevantProductIsNamedWithItsMetric, ::aDropJustBeyondTheToleranceFails, ::aDropWithinTheToleranceAndAnImprovementPass, ::aKindMissingFromTheBaselineIsReportedInsteadOfIgnored, ::theGlobalFloorIsCheckedToo; the failing query list is built in SQT::measureSearchQuality (OpenSearch-gated). Before this audit `SearchQualityBaseline.violations` had no test although its header comment says "unit tested". |
| EP-42 | Search quality is an enforced gate with per-kind floors | Baseline is raised deliberately | partial (process): the comparison reads `baseline.json`, so a raised file is the new floor (SQB::anEmptySkeletonHasNoValuesAndTheCommittedBaselineHas, ::aKindMissingFromTheBaselineIsReportedInsteadOfIgnored); "in the same commit with a message" is a review rule, not testable |
| EP-42 | Search quality is an enforced gate with per-kind floors | Ranking position is pinned | SQM::top1HitAndMiss, ::top1MissInSecondPlaceLowersTheQueryMrrToOneHalf; SQB::aPinnedTop1MissLowersTheTop1RateBelowTheFloor (**NEW**) |
| EP-42 | Search quality is an enforced gate with per-kind floors | Query data is consistent | SQD::everyRelevantAndTop1IdExistsInACatalogueFile, ::everyKindHasAtLeastFiveQueries, ::threeAndFourColumnRowsBothParse, ::extraProductIdsAreUniqueAndStartAt9001 |
| EP-42 | Search quality is an enforced gate with per-kind floors | OpenSearch is not reachable | partial: skip locally / fail in CI is `SQT.requireOpenSearch` plus `isCi()`; no test drives the two branches (they depend on the environment) |
| EP-42 | Search quality is an enforced gate with per-kind floors | CI port is used | SQD::portFallsBackToStoreIsolationVariable, ::qualityPortWinsOverFallback, ::defaultPortIs9201AndBlankValuesAreIgnored |
| EP-42 | German compound words in a query match their parts | Compound query finds separate words | SQT::measureSearchQuality (query "Vollmilchschokolade", kind compound-query, relevant 9001, gated by the per-kind baseline; OpenSearch-gated); IDX::decompoundFilterIsADictionaryDecompounderWithInjectedWordList, ::nameCompoundSubfieldUsesTheCompoundAnalyzers |
| EP-42 | German compound words in a query match their parts | Part query finds a compound | partial: "wasser" is a baseline query (kind compound) and the product is found; the clause "ranks above a product that matches only through name.parts" is not asserted by any test |
| EP-42 | German compound words in a query match their parts | Old index without the subfield | QRY::mappingWithPrefixAndPartsButWithoutCompoundOmitsOnlyTheCompoundClause, ::legacyMappingWithoutSubfieldsDropsOnlyPrefixAndPartsClauses |
| EP-42 | German compound words in a query match their parts | Word list entry is not normalised | IDX::compoundWordFileParsesWithoutCommentsOrBlankLinesAndFoldsUmlauts, ::compoundWordFileInTheRepositoryIsNormalizedAndUnique, ::injectedCompoundWordsReplaceEmptyWordList |
| EP-42 | Category intent reorders results but never widens them | Shelf-mates of the category rank higher | SQT::shelfMatesOfTheCategoryRankHigher (OpenSearch-gated); QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly |
| EP-42 | Category intent reorders results but never widens them | Category alone does not add results | SQT::categoryAloneDoesNotAddResults (OpenSearch-gated); QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly (hint is outside the required text clause) |
| EP-42 | Category intent reorders results but never widens them | Category index fails | HNT::ioExceptionGivesEmptyListAndIsNotRetriedWithinTheTtl, ::runtimeExceptionFromTheRepositoryNeverReachesTheSearch; QRY::failingHintSourceGivesTheSameQueryAsWithoutHint |
| EP-42 | Category intent reorders results but never widens them | No matching category | HNT::queryWithoutCategoryWordMatchesNothing; QRY::withoutHintThereIsNoCategoryClause |
| EP-42 | Category intent reorders results but never widens them | Store scope is unchanged | QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly (storeCode filter stays in the filter clauses); QRY::storeFilterStaysInFilterClausesAndQueryKeepsShouldPart |
| EP-42 | Search response contract stays unchanged by relevance work | Response fields | **NEW** PCT::everyElementHasExactlyTheDocumentedFields, ::aProductKeyIsTheOnlyPossibleAdditionAndOnlyWhenSet (`productKey` is the EP-21 field, serialised only when set) |

## EP-47 add-privacy-and-retention-controls

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-47 | Validated retention configuration | Zero days would delete everything | RP::zeroDaysOfUpsellEventsIsRejectedWithThePropertyName (validate); **NEW** RVT::startFailsAndNamesTheProperty_whenUpsellEventsDaysIsZero (start-up hook) |
| EP-47 | Validated retention configuration | Defaults are valid | RP::defaultsRegisterEightStepsInOrderWithEffectiveValues; **NEW** RVT::startSucceedsWithTheDefaults |
| EP-47 | Validated retention configuration | Negative opt-in value | RP::negativeOptInValuesAreRejectedZeroIsAllowed; **NEW** RVT::startFailsAndNamesTheProperty_whenAuditActorDaysIsNegative |
| EP-47 | Retention policy registry | All steps are registered | RP::defaultsRegisterEightStepsInOrderWithEffectiveValues; RR::adminSeesEightStepsWithDefaults |
| EP-47 | Retention run status | Failing step is visible | DJ::failingStepIsRecordedFailedAndOthersOk; ErrorLogRetentionJobTest::failureIsRecordedAndNotThrown |
| EP-47 | Retention run status | No run yet | RL::noRunGivesNull; RR::lastRunIsNullUntilRecordedThenFilled |
| EP-47 | Admin retention endpoint | Admin reads the policy | RR::adminSeesEightStepsWithDefaults, ::responseContainsOnlyTheSpecifiedKeys |
| EP-47 | Admin retention endpoint | Non-admin is refused | RR::storeManagerIsForbidden, ::regionManagerIsForbidden |
| EP-47 | Admin retention endpoint | Anonymous is refused | RR::anonymousIsUnauthorized |
| EP-47 | Opt-in anonymisation of audit actors | Old human audit entry is anonymised | PG::oldHumanAuditEntryIsAnonymisedAndStructureKept; DataRetentionServiceTest::anonymiseAuditActorsIssuesTwoStatementsAndSumsCounts |
| EP-47 | Opt-in anonymisation of audit actors | User access entry loses personal content | PG::userAccessEntryLosesPersonalContent |
| EP-47 | Opt-in anonymisation of audit actors | System and recent rows stay | PG::systemAndRecentRowsStay |
| EP-47 | Opt-in anonymisation of audit actors | Step is off by default | DJ::optInStepsAreSkippedAtZero |
| EP-47 | Opt-in anonymisation of audit actors | Idempotent | PG::auditStepIsIdempotent, ::disabledAccessStepIsIdempotent |
| EP-47 | Opt-in anonymisation of disabled access assignments | Disabled assignment is anonymised | PG::disabledAssignmentIsAnonymisedWithoutChangingScopeOrStatus |
| EP-47 | Opt-in anonymisation of disabled access assignments | Active assignment is never touched | PG::activeAndRecentlyDisabledAssignmentsAreNeverTouched |
| EP-47 | Opt-in anonymisation of disabled access assignments | Listing shows anonymised rows | **NEW** AAS::anonymisedAssignmentIsListedWithItsPlaceholderNameAndNoEmailWhileOtherRowsStayUnchanged |
| EP-47 | Data inventory with coverage check | New table without inventory entry | DI::newTableWithoutInventoryEntryIsReported, ::everyFlywayTableIsInTheInventory |
| EP-47 | Data inventory with coverage check | Registry step without inventory entry | DI::registryStepWithoutInventoryEntryIsDetectable, ::everyRegistryPropertyIsInTheInventory |
| EP-47 | Data inventory with coverage check | Legal columns are marked | DI::legalColumnsAreMarkedAndNoComplianceIsClaimed |

## EP-50 unify-api-error-model

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-50 | Mapped errors share one envelope | A client requests an unknown recipe | partial: resource/mobile/MobileRecipeResourceTest::hidesUnpublishedRecipesThroughService404 (status 404 only); resource/admin/ApiProblemsTest::buildAliasesDetailAndInstanceAndUsesAboutBlank (asserts `error` "Rezept nicht gefunden." on the builder); resource/ApiErrorEnvelopeContractTest::notFound (envelope of a 404) |
| EP-50 | Mapped errors share one envelope | A client sends an invalid dismissal | resource/mobile/MobileUpsellResourceTest::rejectsDismissalSuppressionAboveThirtyDays, ::validatesNestedOpportunityFields (400) |
| EP-50 | Error bodies are problem details with the existing envelope members | Catalog write rejected for a missing store | resource/ProductResourceBulkTest (Markt fehlt ..., line 97 and 142, `error` text); resource/admin/ApiErrorShapeTest::catalogBulkErrorSerialisesWithoutDuplicateMemberNames; ApiErrorEnvelopeContractTest::catalogBulk |
| EP-50 | Error bodies are problem details with the existing envelope members | Existing readers keep working | resource/ApiErrorEnvelopeContractTest (`compare`: `error` equals `detail`, same member names as fixtures); resource/admin/ApiErrorShapeTest::legacyConstructorFillsProblemMembersAndOmitsAbsentOnes |
| EP-50 | Error bodies are problem details with the existing envelope members | Unexpected exception | resource/ApiErrorEnvelopeContractTest::serverError; resource/admin/ApiProblemsTest::serverErrorTextIsGenericAndViolationsAreIgnoredOutsideValidation; ApiThrowableUniqueViolationTest::otherErrorsKeepTheInternalServerErrorStatus, ::correlationIdIsAUuidOutsideARequest |
| EP-50 | Errors carry a stable machine code | Unique violation | ApiThrowableUniqueViolationTest::uniqueViolationIsMappedToConflictWithGenericMessage; ApiErrorEnvelopeContractTest::conflictDuplicate |
| EP-50 | Errors carry a stable machine code | Unknown entity | resource/ApiErrorEnvelopeContractTest::notFound; resource/admin/ApiProblemsTest::codeDefaultsFollowTheStatus |
| EP-50 | Errors carry a stable machine code | Code list is complete | resource/ApiErrorEnvelopeContractTest::everyErrorCodeIsInTheContractEnumeration; admin-ui/src/api/errorMessages.test.ts "the message table holds exactly the codes marked as table" |
| EP-50 | Bean Validation failures list their violations | Invalid region request | ApiViolationExceptionMapperTest::emptyRegionNameIsAValidationFailedEnvelope; ApiErrorEnvelopeContractTest::validationFailed |
| EP-50 | Bean Validation failures list their violations | Deterministic order | ApiViolationExceptionMapperTest::violationsHaveAStableOrder; ApiProblemsTest::violationsAreSortedByFieldThenMessage |
| EP-50 | Bean Validation failures list their violations | Too many violations | ApiViolationExceptionMapperTest::moreThanOneHundredViolationsAreCut; ApiProblemsTest::violationsAreCutAtOneHundredAndDetailSaysSo |
| EP-50 | Problem media type is offered by content negotiation | Client asks for problem details | ApiViolationExceptionMapperTest::problemJsonIsOfferedOnRequest, ::notFoundAnswersProblemJsonWhenOnlyProblemJsonIsAccepted; ApiProblemsTest::mediaTypeFollowsAccept |
| EP-50 | Problem media type is offered by content negotiation | Client sends no Accept header | ApiProblemsTest::mediaTypeFollowsAccept (default media type) |
| EP-50 | Rate limiting uses the same error builder | Limit exceeded | resource/ApiErrorEnvelopeContractTest::rateLimited (code RATE_LIMITED, Retry-After positive); config/MobileRateLimitFilterTest |
| EP-50 | Error bodies are covered by contract tests | Member added to the record only | resource/ApiErrorEnvelopeContractTest::compare ("member names differ" against the fixtures, names the members) |
| EP-50 | Error bodies are covered by contract tests | Fixture drifts from the schema | resource/ApiErrorEnvelopeContractTest::compare, ::everyErrorCodeIsInTheContractEnumeration; admin-ui/src/api/contract-types.test.ts (type level) |
| EP-50 | The admin UI shows German texts by error code | Known code | admin-ui/src/api/client.test.ts "a known error code gives the German table text and keeps the kind" |
| EP-50 | The admin UI shows German texts by error code | Server error with reference | admin-ui/src/api/client.test.ts "a server error shows the reference id and no backend text" |
| EP-50 | The admin UI shows German texts by error code | Older backend without code | admin-ui/src/api/client.test.ts "an unknown code or an old body keeps the backend text, violations still give field errors" |

## EP-56 add-admin-ui-e2e-suite

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-56 | End-to-end suite against the real backend | A UI-to-API contract break is detected | Lokal 6.3 (run `npm run test:e2e` against PostgreSQL and OpenSearch); specs exist: admin-ui/tests/e2e/store-setup.spec.ts, layout-edit.spec.ts, release.spec.ts, catalog-import.spec.ts; none has run in the cloud |
| EP-56 | End-to-end suite against the real backend | Mocked suites are unchanged | admin-ui/playwright.config.ts (`testDir: "tests/browser"`) versus playwright.e2e.config.ts (`testDir: "tests/e2e"`); configuration only, no test |
| EP-56 | Identity in the end-to-end environment | Role check is real | Lokal 6.3 (not run in the cloud): admin-ui/tests/e2e/store-setup.spec.ts "store manager is denied in the UI and by the API", release.spec.ts "store manager has no release button and the API answers 403" (written, not run) |
| EP-56 | Identity in the end-to-end environment | Missing demo access is reported | **fehlt** (check lives in tests/e2e/support/global-setup.ts, no test of it); Lokal 0.4 spike would exercise it |
| EP-56 | Required admin flows | Release reaches customers | Lokal 6.3 (not run in the cloud): admin-ui/tests/e2e/release.spec.ts "admin releases and withdraws a store; customers see it only while released" (written, not run) |
| EP-56 | Required admin flows | Layout publish survives reload | Lokal 6.3 (not run in the cloud): admin-ui/tests/e2e/layout-edit.spec.ts "admin edits a shelf in the editor, saves a draft and publishes it to the mobile layout" (written, not run) |
| EP-56 | Required admin flows | Catalogue import | Lokal 3.4 / 6.3: admin-ui/tests/e2e/catalog-import.spec.ts "admin imports a three-row CSV into a store and the products are stored" (written, not run) |
| EP-56 | Isolation and honesty of the suite | Foreign database is refused | admin-ui/tests/e2e/support/guard.test.ts "a foreign host is refused and the message names host and allow variable", "a missing host is refused and names the variable" |
| EP-56 | Isolation and honesty of the suite | Two runs on one database | Lokal 3.5 (two runs with different E2E_RUN_ID, needs PostgreSQL) |
| EP-56 | Continuous integration of the suite | Failure leaves evidence | CI-Schritt: `.github/workflows/admin-e2e.yaml` upload of `admin-e2e-report` with `if: always()`; Mensch 5.2 confirms the first run |

## EP-58 add-synthetic-store-generator

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-58 | Archetype files are validated, versioned data | Valid archetype passes | tools/sim-lab/tests/storegen/test_archetype_schema.py::test_the_five_archetypes_exist_and_validate, ::test_valid_samples_pass; test_cli.py::test_describe_archetypes |
| EP-58 | Archetype files are validated, versioned data | Unknown key is rejected | tools/sim-lab/tests/storegen/test_archetype_schema.py::test_unknown_key_is_named; test_cli.py::test_unknown_key_in_archetype_file |
| EP-58 | Archetype files are validated, versioned data | Aisle width outside the spatial model reach is rejected | tools/sim-lab/tests/storegen/test_archetype_schema.py::test_aisle_width_4_message |
| EP-58 | Generation is deterministic | Same input gives identical bytes | tools/sim-lab/tests/storegen/test_build.py::test_same_input_gives_identical_bytes; test_cli.py::test_generate_twice_equal_hash |
| EP-58 | Generation is deterministic | Seed changes the store | tools/sim-lab/tests/storegen/test_build.py::test_seed_changes_the_store |
| EP-58 | Generation is deterministic | Committed fixtures are current | tools/sim-lab/tests/storegen/test_fixtures.py::test_regeneration_equals_committed_bytes, ::test_exactly_the_expected_files_are_committed |
| EP-58 | Generated layouts use only the existing layout format | Backend rules hold | tools/sim-lab/tests/storegen/test_validate.py::test_backend_positive, ::test_rule_document_size, ::test_rule_element_count, ::test_rule_unique_id, ::test_rule_meter_equals_section; test_drift.py::test_backend_constants_match_java_source |
| EP-58 | Generated layouts use only the existing layout format | Duplicate category is detected | tools/sim-lab/tests/storegen/test_cli.py::test_check_duplicate_category_exit_3; test_validate.py::test_rule_category_unique_names_both_ids |
| EP-58 | Generated layouts use only the existing layout format | Overlap is detected | tools/sim-lab/tests/storegen/test_cli.py::test_check_overlap_exit_3; test_validate.py::test_overlap_names_both_ids |
| EP-58 | Every generated store is valid under the spatial model | Reachability of all shelves | tools/sim-lab/tests/storegen/test_archetypes_batch.py::test_reachability_and_intended_aisles; test_validate.py::test_unreachable_shelf_enclosed_by_shelves |
| EP-58 | Every generated store is valid under the spatial model | Intended aisle width recovered | tools/sim-lab/tests/storegen/test_archetypes_batch.py::test_fixed_width_archetype_recovers_exactly_three, ::test_reachability_and_intended_aisles |
| EP-58 | Every generated store is valid under the spatial model | Exhausted redraws fail loudly | tools/sim-lab/tests/storegen/test_validate.py::test_exhausted_redraws_fail_loudly; test_cli.py::test_no_fit_exits_3_and_writes_nothing |
| EP-58 | Generated stores are labelled synthetic | Labels present | tools/sim-lab/tests/storegen/test_build.py::test_labels_and_manifest; test_fixtures.py::test_fixture_validates_and_is_labelled |
| EP-58 | Generated stores are labelled synthetic | No real names | tools/sim-lab/tests/storegen/test_fixtures.py::test_deny_list_scan |
| EP-58 | Structural fingerprint and family selection | Distance properties | tools/sim-lab/tests/storegen/test_fingerprint.py::test_equal_layouts_distance_zero_and_features_complete, ::test_symmetry_and_bounds, ::test_distance_is_capped_per_feature |
| EP-58 | Structural fingerprint and family selection | Family honours the threshold | tools/sim-lab/tests/storegen/test_family.py::test_threshold_is_honoured_for_every_pair, ::test_deterministic |
| EP-58 | Structural fingerprint and family selection | Exhaustion | tools/sim-lab/tests/storegen/test_family.py::test_exhaustion; test_cli.py::test_family_exhaustion_exit_4 |
| EP-58 | Structural fingerprint and family selection | Fingerprint works on any layout | tools/sim-lab/tests/storegen/test_fingerprint.py::test_demo_layout_yields_a_fingerprint; test_cli.py::test_check_demo_layout_without_archetype |
| EP-58 | The command line has defined exit codes and no side effects outside the output directory | Output confined to --out | tools/sim-lab/tests/storegen/test_cli.py::test_generate_writes_exactly_two_files, ::test_family_writes_only_inside_out_and_is_repeatable |
| EP-58 | The command line has defined exit codes and no side effects outside the output directory | Missing archetype | tools/sim-lab/tests/storegen/test_cli.py::test_unknown_archetype_lists_ids |
| EP-58 | The generator does not change the benchmark generator or product layouts | Independent of the benchmark package | tools/sim-lab/tests/storegen/test_cli.py::test_works_without_the_benchmark_package, ::test_no_module_imports_the_benchmark_package |

## EP-63 compare-positioning-technologies-study

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-63 | The study compares four candidate technologies for the Indooro use case | Complete study passes | scripts/docs/check-technology-study.test.mjs "complete study is clean" |
| EP-63 | The study compares four candidate technologies for the Indooro use case | Missing section | scripts/docs/check-technology-study.test.mjs "missing section" |
| EP-63 | The study compares four candidate technologies for the Indooro use case | Missing banner | scripts/docs/check-technology-study.test.mjs "missing banner" |
| EP-63 | Every matrix cell is traceable to a repository source or marked source needed | Untagged cell | scripts/docs/check-technology-study.test.mjs "untagged cell" |
| EP-63 | Every matrix cell is traceable to a repository source or marked source needed | Reference id not defined | scripts/docs/check-technology-study.test.mjs "unknown ref" |
| EP-63 | Every matrix cell is traceable to a repository source or marked source needed | Reference defined but unused or duplicated | scripts/docs/check-technology-study.test.mjs "unused and duplicate ref" |
| EP-63 | Every matrix cell is traceable to a repository source or marked source needed | Cited repository file does not exist | scripts/docs/check-technology-study.test.mjs "cited file missing" |
| EP-63 | Every matrix cell is traceable to a repository source or marked source needed | Gap stays a gap | partial: scripts/docs/check-technology-study.test.mjs "negative controls" (partial reading; "matrix with wrong column count" covers the cell shape), Mensch 6.1 closes the `source needed` cells |
| EP-63 | Figures carry a tag and no figure is invented | Untagged figure | scripts/docs/check-technology-study.test.mjs "untagged figure" |
| EP-63 | Figures carry a tag and no figure is invented | Figure with condition and tag | scripts/docs/check-technology-study.test.mjs "tagged figure with condition is clean" |
| EP-63 | The study claims no measurement, no price and no purchase | Measurement claim | scripts/docs/check-technology-study.test.mjs "measurement claim" |
| EP-63 | The study claims no measurement, no price and no purchase | Price or purchase wording | scripts/docs/check-technology-study.test.mjs "price and purchase wording" |
| EP-63 | The study respects AD-2 and the positioning decision rule | Study without reference to the decision | scripts/docs/check-technology-study.test.mjs "missing anchor reference" |
| EP-63 | The study respects AD-2 and the positioning decision rule | Decision documents untouched | **fehlt** (no test or CI check asserts that the decision documents are unchanged; reviewed by diff only) |
| EP-63 | The checker is deterministic and fails closed | Missing argument | scripts/docs/check-technology-study.test.mjs "CLI exit codes" |
| EP-63 | The checker is deterministic and fails closed | Same input, same output | scripts/docs/check-technology-study.test.mjs "deterministic" |

## EP-64 harden-field-scripts

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-64 | Field recordings are validated as a timeline | Clock set back during the walk | VR.TimelineRules::test_clock_back_is_error (line 62, message names 990.0 and 1060.0) |
| EP-64 | Field recordings are validated as a timeline | Clock set forward | VR.TimelineRules::test_clock_forward_is_error, ::test_forward_exactly_at_limit_is_not_error |
| EP-64 | Field recordings are validated as a timeline | Pedometer steps stamped by interval end | VR.TimelineRules::test_steps_are_excluded_from_ordering, ::test_session_is_excluded_from_ordering |
| EP-64 | Field recordings are validated as a timeline | Empty file | VR.TimelineRules::test_empty_file; VR.CommandLine::test_empty_file_exit_1; checker unchanged: test_check_recording_anonymized.py |
| EP-64 | Field recordings are validated as a timeline | Garbage input | VR.TimelineRules::test_garbage_lines_do_not_raise, ::test_non_string_input_does_not_raise |
| EP-64 | Recording quality problems are reported as warnings | Hole in the measurement stream | VR.TimelineRules::test_measurement_gap, ::test_gap_of_three_second_synthetic_example, ::test_no_gap_at_exactly_ten_seconds; VR.CommandLine::test_warning_only_and_strict (still valid) |
| EP-64 | Recording quality problems are reported as warnings | Same marker pressed twice at one place | VR.TimelineRules::test_marker_pressed_twice_at_one_place |
| EP-64 | Recording quality problems are reported as warnings | Marker pressed at two places | VR.TimelineRules::test_marker_at_two_places (names M3 and "Zeile 42") |
| EP-64 | Recording quality problems are reported as warnings | Continuous simulated truth | VR.TimelineRules::test_continuous_truth_does_not_silence_no_truth_or_move |
| EP-64 | Recording quality problems are reported as warnings | Calibration run without markers | VR.TimelineRules::test_no_truth_not_for_calibration, ::test_no_truth_for_role_evaluation |
| EP-64 | Recording quality problems are reported as warnings | Warnings are capped | VR.TimelineRules::test_warning_cap_lists_five_and_counts_all (5 listed, total 40) |
| EP-64 | The command line has defined exit codes and output | Clean recording | VR.CommandLine::test_clean_recording_exit_0, ::test_committed_fixture_exit_0 |
| EP-64 | The command line has defined exit codes and output | Warning only, strict mode | VR.CommandLine::test_warning_only_and_strict (0, then 1) |
| EP-64 | The command line has defined exit codes and output | Unreadable file | VR.CommandLine::test_directory_exit_2_single_line, ::test_missing_and_binary_exit_2 |
| EP-64 | The command line has defined exit codes and output | Deterministic JSON | VR.CommandLine::test_json_is_deterministic_and_sorted; VR.TimelineRules::test_deterministic |
| EP-64 | Import and analysis refuse recordings with timeline errors | Import rejects a clock jump | IMP::test_import_rejects_a_clock_jump, ::test_import_rejects_a_clock_set_back, ::test_two_good_and_one_bad_writes_two_and_rejects_one |
| EP-64 | Import and analysis refuse recordings with timeline errors | Import accepts with a note | IMP::test_import_accepts_with_a_note, ::test_clean_file_has_no_note |
| EP-64 | Import and analysis refuse recordings with timeline errors | Analysis stops before Swift | AW::test_analysis_stops_before_swift_on_a_timeline_error; EFD::test_a_time_jump_is_listed_like_an_anonymity_violation |
| EP-64 | Import and analysis refuse recordings with timeline errors | Report shows the warnings | AW::test_report_shows_the_warnings, ::test_clean_recording_report_has_no_quality_section; EFD::test_a_measurement_gap_is_noted_per_recording |
| EP-64 | Import and analysis refuse recordings with timeline errors | Field day with a missing folder | EFD::test_missing_folder_is_reported_before_swift_is_looked_for, ::test_file_instead_of_folder_is_reported_before_swift_is_looked_for |
| EP-64 | Committed and generated recordings pass the validator | Generators stay valid | VR.Conformance::test_rehearsal_recordings, ::test_synthetic_walk_generator, ::test_committed_navigation_fixtures (expected warning-code set is `EXPECTED = {}` in the test) |
| EP-64 | Committed and generated recordings pass the validator | A fixture with a clock jump is added | VR.Conformance::test_fixture_with_clock_jump_would_fail (checks the rule on a synthetic two-hour jump; the subTest message carries the file name) |

## EP-65 add-recording-anonymisation-tool

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-65 | Default anonymisation output does not change | Golden synthetic recording | scripts/field/test_anonymize_options.py::DefaultUnchangedTests::test_golden_synthetic_recordings_without_options, ::test_default_output_equals_the_pre_ep65_function |
| EP-65 | Default anonymisation output does not change | Import keeps working | scripts/field/test_anonymize_options.py::DefaultUnchangedTests::test_import_unchanged_and_no_manifest |
| EP-65 | Provenance survives anonymisation | Simulated stays simulated | scripts/field/test_anonymize_recording.py::AnonymizeLinesTests::test_v3_sessions_keep_origin_and_source_unchanged; scripts/field/test_anonymize_options.py::V3SampleTests::test_origin_source_and_checker_survive_all_options |
| EP-65 | Provenance survives anonymisation | Old recording stays unknown | scripts/field/test_anonymize_options.py::ProvenanceTests::test_old_recording_stays_unknown_and_is_not_upgraded |
| EP-65 | Provenance survives anonymisation | Guard rejects a damaging step | scripts/field/test_anonymize_options.py::FailureTests::test_guard_rejection_writes_nothing_and_exits_one |
| EP-65 | Visit time can be removed from a recording | Epoch times become relative | scripts/field/test_anonymize_options.py::TimeTests::test_epoch_times_become_relative_with_the_same_spacing, ::test_second_run_changes_nothing; scripts/field/test_anonymise_steps.py::ShiftTimeTests::test_minimum_becomes_zero_and_spacing_is_kept |
| EP-65 | Visit time can be removed from a recording | Analysis result is unchanged | scripts/field/test_anonymize_options.py::TimeTests::test_analysis_result_is_unchanged_by_the_shift, ::test_output_passes_checker_and_timeline_validator |
| EP-65 | Foreign beacon identities can be hidden | Pseudonymised scan identities | scripts/field/test_anonymize_options.py::ScanTests::test_pseudonymise_hides_original_pairs_and_keeps_structure, ::test_layout_beacon_ids_stay, ::test_same_seed_same_output_different_seed_differs |
| EP-65 | Foreign beacon identities can be hidden | Dropped scan lines | scripts/field/test_anonymize_options.py::ScanTests::test_drop_removes_all_scan_lines; scripts/field/test_anonymise_steps.py::ScanIdTests::test_drop_scan_lines |
| EP-65 | Foreign beacon identities can be hidden | Seed without pseudonymisation | scripts/field/test_anonymize_options.py::ScanTests::test_seed_without_pseudonymise_is_a_usage_error |
| EP-65 | Session detail can be reduced for measured recordings | Hardware model and OS reduced | scripts/field/test_anonymize_options.py::SessionTests::test_hardware_model_and_os_are_reduced; V3SampleTests::test_measured_receiver_equals_coarse_device_model |
| EP-65 | Session detail can be reduced for measured recordings | Simulated session untouched | scripts/field/test_anonymize_options.py::SessionTests::test_simulated_session_is_untouched; V3SampleTests::test_simulated_and_external_sessions_identical_with_coarsen_only |
| EP-65 | Denied keys can be removed, never hashed | Device name field | scripts/field/test_anonymize_options.py::DeniedKeyTests::test_without_option_the_key_is_rejected_and_named |
| EP-65 | Denied keys can be removed, never hashed | Device name removed on request | scripts/field/test_anonymize_options.py::DeniedKeyTests::test_with_option_the_key_is_removed_not_hashed |
| EP-65 | Every anonymised file gets a manifest without identifying data | Manifest content | scripts/field/test_anonymize_options.py::ManifestTests::test_content_and_no_removed_value, ::test_selected_step_with_nothing_to_do_has_count_zero_and_unselected_is_absent |
| EP-65 | Every anonymised file gets a manifest without identifying data | Existing manifest | scripts/field/test_anonymize_options.py::ManifestTests::test_existing_manifest_exits_two_and_changes_nothing |
| EP-65 | Every anonymised file gets a manifest without identifying data | Manifest write fails | scripts/field/test_anonymize_options.py::ManifestTests::test_manifest_write_failure_removes_the_output |
| EP-65 | Failure leaves no partial result | Remaining violation | scripts/field/test_anonymize_options.py::FailureTests::test_remaining_violation_writes_nothing; scripts/field/test_anonymize_recording.py::CommandLineTests::test_does_not_write_when_check_still_fails |

## EP-67 add-contract-compatibility-check

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-67 | The breaking-change check can be run locally and in CI with one command | Author runs the check before pushing | scripts/contract/check-breaking.test.mjs "oasdiff stub exit 0 gives 0, stub exit 1 gives 2", "the oasdiff arguments are breaking, base, head, --fail-on ERR and a ledger copy without comments"; real oasdiff run: Lokal 4.3 |
| EP-67 | The breaking-change check can be run locally and in CI with one command | Static rules without Docker | scripts/contract/check-breaking.test.mjs "static-only with clean fixtures exits 0", "static error <rule> exits 1 and prints the rule id" |
| EP-67 | The check never succeeds when oasdiff did not run | Docker missing | scripts/contract/check-breaking.test.mjs "a missing oasdiff executable gives 3 and says oasdiff did not run" |
| EP-67 | The check never succeeds when oasdiff did not run | oasdiff reports a breaking change | scripts/contract/check-breaking.test.mjs "oasdiff stub exit 0 gives 0, stub exit 1 gives 2", "a static error wins over a passing oasdiff stub" (stub, real oasdiff: Lokal 4.3) |
| EP-67 | Accepted breaking changes are attributed and existing blocks are closed | Entry without a marker | scripts/contract/compat-rules.test.mjs "R2: an entry above the first marker is an error naming the line" |
| EP-67 | Accepted breaking changes are attributed and existing blocks are closed | Entry appended to an old block | scripts/contract/compat-rules.test.mjs "R3: an entry appended to a block that exists at the base is an error asking for a new marker" |
| EP-67 | Accepted breaking changes are attributed and existing blocks are closed | New block with a new entry | scripts/contract/compat-rules.test.mjs "R3: a new block with a new entry is accepted" |
| EP-67 | Accepted breaking changes are attributed and existing blocks are closed | Impossible date | scripts/contract/compat-rules.test.mjs "R2: the impossible date 2026-02-30 is an error" |
| EP-67 | Operations are removed only after they were deprecated | Removing a live operation | scripts/contract/compat-rules.test.mjs "R4: removing a live operation is an error that names it, whatever the ledger says" |
| EP-67 | Operations are removed only after they were deprecated | Removing a deprecated operation | scripts/contract/compat-rules.test.mjs "R4: removing a deprecated operation is not an error" |
| EP-67 | Versions are expressed by path prefix without documenting the v1 alias | Alias path written out | scripts/contract/compat-rules.test.mjs "R5: /api/v1/stores is an error that says v1 is documented without prefix" |
| EP-67 | Versions are expressed by path prefix without documenting the v1 alias | Explicit second version | scripts/contract/compat-rules.test.mjs "R5: /api/v2/stores is accepted" |
| EP-67 | The contract revision does not go backwards and follows changes | Version lowered | scripts/contract/compat-rules.test.mjs "R6: a lowered version is an error" |
| EP-67 | The contract revision does not go backwards and follows changes | Changed contract, same version | scripts/contract/compat-rules.test.mjs "R6: changed contract with the same version is a warning, an error with strict" |
| EP-67 | The contract revision does not go backwards and follows changes | Changed contract, same version, strict | scripts/contract/compat-rules.test.mjs "R6: changed contract with the same version is a warning, an error with strict"; scripts/contract/check-breaking.test.mjs "R6 warning does not change the exit code, --strict-version does" |
| EP-67 | The contract revision does not go backwards and follows changes | Comment-only edit | scripts/contract/compat-rules.test.mjs "R6: a comment-only edit reports nothing, even strict" |

## EP-68 add-backend-property-tests

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-68 | Backend property tests use one pinned library | Library is test scoped and pinned | scripts/ci/test_scenario_gaps.py::JqwikIsTestScopedAndPinned::test_dependency_scope_and_version |
| EP-68 | Backend property tests use one pinned library | Property classes run with the normal test goal | **fehlt** (surefire discovery of `*PropertyTest`; only exercised by running the build) |
| EP-68 | Layout validation has property tests | Arbitrary JSON never causes an unexpected exception | service/LayoutDocumentValidatorPropertyTest::arbitraryJsonOnlyEverFailsWithBadRequest, ::layoutShapedJsonOnlyEverFailsWithBadRequest, ::mostlyValidLayoutOnlyEverFailsWithBadRequest |
| EP-68 | Layout validation has property tests | Valid layout is accepted unchanged | service/LayoutDocumentValidatorPropertyTest::validLayoutIsAcceptedAndNotModified |
| EP-68 | Layout validation has property tests | Single mutation is rejected | service/LayoutDocumentValidatorPropertyTest::singleMutationIsRejected |
| EP-68 | Layout validation has property tests | Element order does not change the outcome | service/LayoutDocumentValidatorPropertyTest::elementOrderDoesNotChangeTheOutcome, ::elementOrderDoesNotChangeTheOutcomeOfMostlyValidDocuments |
| EP-68 | Reachability analysis has property tests | Findings agree with an independent flood fill | admin/readiness/LayoutReachabilityAnalyzerPropertyTest::unreachableShelvesEqualIndependentFloodFill |
| EP-68 | Reachability analysis has property tests | Failure shrinks to a small layout | **fehlt** (jqwik library behaviour: shrinking and seed in the report; no test provokes a failure) |
| EP-68 | Reachability analysis has property tests | Empty floor has no blocking finding | admin/readiness/LayoutReachabilityAnalyzerPropertyTest::emptyFloorHasNoBlockingFinding |
| EP-68 | Reachability analysis has property tests | Analysis failure is contained | admin/readiness/LayoutReachabilityAnalyzerPropertyTest::arbitraryJsonNeverThrows, ::layoutWithInjectedGarbageNeverThrows |
| EP-68 | Import parsing has property tests | Arbitrary text is parsed in bounded time | service/PdfImportServicePropertyTest::arbitraryTextParsesQuicklyWithoutDuplicateLayoutCodes, ::arbitraryUnicodeTextNeverThrows |
| EP-68 | Import parsing has property tests | Rendered items round trip | service/PdfImportServicePropertyTest::renderedItemsParseBackInOrder, ::renderedItemsWithWindowsLineEndingsParseBack, ::exportedProductsAreImportedWithTheSameLayoutCodes |
| EP-68 | Import parsing has property tests | Noise lines are ignored | service/PdfImportServicePropertyTest::linesWithoutDigitsDoNotChangeTheResult |
| EP-68 | Import parsing has property tests | Random bytes end in a known outcome | service/PdfImportServicePropertyTest::randomBytesEndInAListOrAKnownException, ::validPdfWithCutOffTailEndsInAListOrAKnownException, ::validPdfWithOneCorruptedByteEndsInAListOrAKnownException |
| EP-68 | Property failures are reproducible and become example tests | Replay of a failed property | **fehlt** (jqwik seed replay is library behaviour; `jqwik.database` in src/test/resources/junit-platform.properties, no test) |
| EP-68 | Property failures are reproducible and become example tests | Database file stays out of the repository | scripts/ci/test_scenario_gaps.py::JqwikIsTestScopedAndPinned::test_database_file_stays_out_of_the_repository (`git check-ignore` on the configured jqwik.database path, no tracked jqwik-database file) |

## EP-71 add-local-dev-stack

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-71 | One command starts the local dependencies | Clean machine | Lokal 5.1 (stack.sh up needs Docker); script parts: scripts/dev/test_stack_files.py::StackScript::test_init_generates_env, ::test_status_exit_code_follows_services |
| EP-71 | One command starts the local dependencies | Service does not become ready | scripts/dev/test_stack_files.py::StackScript::test_up_timeout_names_service_and_log_command |
| EP-71 | One command starts the local dependencies | Base compose file still works alone | partial: scripts/dev/test_stack_files.py::ComposeOverride::test_compose_config_valid (override file); the unchanged base docker-compose.yml is not asserted |
| EP-71 | No secret is stored in the repository | Init does not overwrite | scripts/dev/test_stack_files.py::StackScript::test_init_keeps_existing_env |
| EP-71 | No secret is stored in the repository | Init output is value-free | scripts/dev/test_stack_files.py::StackScript::test_init_generates_env |
| EP-71 | No secret is stored in the repository | A literal secret is caught | scripts/dev/test_stack_files.py::SecretFreeFiles::test_scan_catches_a_literal, ::test_no_literal_secret_values |
| EP-71 | Published ports are bound to the loopback interface | Override ports | scripts/dev/test_stack_files.py::ComposeOverride::test_ports_bound_to_loopback |
| EP-71 | Backend and seed use the stack without manual variable mapping | Backend not running | scripts/dev/test_stack_files.py::StackScript::test_seed_without_backend_exits_1_and_skips_seed_script |
| EP-71 | Backend and seed use the stack without manual variable mapping | Seed twice | Lokal 5.1 (needs the running stack and backend) |
| EP-71 | Stopping keeps data and reset is explicit | Reset needs confirmation | scripts/dev/test_stack_files.py::StackScript::test_reset_needs_confirmation, ::test_reset_yes_and_down_scope_to_project |
| EP-71 | Stopping keeps data and reset is explicit | Down keeps the database | Lokal 5.1 (needs Docker); script side: scripts/dev/test_stack_files.py::StackScript::test_reset_yes_and_down_scope_to_project |
| EP-71 | Stopping keeps data and reset is explicit | Unknown command | scripts/dev/test_stack_files.py::StackScript::test_usage_exit_code |
| EP-71 | The local stack is documented once | Paths in the document exist | scripts/dev/test_stack_files.py::Documentation::test_doc_paths_exist |
| EP-71 | The local stack is documented once | No password in the document | scripts/dev/test_stack_files.py::Documentation::test_doc_has_no_env_values |

## EP-86 add-backend-integration-tests-with-postgres-in-ci

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-86 | Backend integration tests run in the verify phase | Verify runs the PostgreSQL integration tests | CI-Schritt: `mvn -B verify` in ci.yaml followed by scripts/ci/check_failsafe_reports.py (reports of UnderlayPostgresIT and RetentionAnonymisationPostgresIT must exist); failsafe `**/*IT.java` in pom.xml; no unit test |
| EP-86 | Backend integration tests run in the verify phase | A failing integration test fails the build | CI-Schritt: failsafe `verify` goal in pom.xml; no test |
| EP-86 | Backend integration tests run in the verify phase | Test phase does not run integration tests | scripts/ci/test_scenario_gaps.py::BackendTestPhaseSkipsIntegrationTests (pom.xml: surefire has no *IT include, failsafe owns `**/*IT.java` in integration-test/verify; the `target/failsafe-reports` absence follows from that configuration, `mvn test` itself is not run) |
| EP-86 | Backend integration tests run in the verify phase | The full-run test stays manual | backend pom.xml failsafe `<exclude>**/StoreOnboardingFullRunIT.java</exclude>`; scripts/ci/test_check_failsafe_reports.py::test_manual_absent_allowed (checker side); the `run_full_local.sh` path is not tested |
| EP-86 | PostgreSQL integration tests skip locally and fail in CI when the database is missing | Database reachable | at/htl/testsupport/PostgresAvailabilityConditionTest::reachableEnablesWithAnyCiValue |
| EP-86 | PostgreSQL integration tests skip locally and fail in CI when the database is missing | Database unreachable on a developer machine | at/htl/testsupport/PostgresAvailabilityConditionTest::unreachableWithoutCiIsSkippedWithGermanReason, ::unreachableWithCiFalseIsStillSkipped |
| EP-86 | PostgreSQL integration tests skip locally and fail in CI when the database is missing | Database unreachable in CI | at/htl/testsupport/PostgresAvailabilityConditionTest::unreachableInCiFails |
| EP-86 | PostgreSQL integration tests skip locally and fail in CI when the database is missing | Defaults for host and port | at/htl/testsupport/PostgresAvailabilityConditionTest::defaultsAreLocalhostAndPort5432, ::explicitHostAndPortAreProbed |
| EP-86 | CI proves that the integration tests ran | All integration tests ran | scripts/ci/test_check_failsafe_reports.py::test_all_ran, ::test_cli_exit_code |
| EP-86 | CI proves that the integration tests ran | Report directory missing | scripts/ci/test_check_failsafe_reports.py::test_report_directory_missing |
| EP-86 | CI proves that the integration tests ran | Integration test without report | scripts/ci/test_check_failsafe_reports.py::test_it_without_report, ::test_missing_tests_attribute, ::test_missing_skipped_attribute |
| EP-86 | CI proves that the integration tests ran | Skipped integration test | scripts/ci/test_check_failsafe_reports.py::test_skipped |
| EP-86 | CI proves that the integration tests ran | Zero tests | scripts/ci/test_check_failsafe_reports.py::test_zero_tests |
| EP-86 | CI proves that the integration tests ran | Manual class is allowed to be absent | scripts/ci/test_check_failsafe_reports.py::test_manual_absent_allowed |
| EP-86 | CI proves that the integration tests ran | Stale manual name | scripts/ci/test_check_failsafe_reports.py::test_stale_manual_name |

## EP-97 accept-readiness-enum-additions-in-contract-ledger

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-97 | Accepted enum growth is recorded as a new attributed ledger block | Seven readiness codes accepted against main | Lokal 2.1 / 3.3 (needs Docker and oasdiff; entries written in api/openapi/oasdiff-accepted-breaking.txt, task 3.1 ticked) |
| EP-97 | Accepted enum growth is recorded as a new attributed ledger block | Block is new against the integration branch | Lokal 3.3 (`npm run contract:breaking:static -- --base-ref origin/eng/integration` on the real ledger is an open task); rule R3 itself: scripts/contract/compat-rules.test.mjs "R3: a new block with a new entry is accepted" |
| EP-97 | Accepted enum growth is recorded as a new attributed ledger block | Entry text matches oasdiff | Lokal 2.1 (compare printed lines with the ledger, needs oasdiff) |
| EP-97 | Accepted enum growth is recorded as a new attributed ledger block | Missing entry is still reported | Lokal 3.3 (remove one entry, run with Docker) |
| EP-97 | The check can print the ledger lines for findings that are not accepted yet | Findings become ledger lines | scripts/contract/check-breaking.test.mjs "suggest-ledger prints sorted unique level-3 lines under a marker template and exits 2", "suggestLedger is pure: level 3 only, unique, code-unit order" |
| EP-97 | The check can print the ledger lines for findings that are not accepted yet | Nothing to accept | scripts/contract/check-breaking.test.mjs "suggest-ledger with an empty findings array prints no ledger line and exits 0" |
| EP-97 | The check can print the ledger lines for findings that are not accepted yet | Duplicate findings are listed once | scripts/contract/check-breaking.test.mjs "suggest-ledger lists a duplicate finding once" |
| EP-97 | The check can print the ledger lines for findings that are not accepted yet | oasdiff did not run | scripts/contract/check-breaking.test.mjs "suggest-ledger with a missing oasdiff executable exits 3 and says oasdiff did not run" |
| EP-97 | The check can print the ledger lines for findings that are not accepted yet | Not JSON | scripts/contract/check-breaking.test.mjs "suggest-ledger with plain text output exits 3 and says the output was not JSON" |
| EP-97 | The check can print the ledger lines for findings that are not accepted yet | Incompatible options | scripts/contract/check-breaking.test.mjs "suggest-ledger together with --static-only is a usage error (3)" |
| EP-97 | Growth of the shared error code enum is accepted through the ledger | One new error code | Lokal 2.2 (scratch proof with oasdiff and Docker) |
| EP-97 | Growth of the shared error code enum is accepted through the ledger | Header documents the procedure | scripts/ci/test_scenario_gaps.py::LedgerHeaderDocumentsProcedure (header names `npm run contract:breaking:suggest` and "NEW marker per acceptance") |
