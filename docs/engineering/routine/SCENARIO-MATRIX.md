# Scenario matrix of merged changes

Owner rule: `docs/engineering/CLOUD-ROUTINE.md` section 3e. One row per `#### Scenario:` of every change with backlog status `merged` or `merged-open-human-tasks`. A `fehlt` row becomes a test task for the lane's next writer. Maintained by the scenario-matrix support agent; the course check samples this file.

Legend: `fehlt` = no test asserts the THEN. Tagged = an open `(Lokal/Geraet/Mensch)` task or another change owns the scenario (task number named). `partial` = a test exists but does not assert the whole THEN. `CI-Schritt` = a workflow step checks it, no test.

Test paths are relative to `backend/indooro_server/src/test/java/at/htl/` for Java names without a path, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/` for Swift names without a path; the audit sections abbreviate classes as explained in their header line (source audits under `docs/engineering/review/`).

## Summary

| Change | Scenarios | Covered | Tagged | fehlt | partial |
|---|---|---|---|---|---|
| EP-01 port-navigation-core-to-linux | 22 | 18 | 4 | 0 | 0 |
| EP-02 define-spatial-store-model | 39 | 37 | 1 | 0 | 1 |
| EP-03 extend-recording-format-provenance | 32 | 32 | 0 | 0 | 0 |
| EP-04 fix-positioning-pipeline-defects | 30 | 27 | 0 | 0 | 3 |
| EP-05 add-positioning-strategy-interface | 27 | 25 | 2 | 0 | 0 |
| EP-08 add-simulation-lab-core | 30 | 30 | 0 | 0 | 0 |
| EP-09 add-positioning-benchmark-harness | 34 | 34 | 0 | 0 | 0 |
| EP-10 import-external-ble-datasets | 23 | 23 | 0 | 0 | 0 |
| EP-11 extend-positioning-lab-for-benchmarks | 24 | 24 | 0 | 0 | 0 |
| EP-12 add-layout-reachability-validation | 24 | 21 | 3 | 0 | 0 |
| EP-13 add-floorplan-vector-import | 22 | 21 | 1 | 0 | 0 |
| EP-15 add-catalog-import-sessions | 27 | 27 | 0 | 0 | 0 |
| EP-17 evaluate-beacon-plans-by-simulation | 26 | 26 | 0 | 0 | 0 |
| EP-19 add-layout-underlay-calibration | 8 | 8 | 0 | 0 | 0 |
| EP-20 add-layout-save-concurrency-and-history | 12 | 12 | 0 | 0 | 0 |
| EP-21 add-catalog-stable-product-key | 20 | 20 | 0 | 0 | 0 |
| EP-22 add-belegplan-pdf-catalog-import | 25 | 25 | 0 | 0 | 0 |
| EP-23 add-editor-bulk-editing-and-templates | 25 | 25 | 0 | 0 | 0 |
| EP-24 add-editor-route-preview | 14 | 14 | 0 | 0 | 0 |
| EP-25 unify-ble-channel-model | 18 | 18 | 0 | 0 | 0 |
| EP-26 add-simulation-sensitivity-studies | 26 | 26 | 0 | 0 | 0 |
| EP-27 add-motion-simulation-for-pdr | 23 | 23 | 0 | 0 | 0 |
| EP-28 extend-ci-test-coverage | 15 | 14 | 1 | 0 | 0 |
| EP-29 add-positioning-lab-headless-cli | 22 | 22 | 0 | 0 | 0 |
| EP-30 fix-engineering-doc-drift | 12 | 12 | 0 | 0 | 0 |
| EP-35 add-device-rssi-offset-calibration | 28 | 28 | 0 | 0 | 0 |
| EP-38 optimize-shopping-route-order | 25 | 25 | 0 | 0 | 0 |
| EP-40 add-guidance-instructions-model | 38 | 32 | 4 | 0 | 2 |
| EP-41 add-offline-store-package | 28 | 26 | 2 | 0 | 0 |
| EP-42 improve-product-search-relevance | 16 | 15 | 0 | 0 | 1 |
| EP-44 add-product-availability-and-relocation | 39 | 39 | 0 | 0 | 0 |
| EP-45 add-offers-and-promotion-placements | 33 | 33 | 0 | 0 | 0 |
| EP-47 add-privacy-and-retention-controls | 20 | 20 | 0 | 0 | 0 |
| EP-49 add-store-staff-roles | 19 | 18 | 0 | 0 | 1 |
| EP-50 unify-api-error-model | 19 | 19 | 0 | 0 | 0 |
| EP-51 add-backend-observability | 28 | 28 | 0 | 0 | 0 |
| EP-52 add-layout-publish-workflow | 14 | 14 | 0 | 0 | 0 |
| EP-53 add-beacon-plan-review-ui | 19 | 19 | 0 | 0 | 0 |
| EP-54 add-editor-undo-redo-and-autosave | 12 | 12 | 0 | 0 | 0 |
| EP-56 add-admin-ui-e2e-suite | 10 | 4 | 6 | 0 | 0 |
| EP-58 add-synthetic-store-generator | 21 | 21 | 0 | 0 | 0 |
| EP-59 add-crowd-and-body-shadowing-simulation | 19 | 19 | 0 | 0 | 0 |
| EP-60 add-beacon-placement-optimizer | 26 | 26 | 0 | 0 | 0 |
| EP-62 add-benchmark-report-generator | 19 | 19 | 0 | 0 | 0 |
| EP-63 compare-positioning-technologies-study | 16 | 15 | 0 | 0 | 1 |
| EP-64 harden-field-scripts | 22 | 22 | 0 | 0 | 0 |
| EP-65 add-recording-anonymisation-tool | 18 | 18 | 0 | 0 | 0 |
| EP-67 add-contract-compatibility-check | 16 | 16 | 0 | 0 | 0 |
| EP-68 add-backend-property-tests | 16 | 16 | 0 | 0 | 0 |
| EP-69 add-swift-core-property-and-fuzz-tests | 20 | 18 | 0 | 0 | 2 |
| EP-70 add-routing-and-search-performance-benchmarks | 28 | 27 | 0 | 0 | 1 |
| EP-71 add-local-dev-stack | 14 | 11 | 3 | 0 | 0 |
| EP-72 add-demo-store-seed | 9 | 9 | 0 | 0 | 0 |
| EP-73 add-store-entrance-detection | 12 | 9 | 1 | 0 | 2 |
| EP-74 add-ios-offline-store-package-client | 28 | 21 | 3 | 0 | 4 |
| EP-78 add-ios-guidance-banner-ui | 25 | 16 | 9 | 0 | 0 |
| EP-79 add-shopper-list-refresh-by-ids | 23 | 20 | 3 | 0 | 0 |
| EP-80 add-ios-offer-stop-in-route | 23 | 16 | 3 | 0 | 4 |
| EP-83 wire-generated-store-families-into-benchmark-corpus | 16 | 16 | 0 | 0 | 0 |
| EP-86 add-backend-integration-tests-with-postgres-in-ci | 15 | 15 | 0 | 0 | 0 |
| EP-92 make-backend-tests-port-safe | 16 | 13 | 3 | 0 | 0 |
| EP-94 add-generator-validator-parity-check | 22 | 21 | 0 | 0 | 1 |
| EP-95 fix-ops-script-test-discovery | 5 | 5 | 0 | 0 | 0 |
| EP-96 improve-search-compound-query-matching | 6 | 6 | 0 | 0 | 0 |
| EP-97 accept-readiness-enum-additions-in-contract-ledger | 12 | 7 | 5 | 0 | 0 |
| EP-98 fix-remaining-doc-path-drift | 5 | 4 | 0 | 0 | 1 |
| EP-99 fix-pdf-export-long-product-ids | 8 | 8 | 0 | 0 | 0 |
| EP-100 split-admin-ui-bundle-by-route | 9 | 9 | 0 | 0 | 0 |
| EP-101 evaluate-continuous-truth-in-positioning-lab | 16 | 16 | 0 | 0 | 0 |
| EP-102 add-swift-spatial-conformance-runner | 13 | 13 | 0 | 0 | 0 |
| EP-103 stabilize-beacon-lab-tests-under-load | 6 | 5 | 0 | 0 | 1 |
| EP-104 fix-layout-decoding-number-overflow | 16 | 16 | 0 | 0 | 0 |
| EP-105 fix-recording-marker-combining-scalars | 4 | 4 | 0 | 0 | 0 |
| EP-106 ignore-layout-elements-without-coordinates | 7 | 7 | 0 | 0 | 0 |
| EP-108 bound-pdf-parsing-time-and-memory | 17 | 17 | 0 | 0 | 0 |
| EP-109 ignore-non-positive-element-sizes-in-ios-graph | 5 | 5 | 0 | 0 | 0 |
| EP-110 complete-compound-word-list-for-common-products | 9 | 9 | 0 | 0 | 0 |
| EP-111 split-editor-shared-contracts-chunk | 10 | 8 | 0 | 0 | 2 |
| EP-112 lazy-load-store-only-editor-panels | 10 | 9 | 0 | 0 | 1 |
| EP-113 bound-code-built-element-geometry-in-ios-graph | 8 | 8 | 0 | 0 | 0 |
| EP-115 extract-search-quality-availability-decision | 5 | 4 | 0 | 0 | 1 |
| EP-120 fix-no-truth-warning-for-continuous-only-recordings | 11 | 11 | 0 | 0 | 0 |
| EP-107 record-replay-binary-provenance | 13 | 11 | 0 | 0 | 2 |
| EP-85 add-read-only-editor-mode-for-viewers | 10 | 10 | 0 | 0 | 0 |
| EP-90 add-layout-version-retention | 19 | 18 | 0 | 0 | 1 |
| EP-127 drop-unassertable-process-scenarios-from-specs | 1 | 1 | 0 | 0 | 0 |
| EP-118 extend-pdf-decoded-size-guard-to-patterns-and-type3 | 8 | 8 | 0 | 0 | 0 |
| EP-87 add-lab-aisle-correctness-metric | 14 | 14 | 0 | 0 | 0 |
| EP-123 return-problem-envelope-for-admin-bulk-and-index-errors | 6 | 6 | 0 | 0 | 0 |
| EP-126 make-runaway-pdf-parse-threads-visible | 5 | 5 | 0 | 0 | 0 |
| EP-131 make-aisle-label-at-total-for-non-finite-input | 3 | 3 | 0 | 0 | 0 |
| EP-119 consolidate-backend-test-service-reachability-probes | 8 | 5 | 0 | 0 | 3 |
| EP-121 stabilize-ios-store-card-opening-in-ui-tests | 7 | 4 | 0 | 1 | 2 |
| EP-125 prove-jqwik-shrinking-and-seed-replay | 4 | 3 | 0 | 0 | 1 |
| EP-84 add-ci-gates-for-simulated-outputs | 18 | 18 | 0 | 0 | 0 |
| EP-152 hide-unavailable-products-in-offline-store-package | 5 | 5 | 0 | 0 | 0 |
| EP-137 label-lab-aisle-figure-in-csv-export | 4 | 4 | 0 | 0 | 0 |
| EP-128 return-problem-envelope-for-availability-bulk-errors | 4 | 4 | 0 | 0 | 0 |
| EP-163 reject-non-finite-figures-in-positioning-verdict | 6 | 6 | 0 | 0 | 0 |
| EP-164 keep-items-before-first-header-in-legacy-pdf-to-json | 4 | 4 | 0 | 0 | 0 |
| EP-117 make-by-ids-endpoint-init-non-trapping | 4 | 4 | 0 | 0 | 0 |
| EP-165 keep-all-run-origins-in-lab-export-and-reimport | 11 | 11 | 0 | 0 | 0 |

| **Total** | 1688 | 1595 | 54 | 1 | 38 |

Scenarios removed from the specs by `drop-unassertable-process-scenarios-from-specs` (EP-127): 11 rows, listed in `scripts/docs/scenario-matrix-check.json`; the check `scripts/docs/check-scenario-matrix.mjs` keeps them out and allows `fehlt` only for the six rows listed there.

Not yet recorded: none (all backlog changes with status `merged` or `merged-open-human-tasks` listed in the summary have a section; the 17 changes EP-45, EP-49, EP-53, EP-54, EP-74, EP-78, EP-79, EP-80, EP-98, EP-104, EP-105, EP-106, EP-108, EP-109, EP-110, EP-111 and EP-113 were added by the scenario-matrix run of 2026-12-07)

## EP-01 port-navigation-core-to-linux

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-01 | App logic is covered by an XCTest target and CI | Decoding regression | swift/.../IndooroNetworkingTests/GeneratedContractDecodingTests (decodes `MobileLayoutResponse` from fixtures, fails on a renamed field); run by ios.yaml macOS job |
| EP-01 | App logic is covered by an XCTest target and CI | Windows contributor | CI-Schritt: `.github/workflows/ios.yaml` macOS job runs `swift test` (workflow, no test) |
| EP-01 | App logic is covered by an XCTest target and CI | Navigation logic change without a Mac | CI-Schritt: `.github/workflows/swift-linux.yaml` (path filter `Packages/IndooroKit/**`, job `swift-core-linux`) plus ios.yaml; workflow, no test |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Linux build of the portable set | CI-Schritt: swift-linux.yaml "Build including tests"; manifest `Package.swift` `coreOnly` target list (no test asserts `swift package describe`) |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Replay parser and core on Linux | IndooroNavigationTests/NavigationReplayTests::testRecordLinesRoundTripThroughJSONLines, ::testWrongAisleCausesExactlyOneReroute (run in swift-linux.yaml) |
| EP-01 | Portable navigation targets build without Apple-only frameworks | Forbidden import reintroduced | scripts/ci/test_scenario_gaps.py::SwiftPortableTargetsHaveNoAppleOnlyImports::test_no_portable_source_imports_an_apple_only_module (scans the sources and tests of every portable target of `Package.swift`; an unguarded `import CoreGraphics` or any non-allow-listed module fails and names file and line), ::test_unguarded_core_graphics_import_is_reported (failing fixture); the Linux build itself stays the CI-Schritt swift-linux.yaml |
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

## EP-04 fix-positioning-pipeline-defects

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-04 | Blue Dot requires enough fresh beacon data | Three usable beacons are visible | IndooroPositioningTests/PositioningEngineTests::testTrackingAfterWarmupIsTrustedAndNearTruth (4 beacons: status tracking, trusted, within 1 m of truth, confidence >= low threshold) |
| EP-04 | Blue Dot requires enough fresh beacon data | Fewer than three usable beacons are visible | IndooroPositioningTests/PositioningEngineTests::testTooFewBeaconsGivesNoTrustedPosition (one visible beacon: not trusted, not tracking; macOS-only target, not run on Linux); IndooroNavigationTests/LayoutAndGraphTests::testSolverNeedsThreeUsableBeacons (one and two usable beacons, or a third beacon out of range or without quality, give no solution; three give one) |
| EP-04 | Layout beacons are matched by identity with numeric fallback | Layout lacks major and minor | IndooroPositioningTests/BeaconIdentityMatchingTests::testFallbackInsideTheSameUUIDWhenLayoutLacksMajorAndMinor (`.fallback("Beacon 3")`) |
| EP-04 | Layout beacons are matched by identity with numeric fallback | Foreign UUID with colliding minor | IndooroPositioningTests/BeaconIdentityMatchingTests::testForeignUUIDWithCollidingMinorIsUnmatched; IndooroPositioningTests/PositioningEngineTests::testUnmatchedIBeaconIsCountedAndStoresNoMeasurement (no measurement stored, identity counted in the unmatched list) |
| EP-04 | Layout beacons are matched by identity with numeric fallback | Layout beacon without UUID | IndooroPositioningTests/BeaconIdentityMatchingTests::testLayoutBeaconWithoutUUIDIsNeverAFallbackCandidate |
| EP-04 | Layout beacons are matched by identity with numeric fallback | Foreign beacon advertises a layout name | IndooroPositioningTests/PositioningEngineTests::testNamePathIsClosedForFramesWithUnmatchedIBeaconIdentity (also positive control without identity) |
| EP-04 | Routes recalculate when the user leaves the path | User deviates from route | IndooroNavigationTests/NavigationSessionTests::testWrongAisleForTwoAndAHalfSecondsCausesExactlyOneRerouteToSameStop; IndooroNavigationTests/NavigationReplayTests::testWrongAisleCausesExactlyOneReroute |
| EP-04 | Routes recalculate when the user leaves the path | User briefly jitters off route | IndooroNavigationTests/NavigationSessionTests::testShortDetourOfTwoSecondsCausesNoReroute (route build count unchanged, `offRouteSince` nil) |
| EP-04 | Routes recalculate when the user leaves the path | Android support is requested | partial (process): rule for future change proposals, no code and no test; checked in review only |
| EP-04 | Positioning quality targets are explicit | Position estimate is stable enough | partial: IndooroNavigationTests/NavigationReplayTests::testStationaryBetweenTwoEquidistantStopsNeverReroutesOrSwitchesStop replays 60 s standing and asserts reroutes, jumps, low-confidence toggles and p95 lag < 3 m; no stationary-jitter metric is compared with a committed baseline value |
| EP-04 | Positioning quality targets are explicit | Position quality is insufficient | IndooroPositioningTests/PositioningEngineTests::testLowConfidenceIsPublishedButNotTrusted; IndooroNavigationTests/NavigationSessionTests::testLowConfidenceForTenSecondsAtSixMetersCausesNoReroute |
| EP-04 | Positioning pipeline parameters have documented defaults | A tuning value is changed | IndooroNavigationTests/BeaconMeasurementStoreTests::testDocumentedPositioningDefaultsArePinned (0.35 s, 1.2 s, 2.0 s stale, 6.0 s hold, 3 beacons, 0.35 to 11 m, 2.8, -72 dBm, 2.0 s time constant, 3 for tracking), ::testTimeConstantDefaults; a changed value fails the test and is the delta; the "one place plus delta" wording is a review rule |
| EP-04 | Positioning pipeline parameters have documented defaults | Removed tuning values are gone | **NEW** IndooroNavigationTests/RemovedTuningValuesTests "testNoRemovedTuningValueExistsInTheConfig" (walks every stored property of `StabilizedNavigationConfig` and its groups by reflection; fails on display update/smoothing, accuracy blend, jump clamp, map-matcher, prediction, reroute cooldown, reroute movement, route replacement relevance names; sanity-checks that the walk reaches current values) |
| EP-04 | RSSI samples are windowed and filtered per beacon | Five noisy samples | **NEW** IndooroNavigationTests/RSSIWindowFilterTests "testFiveNoisySamplesDropMinAndMaxAndAverageTheRest" (-70, -72, -90, -71, -55 via `RSSISampleBuffer` and `PositioningPipeline.tick`: mean -71, distance for -71 dBm, quality from the three kept samples) and "testFewerThanFiveSamplesAreNotTrimmed" |
| EP-04 | RSSI samples are windowed and filtered per beacon | Beacon disappears | IndooroNavigationTests/BeaconMeasurementStoreTests::testStaleMeasurementsExpireAndResetFilter (filter re-initialised after expiry); IndooroPositioningTests/PositioningEngineTests::testStaleBeaconsDropOutAndTrustIsLost (activeBeaconCount 0) |
| EP-04 | RSSI samples are windowed and filtered per beacon | Step response does not depend on the update rate | IndooroNavigationTests/TimeConstantFilterTests::testStepResponseIs632PercentAfterOneTau (-76.32 within 0.01), ::testRateIndependence (1 x 2.0 s versus 4 x 0.5 s) |
| EP-04 | iBeacon ranging measurements are stabilized | Accuracy jumps from 2 m to 8 m | IndooroNavigationTests/BeaconMeasurementStoreTimeConstantTests::testRangingJumpFollowsTheLogDomainTimeConstant (formula and 3.45 m within 0.01; defined in BeaconMeasurementStoreTests.swift), ::testRangingJumpHasNoStepLimitOrSecondBlend |
| EP-04 | Position without a solution ages out to an unknown state | Short dropout stays last known | IndooroNavigationTests/PositionAgeOutTests::testShortDropoutStaysLastKnownWithAge (every tick lastKnown with the live point, age <= 6.0) |
| EP-04 | Position without a solution ages out to an unknown state | Long dropout becomes unknown | IndooroNavigationTests/PositionAgeOutTests::testLongDropoutBecomesUnknownAfterHoldTime (max age <= 6.0, then unknown); IndooroPositioningTests/PositioningEngineTests::testSilenceKeepsLastKnownPointThenClearsItAfterHoldTime (displayedPoint nil). The app wiring that clears `userPosition` in BeaconManager is open: tasks 2.6, 2.7 (Lokal: macOS/Xcode) |
| EP-04 | Position without a solution ages out to an unknown state | Recovery after unknown | IndooroNavigationTests/PositionAgeOutTests::testRecoveryAfterUnknownAcceptsFirstSolutionWithoutCrawl (estimate within 1 m of the solved point on the same tick, display live, not held); ::testStaleEstimateWouldHoldWithoutTheEdgeReset (control) |
| EP-04 | Position without a solution ages out to an unknown state | Manual position during unknown | IndooroNavigationTests/NavigationSessionTests::testUnknownPositionShowsMessageAndManualPositionClearsIt (status text gone after manual calibration, stays gone). The UI banner check is task 2.7 (Lokal) |
| EP-04 | Per-beacon reference RSSI has a defined precedence | Registry value wins | IndooroNavigationTests/ReferenceRSSITests::testPrecedenceTable (row layout -59, byte -65: -59) |
| EP-04 | Per-beacon reference RSSI has a defined precedence | Byte is used when the layout has no value | IndooroNavigationTests/ReferenceRSSITests::testPrecedenceTable (nil, -59: -59), ::testReferenceRSSIConvertsToOneMeter (-59 dBm at reference -59 gives 1.0 m) |
| EP-04 | Per-beacon reference RSSI has a defined precedence | Invalid byte | IndooroNavigationTests/ReferenceRSSITests::testInvalidBytesAreIgnored (0, 127, -19, -101 give -72), ::testBufferKeepsOnlyValidMeasuredPower |
| EP-04 | iBeacon advertisements expose their measured power | Frame with measured power | IndooroPositioningTests/IBeaconMeasuredPowerTests::testFrameWithC5GivesMinus59 (major 1, minor 2, -59) |
| EP-04 | iBeacon advertisements expose their measured power | Short frame | IndooroPositioningTests/IBeaconMeasuredPowerTests::testShortFrameIsRejected (24 bytes: nil for `parse` and `identity(fromManufacturerData:)`) |
| EP-04 | Synthetic test fixtures do not share constants with the solver | Generator constants are checked | IndooroNavigationTests/SyntheticFixtureConstantsTests::testGeneratorConstantsDifferFromSolverDefaults (>= 5 dB, exponent differs, guard fires for a circular generator) |
| EP-04 | Synthetic test fixtures do not share constants with the solver | Ranging rate | IndooroNavigationTests/SyntheticFixtureConstantsTests::testRangingRateIsOncePerSecond (55 to 65 lines per beacon in 60 s, at least 4 beacons) |
| EP-04 | Route destination uses the shelf access cell | Access angle selects the aisle side | IndooroNavigationTests/AccessCellRouteTests::testAccessAngleSelectsTheSouthSide (access cell row 4, route from the north ends at y 4.5) |
| EP-04 | Route destination uses the shelf access cell | Shelf without access cell | partial: IndooroNavigationTests/AccessCellRouteTests::testShelfWithoutAccessCellIsUnreachable and IndooroNavigationTests/UnreachableShelfTests assert `access` nil, `reachable` false and `unreachableElementIDs`; that the app builds no route and lists the stop as unreachable (ShoppingListManager wiring) is open: task 8.1a |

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

## EP-11 extend-positioning-lab-for-benchmarks

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-11 | The Lab displays the complete benchmark aisle partition and calibration | A run contains failures and cross-aisle estimates | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "shows all four aisle shares together and the calibration counts" (sample result has nonzero failed and undecided shares; test asserts the four column headers and calibration rows, not the values) |
| EP-11 | Provenance of loaded data is visible on every page and in every export | Simulated data on the benchmark page | tools/beacon-lab/src/ui/App.test.tsx "shows SIMULIERT and the label of an imported benchmark result on #/benchmark/compare" (bar text and every `compare-row` contain SIMULIERT) |
| EP-11 | Provenance of loaded data is visible on every page and in every export | External data | tools/beacon-lab/src/ui/components/ProvenanceBadge.test.tsx "shows the dataset name for external data" (`EXTERN: uji-ble-db`), ui/App.test.tsx collectProvenance "names the dataset of external run data"; tools/beacon-lab/src/report/origins.test.ts "an external run names its dataset and citation in the report, the CSV and the JSON" |
| EP-11 | Provenance of loaded data is visible on every page and in every export | Mixed origins | tools/beacon-lab/src/ui/pages/StatisticsPage.test.tsx "never pools runs of different origins: one badge and one aggregate per origin", "the aggregation itself refuses mixed origins" |
| EP-11 | Provenance of loaded data is visible on every page and in every export | Every origin has a label | tools/beacon-lab/src/ui/components/ProvenanceBadge.test.tsx "has a non-empty label and title for every origin" |
| EP-11 | Benchmark result files can be imported and are validated | Valid sample | tools/beacon-lab/src/data/benchmarkResult.test.ts "accepts valid/%s" (every file of schema/samples/valid); tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "imports the sample and shows suite, corpus, simulator, binary and the audit table" |
| EP-11 | Benchmark result files can be imported and are validated | Missing origin | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "rejects a file without origin with the code benchmark-origin-missing and adds nothing"; data/benchmarkResult.test.ts "benchmark-origin-missing without origin and nothing is returned" |
| EP-11 | Benchmark result files can be imported and are validated | Newer major version | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "rejects a newer major version and names the supported one"; data/benchmarkResult.test.ts "benchmark-version names the supported version for a newer major" |
| EP-11 | Estimators are compared from the benchmark file with uncertainty and audit status | Interval shown | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "shows mean, interval and n = 10 for both strategies of a cell" |
| EP-11 | Estimators are compared from the benchmark file with uncertainty and audit status | Exploratory cell | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "marks cells with few seeds as explorativ" |
| EP-11 | Estimators are compared from the benchmark file with uncertainty and audit status | Role statement | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "shows the fixed role callout and labels strategies iOS-Kern (Swift)" (exact sentence); ui/pages/benchmark/metrics.test.ts "has the role sentence of the spec" |
| EP-11 | Position comparison files with several strategies can be inspected per run | Three strategies, error over time | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "shows one chart line per strategy, the source and the metrics of the paired run" (three legend labels, `speed-band`); ui/pages/benchmark/runData.test.ts "one line per strategy with failures as gaps and time relative to the first epoch" |
| EP-11 | Position comparison files with several strategies can be inspected per run | Mismatched recording | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "refuses a recording with another hash and names both hashes"; data/positionComparisonV2.test.ts "refuses a recording with another hash and names both hashes", "still refuses a recording that is neither the file's nor its blind copy" |
| EP-11 | Position comparison files with several strategies can be inspected per run | Kept benchmark run | tools/beacon-lab/src/data/positionComparisonV2.test.ts "pairs the kept pair and takes the truth of the recording", "recomputes the hash the harness wrote for the blind copy exactly"; ui/pages/benchmark/BenchmarkPages.test.tsx "pairs a run kept by the benchmark harness (comparison of the blind copy)" |
| EP-11 | Position comparison files with several strategies can be inspected per run | Version 1 file | tools/beacon-lab/src/ui/pages/benchmark/BenchmarkPages.test.tsx "still imports a /1 file and shows its two methods"; data/positionComparisonV2.test.ts "keeps importing /1 files: two methods, field origin counts as unknown" |
| EP-11 | Aisle metrics use the shared spatial model and the benchmark metric definitions | Vector conformance | tools/beacon-lab/src/positioning/benchmarkMetrics.test.ts "%s" per vector file (tolerances RATE_TOL 1e-9, METRE_TOL 1e-6), "finds all the vectors" |
| EP-11 | Aisle metrics use the shared spatial model and the benchmark metric definitions | Aisle confusion | tools/beacon-lab/src/positioning/aisleMetrics.test.ts "10 epochs in aisle 3 of which 2 are estimated in aisle 4 give 2 in (3, 4) and two map markers"; ui/pages/benchmark/BenchmarkPages.test.tsx (`aisle-confusion`, `wrong-aisle-map` present) |
| EP-11 | Aisle metrics use the shared spatial model and the benchmark metric definitions | No second algorithm | tools/beacon-lab/src/positioning/aisleMetrics.test.ts "is defined only in the spatial module", "the aisle metrics modules import the model and contain no ray or run walking of their own" |
| EP-11 | Replay can show an estimator's belief when a debug stream is loaded | Debug file loaded | tools/beacon-lab/src/map/components.test.tsx "shows cells and the aisle posterior of the epoch at the replay time" (cells of the epoch, posterior sum 90 %); data/estimatorDebug.test.ts "holds the latest epoch at or before the replay time", "checks the probability mass: more than 1 is dropped" |
| EP-11 | Replay can show an estimator's belief when a debug stream is loaded | No debug file | tools/beacon-lab/src/map/components.test.tsx "is disabled with the text Keine Debug-Daten geladen when no file matches" |
| EP-11 | Lab algorithms stay approximations and are described as such | Documentation role paragraph | tools/beacon-lab/src/docsAndWorkflow.test.ts "docs/ALGORITHMS.md begins with the role paragraph and links the benchmark documentation" |
| EP-11 | Package scripts refer to existing files and documentation does not hard-code test counts | Dead script removed | tools/beacon-lab/src/data/packageScripts.test.ts "every script that names a file below scripts/ refers to an existing file", "the dead script generate:samples is gone" |
| EP-11 | Package scripts refer to existing files and documentation does not hard-code test counts | Counts removed | tools/beacon-lab/src/docsAndWorkflow.test.ts "docs/TESTING.md states no numeric test or file counts" |
| EP-11 | Schema and vector changes of the benchmark trigger the Lab tests | Vector change | tools/beacon-lab/src/docsAndWorkflow.test.ts "%s trigger lists the benchmark schema and vector paths" (pull_request and push; reads the path filter, does not evaluate a pull request) |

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

## EP-19 add-layout-underlay-calibration

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-19 | Underlay can be aligned to the grid by two reference points | Two reference points place the plan | admin-ui/src/editor/underlayAlignment.test.ts "places an unrotated plan (0 degree scenario)" (scale 0.05, rotation 0, both pixels map to grid (10,20) and (50,20)); admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment saves scale, rotation and offset with one PUT" (other numbers, UI path) |
| EP-19 | Underlay can be aligned to the grid by two reference points | Rotated plan | admin-ui/src/editor/underlayAlignment.test.ts "computes a 90 degree clockwise rotation" (scale 0.1, 90, (100,0) maps to (0,10)) |
| EP-19 | Underlay can be aligned to the grid by two reference points | Layout document untouched | admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment sends no layout write: the layout document and its versions stay untouched" (records every non-GET `/api/` request: exactly `PUT /api/stores/store-1/layout/underlay`, no layout version POST, Rückgängig stays disabled); admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment saves scale, rotation and offset with one PUT" (one underlay PUT body) |
| EP-19 | Underlay can be aligned to the grid by two reference points | Distance-only calibration unchanged | admin-ui/tests/browser/editor-underlay.spec.ts "store underlay upload, calibration, alignment and reload" (default mode Entfernung, saves scale 0.1 only); admin-ui/src/editor/underlay.test.ts "two-point calibration yields meters per pixel and rejects zero distance" |
| EP-19 | Reference alignment is validated and checked | Reference points too close | admin-ui/src/editor/underlayAlignment.test.ts "rejects invalid input with German messages" (message text of (5,5) and (5.4,5)); admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment rejects close points and reports the check point" (alert shown, no PUT) |
| EP-19 | Reference alignment is validated and checked | Check point agrees | admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment rejects close points and reports the check point" ("Abweichung am Kontrollpunkt: 0,00 m", no "Warnung"); admin-ui/src/editor/underlayAlignment.test.ts "reports the third point residual (0 and 1.2 m)" |
| EP-19 | Reference alignment is validated and checked | Check point disagrees | admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment rejects close points and reports the check point" (warning with 1,2 m, save button enabled) |
| EP-19 | Reference alignment is validated and checked | Locked underlay | admin-ui/tests/browser/editor-underlay.spec.ts "reference alignment controls are disabled while the underlay is locked" (calibrate button, mode fieldset and save button disabled) |

## EP-20 add-layout-save-concurrency-and-history

Status merged-open-human-tasks. Quelle: Audit scenario-audit-2026-12-06*.md, Stichproben geprueft.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-20 | Layout version history shows author, note and size | Summary carries author and note | LC::versionListCarriesAuthorNoteAndElementCount; PW "history lists author, date, note and size and passes an accessibility check" |
| EP-20 | Layout version history shows author, note and size | Version without note | LC::versionListCarriesAuthorNoteAndElementCount (second entry: changeNote null, elementCount 0) |
| EP-20 | A layout version can be restored as a new draft | Restore an archived version | LC::restoreOfArchivedVersionCreatesNewDraftAndLeavesActiveUntouched (version 6, note, ACTIVE unchanged, `lockStore`, audit), ::restoreAcceptsActiveAndDraftSources, ::restoreCopiesTheDocumentInsteadOfSharingIt |
| EP-20 | A layout version can be restored as a new draft | Restore with a note | LC::restoreWithNoteAppendsIt, ::restoreIgnoresABlankNote, ::restoreRejectsANoteOfMoreThan1500Characters |
| EP-20 | A layout version can be restored as a new draft | Version of another store | admin/repository/LayoutVersionStoreScopePostgresTest::restoreOfAVersionOfAnotherStoreIsNotFoundAndChangesNothing (two stores in PostgreSQL, version of store B restored through the path of store A: HTTP 404, version counts and rows of both stores unchanged, nothing audited); control ::restoreOfAVersionThroughItsOwnStoreCreatesADraftOnlyThere; LC::restoreOfUnknownOrForeignVersionIsNotFound (unknown id) |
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

## EP-22 add-belegplan-pdf-catalog-import

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-22 | PDF import is a planned catalog ingestion capability | Current PDF conversion is used | service/PdfImportServiceBoundsTest::exportThenImportRoundTripReturnsItems, service/PdfImportServiceDetailedTest::parseExtractedTextStillDeduplicates (the conversion path returns items and writes no catalog) |
| EP-22 | PDF import is a planned catalog ingestion capability | Belegplan session is created | admin/catalogimport/BelegplanImportServiceTest::roundTripOfFortySyntheticProductsIsUnchanged (status OPEN, diff, report, `upsertCalls` 0, product count unchanged); resource/admin/BelegplanImportResourceTest::createAnswers201WithSessionAndReport |
| EP-22 | Belegplan upload creates an import session with a parse report | Synthetic Belegplan round trip | admin/catalogimport/BelegplanImportServiceTest::roundTripOfFortySyntheticProductsIsUnchanged (40 UNCHANGED, 0 NEW/CHANGED, report itemLines 40); admin/catalogimport/BelegplanImportOpenSearchTest::fortySyntheticProductsTwiceWriteNothingTheSecondTime (real index) |
| EP-22 | Belegplan upload creates an import session with a parse report | Same file again while the session is open | admin/catalogimport/BelegplanImportServiceTest::sameFileAgainReplaysTheOpenSession (one session only); resource/admin/BelegplanImportResourceTest::replayAnswers200WithHeader (HTTP 200) |
| EP-22 | Belegplan upload creates an import session with a parse report | Manager of another store | resource/admin/BelegplanImportResourceTest::foreignStoreIs403, ::anonymousIs401, ::otherRoleIs403 |
| EP-22 | Belegplan upload creates an import session with a parse report | Oversized file | resource/admin/BelegplanImportResourceTest::oversizedPdfIs400WithTheLimitText; service/PdfImportServiceBoundsTest::rejectsFileLargerThan10Mb, ::rejectsPdfWithMoreThan50Pages |
| EP-22 | Parse report accounts for every line it did not turn into a product | Damaged item line | service/PdfImportServiceDetailedTest::damagedLineIsCountedWithPageLineAndText, ::ignoredTextIsCutAndListIsCapped (80 characters, 200 entries) |
| EP-22 | Parse report accounts for every line it did not turn into a product | Two products on one layout code | service/PdfImportServiceDetailedTest::duplicateLayoutCodesAreKeptAndListed |
| EP-22 | Parse report accounts for every line it did not turn into a product | Existing conversion endpoint unchanged | service/PdfImportServiceDetailedTest::parseExtractedTextStillDeduplicates (first item per layout code only); resource/PdfBoundsResourceTest posts `/api/convert/pdf-to-json` |
| EP-22 | Unsupported PDFs are rejected with a reason | Image-only PDF | admin/catalogimport/BelegplanImportServiceTest::imageOnlyPdfIsRejectedWithoutSession (PDF_NO_TEXT_LAYER, 422, text names OCR, no session); resource/admin/BelegplanImportResourceTest::imageOnlyPdfIs422 |
| EP-22 | Unsupported PDFs are rejected with a reason | Different document type | admin/catalogimport/BelegplanImportServiceTest::textWithoutItemsIsRejectedWithReport (BELEGPLAN_NO_ITEMS, report with text lines, no session); resource/admin/BelegplanImportResourceTest::noItemsIs422AndCarriesTheReport |
| EP-22 | Unsupported PDFs are rejected with a reason | Not a PDF | admin/catalogimport/BelegplanImportServiceTest::garbageBytesAreUnreadable (PDF_UNREADABLE, 422); resource/admin/BelegplanImportResourceTest::unreadablePdfIs422 |
| EP-22 | Items are checked against their header and position marker | Wrong meter in the code | service/PdfImportServiceDetailedTest::headerMismatchNamesBothValues (text holds `310/2` and `310/3`); admin/catalogimport/BelegplanImportServiceTest::consistencyFailuresAreRejectedRowsThatProtectTheirProduct (REJECTED BELEGPLAN_HEADER_MISMATCH) |
| EP-22 | Items are checked against their header and position marker | Position marker disagrees | service/PdfImportServiceDetailedTest::positionMarkerMismatch; admin/catalogimport/CatalogImportPlannerTest (pre-rejection BELEGPLAN_POS_MISMATCH becomes a REJECTED row) |
| EP-22 | Items are checked against their header and position marker | Rejected product is not removed | admin/catalogimport/BelegplanImportServiceTest::consistencyFailuresAreRejectedRowsThatProtectTheirProduct (`missing` 0); admin/catalogimport/belegplan/BelegplanRowMapperTest::issueBecomesPreRejectionAndRowKeepsItsId |
| EP-22 | Prices are never invented | Known product keeps its price | admin/catalogimport/BelegplanImportServiceTest::knownProductKeepsPriceAndMovesShelf (CHANGED, price 1.99, new code, `before` old code); admin/catalogimport/belegplan/BelegplanRowMapperTest::storeProductPriceIsUsedWithoutPriceList |
| EP-22 | Prices are never invented | New product without price | admin/catalogimport/BelegplanImportServiceTest::newProductWithoutPriceIsRejectedAndPriceListFixesIt (PRICE_MISSING); BelegplanRowMapperTest::noPriceStaysNullSoValidationRejects |
| EP-22 | Prices are never invented | Price list wins | admin/catalogimport/BelegplanImportServiceTest::priceListWinsAndBrokenLineIsReported; BelegplanRowMapperTest::priceListWinsOverStoreProduct |
| EP-22 | Prices are never invented | Broken price list line | admin/catalogimport/BelegplanImportServiceTest::priceListWinsAndBrokenLineIsReported (issue with line number 2); admin/catalogimport/belegplan/PriceListParserTest |
| EP-22 | Missing products are limited to the covered shelves | Partial Belegplan | admin/catalogimport/BelegplanImportServiceTest::missingIsLimitedToTheCoveredShelves (only `310/2/` can be MISSING, scope `310/2`); admin/catalogimport/BelegplanImportOpenSearchTest::scopedSessionLeavesOtherCategoriesUntouchedAndRollbackRestoresTheHash |
| EP-22 | Missing products are limited to the covered shelves | Removal blocked after parse problems | admin/catalogimport/BelegplanImportServiceTest::unparsedLinesBlockRemovalButNotApply (HTTP 409 BELEGPLAN_UNPARSED_LINES, 5 products remain) |
| EP-22 | Missing products are limited to the covered shelves | Apply without removal | admin/catalogimport/BelegplanImportServiceTest::unparsedLinesBlockRemovalButNotApply (apply without removal reaches APPLIED, catalog unchanged); resource/admin/CatalogImportSessionResourceTest::applyStartsAsynchronouslyWith202 |
| EP-22 | Belegplan imports are auditable and traceable | Audit entry | admin/catalogimport/BelegplanImportServiceTest::reportIsStoredAndAuditHasNoNames (SHA-256, pages, no product names), ::auditFailureDoesNotChangeTheResult |
| EP-22 | Belegplan imports are auditable and traceable | Report of a CSV session | resource/admin/BelegplanImportResourceTest::reportOfCsvSessionIs404; admin/catalogimport/BelegplanImportServiceTest::sessionWithoutBelegplanReportHasNone |
| EP-22 | Belegplan imports are auditable and traceable | Report survives restart | admin/catalogimport/BelegplanReportPostgresTest::reportAndScopeOptionsSurviveStorage (stored in Postgres, read back; needs the database of CI) |

## EP-23 add-editor-bulk-editing-and-templates

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-23 | Editor supports multi-selection | Toggle with modifier key | admin-ui/tests/browser/editor-multiselect.spec.ts "Shift click toggles elements on the canvas and in the layer list" ("2 Elemente ausgewählt", then single inspector); admin-ui/src/editor/selection.test.ts "selectedId follows the last of selectedIds and unknown ids are dropped" |
| EP-23 | Editor supports multi-selection | Rubber-band selection | admin-ui/tests/browser/editor-multiselect.spec.ts "rubber band selects intersecting elements without a history step, plain click clears" (Rückgängig stays disabled) |
| EP-23 | Editor supports multi-selection | Plain click on background | admin-ui/tests/browser/editor-multiselect.spec.ts "rubber band selects intersecting elements without a history step, plain click clears" (second half) |
| EP-23 | Editor supports multi-selection | Locked element in selection | admin-ui/tests/browser/editor-multiselect.spec.ts "a locked element is selectable but shows no handles" (`.le-handle` count 0) |
| EP-23 | Editor applies group operations as single undo steps | Group move keeps shape | admin-ui/src/editor/selection.test.ts "moveMany keeps the shape, snaps the delta and is one history step" (A 2 to 3, B 6 to 7, undo restores); admin-ui/tests/browser/editor-multiselect.spec.ts "group arrow move keeps the shape and one undo restores it" |
| EP-23 | Editor applies group operations as single undo steps | Group stops at the boundary | admin-ui/src/editor/selection.test.ts "moveMany stops the whole group at every border" (20 x 20 grid, A at 0 and B at 16 stay, state unchanged) |
| EP-23 | Editor applies group operations as single undo steps | Align left | admin-ui/src/editor/selection.test.ts "align covers six modes with locked elements as reference only" (y unchanged, one undo); admin-ui/tests/browser/editor-multiselect.spec.ts "align left moves unlocked elements to the union edge and one undo restores them" |
| EP-23 | Editor applies group operations as single undo steps | Locked element is a reference only | admin-ui/src/editor/selection.test.ts "align treats locked elements as reference and ignores no-ops and small groups" (locked x 4 stays, other moves to 4) |
| EP-23 | Editor applies group operations as single undo steps | Nothing to change | admin-ui/src/editor/selection.test.ts "align treats locked elements as reference and ignores no-ops and small groups" (same state, `past.length` 0); admin-ui/tests/browser/editor-multiselect.spec.ts "align without a change creates no history step" |
| EP-23 | Editor applies group operations as single undo steps | Group delete | admin-ui/src/editor/selection.test.ts "deleteMany removes unlocked elements in one step and skips locked ones"; admin-ui/tests/browser/editor-multiselect.spec.ts "group delete asks once, skips locked elements and is one undo step" (one confirm dialog) |
| EP-23 | Editor copies and pastes elements without creating invalid duplicates | Paste a shelf row | admin-ui/tests/browser/editor-multiselect.spec.ts "copy and paste keeps shelf addresses unique and drops product bindings" (510/4 to 510/6, meter 4 to 6, offset (1,1), pasted shelves selected, no duplicate warning, one undo); admin-ui/src/editor/selection.test.ts "prepareCopies drops product bindings and takes the lowest unused sections per code" |
| EP-23 | Editor copies and pastes elements without creating invalid duplicates | Product bindings are not copied | admin-ui/src/editor/selection.test.ts "prepareCopies drops product bindings and takes the lowest unused sections per code" (no `layoutCode`/`productPositions` on the copy, original keeps both); admin-ui/tests/browser/editor-multiselect.spec.ts "copy and paste keeps shelf addresses unique and drops product bindings" |
| EP-23 | Editor copies and pastes elements without creating invalid duplicates | Anchors keep unique ids | admin-ui/src/editor/selection.test.ts "prepareCopies allocates unique A<n> anchors across the batch" (A1, A2 exist: A3, A4; no `anchor-duplicate`); admin-ui/tests/browser/editor-multiselect.spec.ts "Ctrl+D duplicates a group; beacons are skipped with a message, anchors get new ids" |
| EP-23 | Editor copies and pastes elements without creating invalid duplicates | Beacons are skipped | admin-ui/src/editor/selection.test.ts "prepareCopies skips and counts beacons"; admin-ui/tests/browser/editor-multiselect.spec.ts "Ctrl+D duplicates a group; beacons are skipped with a message, anchors get new ids" ("1 Beacon wurde nicht kopiert.", no beacon added) |
| EP-23 | Editor copies and pastes elements without creating invalid duplicates | Element limit | admin-ui/src/editor/planImport.test.ts "createMany clamps to the grid and rejects the whole batch on a repeated ID or the 5000 limit" (model); admin-ui/tests/browser/editor-multiselect.spec.ts "pasting two copies into a layout of 4999 elements is refused with the limit message and changes nothing" (4 999 elements, copy 2 shelves, paste: "Limit von 5000 Elementen erreicht.", Rückgängig and Entwurf speichern disabled, still 4999 layers, no save request) |
| EP-23 | Editor copies and pastes elements without creating invalid duplicates | Group at the border | admin-ui/src/editor/selection.test.ts "prepareCopies keeps a group inside the grid at the border and at a corner" (x clamped, original relative positions) |
| EP-23 | Editor inserts numbered shelf rows from templates | Wall shelf with numbering | admin-ui/src/editor/shelfTemplates.test.ts "wall shelf with numbering" (4 shelves 3 x 1, x step 3, 510/1 to 510/4, meter 1 to 4, rotation 0); admin-ui/tests/browser/editor-multiselect.spec.ts "template insertion creates a numbered wall shelf as one undo step" |
| EP-23 | Editor inserts numbered shelf rows from templates | Gondola numbering across both sides | admin-ui/src/editor/shelfTemplates.test.ts "gondola numbering runs across both rows" (520/5 to 520/10, row 1 at y+1); admin-ui/tests/browser/editor-multiselect.spec.ts "gondola template inserts two numbered rows" |
| EP-23 | Editor inserts numbered shelf rows from templates | Used sections are skipped | admin-ui/src/editor/shelfTemplates.test.ts "used sections are skipped" (510/1, 510/4, 510/5) |
| EP-23 | Editor inserts numbered shelf rows from templates | Vertical orientation | admin-ui/src/editor/shelfTemplates.test.ts "vertical orientation stacks along y" (1 x 3, stacked, rotation 0) |
| EP-23 | Editor inserts numbered shelf rows from templates | Cooler has no address | admin-ui/src/editor/shelfTemplates.test.ts "cooler has no address" (type cooler, no `category`/`meter`) |
| EP-23 | Editor inserts numbered shelf rows from templates | Footprint does not fit | admin-ui/src/editor/shelfTemplates.test.ts "footprint, count and parameter bounds" (15 x 20 grid, count 8: error "passt nicht in das Layout"); admin-ui/tests/browser/editor-multiselect.spec.ts "invalid template input shows a German message and leaves the layout unchanged" |
| EP-23 | Editor inserts numbered shelf rows from templates | Invalid category code | admin-ui/src/editor/shelfTemplates.test.ts "category code patterns" (0510, 12345, abc rejected); admin-ui/tests/browser/editor-multiselect.spec.ts "invalid template input shows a German message and leaves the layout unchanged" (0510: message, no history step) |
| EP-23 | Group editing keeps the persisted layout contract | Saved document | admin-ui/tests/browser/editor-multiselect.spec.ts "saved drafts contain no selection, clipboard or template keys and only positive safe integer ids" (keys exactly elements, gridSize, shopName) |
| EP-23 | Group editing keeps the persisted layout contract | Legacy mode | admin-ui/tests/browser/editor-multiselect.spec.ts "legacy mode pastes the same way and keeps the raw layout format" |

## EP-24 add-editor-route-preview

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-24 | Editor previews the route between two points of the draft | Route around a shelf block | admin-ui/src/editor/routePreview.test.ts "every fixture case gives the expected status, length, turns, cost and (when unique) path" (detour case), "a route never crosses a blocked cell and never leaves the grid"; admin-ui/tests/browser/editor-route-preview.spec.ts "route from the only entrance to a shelf shows path, length and turns, and leaves the draft untouched" |
| EP-24 | Editor previews the route between two points of the draft | Preview does not touch the draft | admin-ui/tests/browser/editor-route-preview.spec.ts "route from the only entrance to a shelf ..." and "a picked point sets the endpoint without selecting or moving anything" (indicator "✓ Gespeichert" without `is-dirty`, "Entwurf speichern" `aria-disabled` true, Rueckgaengig and Wiederholen disabled); admin-ui/src/editor/useRoutePreview.test.ts "preview does not touch the draft: ..." (element array and editor state unchanged); admin-ui/src/editor/routePreview.test.ts "computeRoutePreview does not mutate its input" |
| EP-24 | Editor previews the route between two points of the draft | Same rule as the app on a tie | admin-ui/src/editor/routePreview.test.ts "the same route comes out with the elements in reverse order, also on a tie" |
| EP-24 | Route endpoints are entrances, targets or clicked points | Keyboard-only selection | admin-ui/tests/browser/editor-route-preview.spec.ts "start and end can be chosen with the keyboard only and the result is announced" (aria-live polite) |
| EP-24 | Route endpoints are entrances, targets or clicked points | Picked point far from walkable cells | admin-ui/src/editor/routePreview.test.ts "a picked point snaps to the nearest cell centre within 2.0 m and not beyond" (no-walkable-near); admin-ui/src/editor/routePreviewView.test.ts "endpoint problems have a German reason each" |
| EP-24 | Route endpoints are entrances, targets or clicked points | Endpoint element deleted | admin-ui/tests/browser/editor-route-preview.spec.ts "deleting the end element clears the end and says so"; admin-ui/src/editor/routePreview.test.ts "clearMissingEndpoints drops endpoints whose element is gone and names them; points stay" |
| EP-24 | Missing routes are stated explicitly | Target walled in | admin-ui/src/editor/routePreview.test.ts fixture case "enclosed target" (status no-route); admin-ui/src/editor/routePreviewView.test.ts "no route, same cell, not computed and error use the specified wording"; admin-ui/tests/browser/editor-route-preview.spec.ts "closing the aisle ... replaces the path with Kein Weg" |
| EP-24 | Missing routes are stated explicitly | Layout above the limit | admin-ui/tests/browser/editor-route-preview.spec.ts "a layout above the cell limit says Route nicht berechnet, never Kein Weg"; admin-ui/src/editor/routePreview.test.ts "computeRoutePreview: a grid above the limit is not computed (never no-route)" |
| EP-24 | Targets that cannot be reached from the start are listed | Region cut off by a wall | admin-ui/tests/browser/editor-route-preview.spec.ts "closing the aisle by changing the wall ... lists the cut-off shelves" (two list items "nicht erreichbar", two dashed `.le-route-unreachable-box`); admin-ui/src/editor/routePreview.test.ts "unreachable targets: cut-off shelf and shelf without access are listed, reachable ones not" |
| EP-24 | Targets that cannot be reached from the start are listed | Everything reachable | admin-ui/tests/browser/editor-route-preview.spec.ts (panel contains "Alle Ziele erreichbar" before the wall is changed); admin-ui/src/editor/routePreview.test.ts "everything reachable gives an empty list" |
| EP-24 | The preview follows the draft and is never stale | Closing the aisle | admin-ui/tests/browser/editor-route-preview.spec.ts "closing the aisle by changing the wall replaces the path with Kein Weg ..."; admin-ui/src/editor/routePreview.test.ts "computeRoutePreview: closing the aisle changes the result to no route for the new geometry" |
| EP-24 | The preview follows the draft and is never stale | Fast drag | **NEW** admin-ui/src/editor/useRoutePreview.test.ts "fast drag: with a large layout only the result for the last input is shown, one request in flight, stale replies dropped" (worker path with a fake Worker; the test existed since 83b70d51 but the row was not updated) |
| EP-24 | The route rule is checked by a shared fixture | Fixture runs in CI | admin-ui/src/editor/routePreview.test.ts "every fixture case gives the expected status, ..." and "fixture has the schema, the penalty and at least eight hand-derived cases" (`npm test` in admin-ui) |
| EP-24 | The route rule is checked by a shared fixture | Wrong expectation fails | admin-ui/src/editor/routePreview.test.ts "a changed turn penalty makes fixture cases fail by id (the fixture pins the rule)" |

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

## EP-26 add-simulation-sensitivity-studies

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-26 | A study file defines the sweep and is validated before any run | Unknown factor | tools/sim-lab/tests/sensitivity/test_study_validation.py::test_unknown_factor_exits_2_and_lists_the_known_ids |
| EP-26 | A study file defines the sweep and is validated before any run | Several violations at once | tools/sim-lab/tests/sensitivity/test_study_validation.py::test_several_violations_are_reported_together |
| EP-26 | A study file defines the sweep and is validated before any run | Grid over three factors | tools/sim-lab/tests/sensitivity/test_study_validation.py::test_grid_over_three_factors_points_to_oat |
| EP-26 | Factors map to verified simulator inputs | TX power follows | tools/sim-lab/tests/sensitivity/test_factors.py::test_tx_power_follows_shifts_the_world_and_leaves_declared_alone |
| EP-26 | Factors map to verified simulator inputs | TX power stale | tools/sim-lab/tests/sensitivity/test_factors.py::test_tx_power_stale_keeps_the_declared_value_at_the_base |
| EP-26 | Factors map to verified simulator inputs | Density level | tools/sim-lab/tests/sensitivity/test_factors.py::test_density_selects_the_grid_plan_with_that_spacing; sensitivity/test_radio_metrics.py::test_layout_counts_beacons_and_walkable_area (beacons per 100 m2; uses the `testroom` layout) |
| EP-26 | Factors map to verified simulator inputs | Registry drift | tools/sim-lab/tests/sensitivity/test_factors.py::test_registry_drift_names_the_factor |
| EP-26 | Sweeps use the blind pipeline and reserved seeds | Truth never reaches the estimator | tools/sim-lab/tests/sensitivity/test_runner.py::test_truth_never_reaches_the_estimator |
| EP-26 | Sweeps use the blind pipeline and reserved seeds | Seed collides with the benchmark range | tools/sim-lab/tests/sensitivity/test_study_validation.py::test_seed_outside_the_reserved_range_names_the_range |
| EP-26 | Sweeps use the blind pipeline and reserved seeds | Baseline untouched | tools/sim-lab/tests/sensitivity/test_isolation.py::test_runs_with_a_read_only_baseline_and_leaves_it_unchanged, ::test_no_import_of_the_regression_gate_or_the_baseline |
| EP-26 | Sweeps use the blind pipeline and reserved seeds | Benchmark refuses a study result | tools/sim-lab/tests/sensitivity/test_isolation.py::test_benchmark_check_rejects_study_result; sensitivity/test_result_schema.py::test_benchmark_check_rejects_a_study_result |
| EP-26 | Run budget and designs are bounded | Budget exceeded | tools/sim-lab/tests/sensitivity/test_design.py::test_budget_exceeded_exits_2_before_any_run (limit 25 against 26 recordings, no recording generated), ::test_check_budget_helper (2500 against 2000) |
| EP-26 | Run budget and designs are bounded | Shared base point | tools/sim-lab/tests/sensitivity/test_design.py::test_oat_shares_the_base_point (26 recordings) |
| EP-26 | Radio-only metrics are available without an estimator | Hand-made recording | tools/sim-lab/tests/sensitivity/test_radio_metrics.py::test_three_beacons_then_one (heard3Share 0.5, heardZeroShare 0.0) |
| EP-26 | Radio-only metrics are available without an estimator | No replay binary | tools/sim-lab/tests/sensitivity/test_runner.py::test_no_replay_gives_radio_metrics_only |
| EP-26 | Radio-only metrics are available without an estimator | Replay binary missing without opt-out | tools/sim-lab/tests/sensitivity/test_runner.py::test_missing_binary_without_no_replay_exits_2_with_instructions |
| EP-26 | Aggregation reports uncertainty and effect ranges together with the base point | Reproducible interval | tools/sim-lab/tests/sensitivity/test_aggregate.py::test_bootstrap_is_reproducible_from_the_seed (equal JSON of two aggregations); sensitivity/test_isolation.py::test_results_identical_across_jobs (byte-identical files) |
| EP-26 | Aggregation reports uncertainty and effect ranges together with the base point | Flat factor | tools/sim-lab/tests/sensitivity/test_aggregate.py::test_flat_when_every_level_is_inside_the_base_interval (class), ::test_flat_factor_report_says_no_effect_was_detected_within_the_swept_range (report sentence) |
| EP-26 | Aggregation reports uncertainty and effect ranges together with the base point | Non-monotone response is kept | tools/sim-lab/tests/sensitivity/test_aggregate.py::test_non_monotone_response_is_kept_unsmoothed_in_the_result (class, level means), ::test_non_monotone_report_lists_the_unsmoothed_level_means_in_level_order (report line) |
| EP-26 | Aggregation reports uncertainty and effect ranges together with the base point | Few seeds | tools/sim-lab/tests/sensitivity/test_aggregate.py::test_exploratory_below_ten_seeds |
| EP-26 | Every artefact is labelled as a simulated sensitivity study | Report banner | tools/sim-lab/tests/sensitivity/test_report.py::test_banner_label_and_local_response_come_first |
| EP-26 | Every artefact is labelled as a simulated sensitivity study | CSV label | tools/sim-lab/tests/sensitivity/test_report.py::test_csv_first_line_is_the_label_and_rows_have_the_key_columns |
| EP-26 | Every artefact is labelled as a simulated sensitivity study | Single layout wording | tools/sim-lab/tests/sensitivity/test_report.py::test_single_layout_sentence, ::test_two_layouts_have_no_single_layout_sentence |
| EP-26 | Every artefact is labelled as a simulated sensitivity study | No recommendation | tools/sim-lab/tests/sensitivity/test_report.py::test_no_advice_words_outside_the_exclusion_sentence, ::test_report_text_mentions_no_target_or_pass_fail |
| EP-26 | Results are deterministic and exclude wall-clock data | Two runs | tools/sim-lab/tests/sensitivity/test_isolation.py::test_results_identical_across_jobs (`--jobs 1` and `--jobs 4`; result.json and levels.csv byte-identical), ::test_result_has_no_wall_clock_or_absolute_paths |
| EP-26 | Results are deterministic and exclude wall-clock data | Failed run is named | tools/sim-lab/tests/sensitivity/test_runner.py::test_replay_failure_exits_3_and_names_factor_level_layout_scenario_seed_strategy (exit 3; the level is named as `base point`) |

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

## EP-40 add-guidance-instructions-model

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-40 | Route guidance is a map line, not turn-by-turn MVP | Product route is available | partial: route computation and progress by IndooroNavigationTests/NavigationSessionTests::testRemainingRouteShrinksWithProgress and RoutingTests; the drawn route line on the map page is app UI without a test in this change |
| EP-40 | Route guidance is a map line, not turn-by-turn MVP | Textual instruction accompanies the line | Lokal 5.2, 5.3 (StoreMapPage banner and `guidance` unit test, macOS/Xcode) |
| EP-40 | Instructions are generated from route geometry only | Right turn after a straight leg | IndooroNavigationTests/GuidanceRouteTests::testRightTurnAfterStraightLeg |
| EP-40 | Instructions are generated from route geometry only | Left turn | IndooroNavigationTests/GuidanceRouteTests::testLeftTurn |
| EP-40 | Instructions are generated from route geometry only | Slight, sharp and U-turn classes | IndooroNavigationTests/GuidanceRouteTests::testSlightSharpAndUTurnClasses |
| EP-40 | Instructions are generated from route geometry only | Small bend is not a maneuver | IndooroNavigationTests/GuidanceRouteTests::testSmallBendIsNotAManeuver |
| EP-40 | Instructions are generated from route geometry only | Zigzag around one cell gives no instruction | IndooroNavigationTests/GuidanceRouteTests::testZigzagAroundOneCellGivesNoInstruction |
| EP-40 | Instructions are generated from route geometry only | Short last leg replaces the previous vertex | IndooroNavigationTests/GuidanceRouteTests::testShortLastLegReplacesPreviousVertex |
| EP-40 | Instructions are generated from route geometry only | Degenerate input | IndooroNavigationTests/GuidanceRouteTests::testDegenerateInputGivesOneArrivalStepAtZero, ::testNonFinitePointsAreDroppedFromOtherwiseValidRoute, ::testHugeFiniteCoordinatesDoNotTrap |
| EP-40 | Instructions are generated from route geometry only | Same input twice | IndooroNavigationTests/GuidanceRouteTests::testSameInputTwiceGivesEqualRoutes, ::testRandomPolylinesKeepInvariantsAndMirrorSwapsSides |
| EP-40 | The current instruction follows the route progress | Progress at the start | IndooroNavigationTests/GuidanceRouteTests::testProgressAtStart |
| EP-40 | The current instruction follows the route progress | Maneuver passed | IndooroNavigationTests/GuidanceRouteTests::testManeuverPassed |
| EP-40 | The current instruction follows the route progress | Progress outside the range | IndooroNavigationTests/GuidanceRouteTests::testProgressOutsideTheRange |
| EP-40 | The current instruction follows the route progress | Progress moves backwards | IndooroNavigationTests/GuidanceRouteTests::testProgressMovesBackwards |
| EP-40 | Instruction wording is German, whole metres and in one place | Turn at a distance | IndooroNavigationTests/GuidanceTextTests::testTurnAtDistanceAndImminent, ::testAllTurnTextsWithDistance |
| EP-40 | Instruction wording is German, whole metres and in one place | Turn is imminent | IndooroNavigationTests/GuidanceTextTests::testTurnAtDistanceAndImminent, ::testAllTurnTextsImminent |
| EP-40 | Instruction wording is German, whole metres and in one place | Class wording | IndooroNavigationTests/GuidanceTextTests::testClassWordingFromRoutes |
| EP-40 | Instruction wording is German, whole metres and in one place | Rounding and singular | IndooroNavigationTests/GuidanceTextTests::testRoundingScenarios, ::testDistanceRoundingAndSingular |
| EP-40 | Instruction wording is German, whole metres and in one place | Arrival | IndooroNavigationTests/GuidanceTextTests::testArrivalTexts |
| EP-40 | Instruction wording is German, whole metres and in one place | Position not trusted | IndooroNavigationTests/GuidanceTextTests::testPositionNotTrusted, ::testApproximatePrefix |
| EP-40 | Legs may carry an area name from labelled shelves | Labelled shelf next to the leg | IndooroNavigationTests/GuidanceLandmarkTests::testLabelledShelfNextToTheLeg (progress 0 and 6) |
| EP-40 | Legs may carry an area name from labelled shelves | Landmark too far | IndooroNavigationTests/GuidanceLandmarkTests::testLandmarkTooFar, ::testShortLegGetsNoName |
| EP-40 | Legs may carry an area name from labelled shelves | Placeholder and unlabelled shelves are ignored | IndooroNavigationTests/GuidanceLandmarkTests::testPlaceholderAndUnlabelledElementsAreIgnored |
| EP-40 | Legs may carry an area name from labelled shelves | Tie between two landmarks | IndooroNavigationTests/GuidanceLandmarkTests::testTieBetweenTwoLandmarksPicksSmallerName |
| EP-40 | Legs may carry an area name from labelled shelves | Rotated shelf | IndooroNavigationTests/GuidanceLandmarkTests::testRotatedShelfCentre |
| EP-40 | The accessibility label is complete without the screen | Two turns in a row | IndooroNavigationTests/GuidanceTextTests::testLabelTwoTurnsInARow |
| EP-40 | The accessibility label is complete without the screen | With area name | IndooroNavigationTests/GuidanceTextTests::testLabelWithAreaName |
| EP-40 | The accessibility label is complete without the screen | Next turn far away | IndooroNavigationTests/GuidanceTextTests::testLabelNextTurnFarAway |
| EP-40 | The accessibility label is complete without the screen | Arrival has no follow-up | IndooroNavigationTests/GuidanceTextTests::testLabelArrivalHasNoFollowUp, ::testLabelHasNoAbbreviationsOrSymbols |
| EP-40 | Announcements are limited by a pure policy | Walk towards a turn | IndooroNavigationTests/GuidanceAnnouncementTests::testWalkTowardsATurn, ::testWithRealRouteAndNoJitterFlooding |
| EP-40 | Announcements are limited by a pure policy | First instruction already inside a band | IndooroNavigationTests/GuidanceAnnouncementTests::testFirstInstructionAlreadyInsideABand |
| EP-40 | Announcements are limited by a pure policy | Next step | IndooroNavigationTests/GuidanceAnnouncementTests::testNextStepIsAnnounced |
| EP-40 | Announcements are limited by a pure policy | Not trusted | IndooroNavigationTests/GuidanceAnnouncementTests::testNotTrustedIsNeverAnnouncedAndKeepsMemory |
| EP-40 | Announcements are limited by a pure policy | Reset after a new route | IndooroNavigationTests/GuidanceAnnouncementTests::testResetAfterNewRoute |
| EP-40 | Guidance does not change positions, routes or thresholds | Estimator and session code untouched | partial: scripts/ci/test_scenario_gaps.py::GuidanceModelStaysApartFromPositioning::test_guidance_sources_do_not_touch_pipeline_session_estimator_graph_or_config (no `Guidance*` source names the pipeline, session, estimator, graph or config types and none of the five files names guidance), ::test_coupling_check_flags_both_directions (failing fixture); this is a name-based coupling check, not the THEN (empty `git diff` of the five files, task 3.2 one-time) |
| EP-40 | The app shows the instruction and announces changes | Active route | Lokal 5.1, 5.2, 5.3 (NavigationSession `guidance` and StoreMapPage banner, macOS/Xcode) |
| EP-40 | The app shows the instruction and announces changes | No route | Lokal 5.2, 5.3 (banner hidden without route, UI test identifier) |
| EP-40 | The app shows the instruction and announces changes | New route after a reroute | Lokal 5.1, 5.3 (guidance route rebuilt and policy reset on `activeRoute` change; the policy reset itself: IndooroNavigationTests/GuidanceAnnouncementTests::testResetAfterNewRoute) |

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
| EP-41 | Beacons part lists the active beacons of the store | Assigned and archived beacons | SVC::archivedBeaconsAreLeftOut, BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised, ::beaconTieIsBrokenByBeaconCode (archive and sort); **NEW** service/offline/BeaconsPartStoreScopePostgresTest::beaconsPartOfStoreAListsOnlyItsActiveAssignment (PostgreSQL: active beacon of A, released beacon of A and beacon of B in the database, A lists only its active one; fails without `isActive = true` and without the store condition of `listActiveByStoreId`) |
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
| EP-42 | Search quality is an enforced gate with per-kind floors | OpenSearch is not reachable | **NEW** (EP-115) testsupport/OpenSearchAvailabilityTest::reachableRunsWithAnyCiValue, ::unreachableWithoutCiIsSkippedWithReasonNamingThePort, ::unreachableInCiFailsWithPortAndClassName, ::requireFailsForFailDecisionAsAssertionFailure, ::requireAbortsForSkipDecision, ::requireReturnsForRunDecision; SQT and the 15 other OpenSearch classes call `OpenSearchAvailability.require` |
| EP-42 | Search quality is an enforced gate with per-kind floors | CI port is used | SQD::portFallsBackToStoreIsolationVariable, ::qualityPortWinsOverFallback, ::defaultPortIs9201AndBlankValuesAreIgnored |
| EP-42 | German compound words in a query match their parts | Compound query finds separate words | SQT::measureSearchQuality (query "Vollmilchschokolade", kind compound-query, relevant 9001, gated by the per-kind baseline; OpenSearch-gated); IDX::decompoundFilterIsADictionaryDecompounderWithInjectedWordList, ::nameCompoundSubfieldUsesTheCompoundAnalyzers |
| EP-42 | German compound words in a query match their parts | Part query finds a compound | SQT::measureSearchQuality ("wasser" is a baseline query, kind compound); **NEW** PartQueryCompoundRankingTest::mineralwasserIsReturnedAndRanksAboveAProductThatMatchesOnlyThroughNameParts (OpenSearch-gated; index with word list `mineral`, `wasser` as in the GIVEN; fails when the `name.compound` clause is off) |
| EP-42 | German compound words in a query match their parts | Old index without the subfield | QRY::mappingWithPrefixAndPartsButWithoutCompoundOmitsOnlyTheCompoundClause, ::legacyMappingWithoutSubfieldsDropsOnlyPrefixAndPartsClauses |
| EP-42 | German compound words in a query match their parts | Word list entry is not normalised | IDX::compoundWordFileParsesWithoutCommentsOrBlankLinesAndFoldsUmlauts, ::compoundWordFileInTheRepositoryIsNormalizedAndUnique, ::injectedCompoundWordsReplaceEmptyWordList |
| EP-42 | Category intent reorders results but never widens them | Shelf-mates of the category rank higher | SQT::shelfMatesOfTheCategoryRankHigher (OpenSearch-gated); QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly |
| EP-42 | Category intent reorders results but never widens them | Category alone does not add results | SQT::categoryAloneDoesNotAddResults (OpenSearch-gated); QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly (hint is outside the required text clause) |
| EP-42 | Category intent reorders results but never widens them | Category index fails | HNT::ioExceptionGivesEmptyListAndIsNotRetriedWithinTheTtl, ::runtimeExceptionFromTheRepositoryNeverReachesTheSearch; QRY::failingHintSourceGivesTheSameQueryAsWithoutHint |
| EP-42 | Category intent reorders results but never widens them | No matching category | HNT::queryWithoutCategoryWordMatchesNothing; QRY::withoutHintThereIsNoCategoryClause |
| EP-42 | Category intent reorders results but never widens them | Store scope is unchanged | QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly (storeCode filter stays in the filter clauses); QRY::storeFilterStaysInFilterClausesAndQueryKeepsShouldPart |
| EP-42 | Search response contract stays unchanged by relevance work | Response fields | **NEW** PCT::everyElementHasExactlyTheDocumentedFields, ::aProductKeyIsTheOnlyPossibleAdditionAndOnlyWhenSet (`productKey` is the EP-21 field, serialised only when set) |

## EP-44 add-product-availability-and-relocation

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-44 | Store staff can record availability and relocation of products in bulk | Mark a product out of stock | resource/admin/AdminProductAvailabilityResourceTest::markOutOfStockWritesOnlyAvailabilityFields; service/ProductAvailabilityOpenSearchTest::partialUpdateKeepsNamePriceAndShelfAndAvailableRemovesTheFields |
| EP-44 | Store staff can record availability and relocation of products in bulk | Address by product key | resource/admin/AdminProductAvailabilityResourceTest::addressByProductKeyUsesTheCanonicalKey |
| EP-44 | Store staff can record availability and relocation of products in bulk | Return a product to normal | resource/admin/AdminProductAvailabilityResourceTest::availableClearsAllFourFields; service/ProductAvailabilityOpenSearchTest::partialUpdateKeepsNamePriceAndShelfAndAvailableRemovesTheFields; service/ProductAvailabilityTest::availableClearsAllFourFields |
| EP-44 | Store staff can record availability and relocation of products in bulk | One bad row does not stop the others | resource/admin/AdminProductAvailabilityResourceTest::oneBadRowDoesNotStopTheOthers; service/ProductAvailabilityOpenSearchTest::updateOfAMissingProductIsAFailedRow |
| EP-44 | Store staff can record availability and relocation of products in bulk | Request limits | resource/admin/AdminProductAvailabilityResourceTest::requestLimitsAndMissingStoreAreRefused, ::fiveHundredItemsGiveFiveHundredRows |
| EP-44 | Store staff can record availability and relocation of products in bulk | No access to the store | resource/admin/AdminProductAvailabilityResourceTest::noAccessToTheStoreIsForbiddenAndNothingIsWritten, ::anonymousIsRejected |
| EP-44 | Availability items are validated per row | Reason missing | resource/admin/AdminProductAvailabilityResourceTest::everyRowReasonCodeIsReported (REASON_REQUIRED, no update call); service/ProductAvailabilityTest::everyRefusalHasItsReasonCode |
| EP-44 | Availability items are validated per row | Target is not a shelf of the active layout | resource/admin/AdminProductAvailabilityResourceTest::everyRowReasonCodeIsReported (TARGET_INVALID), ::relocationToAShelfOfTheActiveLayoutIsSaved |
| EP-44 | Availability items are validated per row | Target without active layout | resource/admin/AdminProductAvailabilityResourceTest::relocationWithoutActiveLayoutChecksTheFormatAndSaysSo |
| EP-44 | Availability items are validated per row | Same product twice | resource/admin/AdminProductAvailabilityResourceTest::sameProductTwiceFailsBothRows |
| EP-44 | Availability items are validated per row | Relocation to the home shelf | resource/admin/AdminProductAvailabilityResourceTest::everyRowReasonCodeIsReported (TARGET_SAME_AS_HOME) |
| EP-44 | Availability changes are audited and tolerate transport failure | Audit entry | resource/admin/AdminProductAvailabilityResourceTest::auditEntryCarriesBeforeAndAfter, ::everySavedRowIsAuditedAndAnAuditFailureDoesNotFailTheRow |
| EP-44 | Availability changes are audited and tolerate transport failure | OpenSearch down | resource/admin/AdminProductAvailabilityResourceTest::openSearchDownAnswers503WithUnknownRows, ::lookupFailureAnswers503 |
| EP-44 | Whole-document product writes keep availability | Spreadsheet re-import | service/ProductAvailabilityOpenSearchTest::wholeDocumentWritesKeepAvailabilityAndIgnoreRequestValues (bulk import: price updated, still UNAVAILABLE); service/OpenSearchCarryOverAvailabilityTest::indexProductsCopiesPerProductInOneLookup |
| EP-44 | Whole-document product writes keep availability | Request body tries to set availability | service/ProductAvailabilityOpenSearchTest::wholeDocumentWritesKeepAvailabilityAndIgnoreRequestValues; service/OpenSearchCarryOverAvailabilityTest::indexProductCopiesStoredFieldsAndIgnoresRequestValues, ::productWithoutStoredAvailabilityStaysWithoutIt |
| EP-44 | Whole-document product writes keep availability | Rollback after an availability change | admin/catalogimport/CatalogImportRollbackAvailabilityOpenSearchTest::rollbackRestoresThePriceAndKeepsTheProductUnavailableWithoutSkippingTheRow (real OpenSearch: price restored, product still UNAVAILABLE, row not skipped), ::rollbackOfACreatedProductThatWasMarkedUnavailableDeletesItAndDoesNotSkipIt; admin/catalogimport/CatalogHashAvailabilityTest::documentHashIgnoresTheFourAvailabilityFields, ::catalogHashIgnoresTheFourAvailabilityFields |
| EP-44 | Whole-document product writes keep availability | Shelf change by import keeps the relocation | service/ProductAvailabilityOpenSearchTest::reimportThatMovesTheHomeShelfKeepsTheRelocation |
| EP-44 | The index mapping contains the availability fields | Existing index without the fields | service/ProductAvailabilityOpenSearchTest::mappingIsAddedToAnIndexCreatedWithoutTheFields; service/ProductIndexDefinitionTest::availabilityFieldsAreMapped |
| EP-44 | The index mapping contains the availability fields | Type clash | service/OpenSearchProductMappingTest::clashingTypeOfAnAvailabilityFieldFailsNamingTheField, ::dateFieldWithKeywordTypeClashes |
| EP-44 | Unavailable products are not suggested | Out-of-stock candidate | admin/service/UpsellSuggestionServiceTest::unavailableCandidateIsNotSuggested; service/OpenSearchUpsellCandidateQueryTest::unavailableProductsAreExcludedInScopedAndUnscopedRequests; service/ProductAvailabilityOpenSearchTest::upsellQueryExcludesUnavailableButKeepsRelocatedProducts |
| EP-44 | Unavailable products are not suggested | Relocated candidate | admin/service/UpsellSuggestionServiceTest::relocatedCandidateCarriesTheTemporaryLayoutCode, ::planCandidatesDropUnavailableAndShowRelocatedPlace |
| EP-44 | Unavailable products are not suggested | Checked product is unavailable | admin/service/UpsellSuggestionServiceTest::unavailableCheckedProductIsStillResolvedAsTrigger |
| EP-44 | Product documents may record availability and a temporary relocation | Product without availability fields | model/ProductAvailabilityJsonTest::oldDocumentWithoutFieldsDeserialises; service/ProductAvailabilityTest::shopperViewOfAvailableProductIsUnchanged, ::statusOfHandlesNullBlankKnownAndUnknownValues |
| EP-44 | Product documents may record availability and a temporary relocation | Unavailable product keeps its identity | resource/admin/AdminProductAvailabilityResourceTest::markOutOfStockWritesOnlyAvailabilityFields; service/ProductAvailabilityOpenSearchTest::partialUpdateKeepsNamePriceAndShelfAndAvailableRemovesTheFields |
| EP-44 | Product documents may record availability and a temporary relocation | Available product has no new response keys | model/ProductAvailabilityJsonTest::untouchedProductSerialisesWithoutTheFourKeys; resource/ProductStoreReadTest::publicReadsReturnTheShopperViewOfRelocatedAndUnavailableProducts (list entry 2 has no `availability`, no `availabilityUpdatedAt`) |
| EP-44 | Product documents may record availability and a temporary relocation | Unknown stored status is treated as available | service/ProductAvailabilityTest::shopperViewOfUnknownStatusIsAvailable |
| EP-44 | Public product reads show relocated products at their current place | Relocated product in a public read | resource/ProductStoreReadTest::publicReadsReturnTheShopperViewOfRelocatedAndUnavailableProducts (`GET /api/products/12`, search and list); service/ProductAvailabilityTest::shopperViewOfRelocatedSwapsLayoutCodeAndDoesNotMutateTheInput |
| EP-44 | Public product reads show relocated products at their current place | Relocated product in the admin read | resource/admin/AdminProductRelocatedReadOpenSearchTest::adminReadReturnsTheStoredHomeShelfAndTheRelocationTarget (`GET /api/admin/products/12`: `layoutCode` 310/1/1/1, `relocatedLayoutCode` 520/2/3/1, availability RELOCATED, real OpenSearch); ::publicReadOfTheSameProductShowsTheRelocationTargetAsLayoutCode |
| EP-44 | Public product reads show relocated products at their current place | Unavailable product is still found | resource/ProductStoreReadTest::publicReadsReturnTheShopperViewOfRelocatedAndUnavailableProducts (search result with UNAVAILABLE, DISCONTINUED, home code) |
| EP-44 | Public product reads show relocated products at their current place | Damaged relocation | service/ProductAvailabilityTest::shopperViewOfRelocatedWithoutTargetIsAvailableAtHome |
| EP-44 | Public product reads can fetch several products by id | Refresh the places of a list | resource/ProductByIdsTest::returnsTheShopperViewAndOmitsUnknownIdsInRequestOrder; service/ProductAvailabilityOpenSearchTest::adminFilterTotalsAndShopperByIds (ids 4, 5, 99) |
| EP-44 | Public product reads can fetch several products by id | Too many ids | resource/ProductByIdsTest::hundredIdsAreAcceptedAndHundredAndOneRefused, ::invalidAndMissingIdsAreBadRequests |
| EP-44 | Public product reads can fetch several products by id | No store named | resource/ProductByIdsTest::withoutAnyStoreTheServiceGetsNoStoreAndStaysFailClosed; service/ProductAvailabilityOpenSearchTest::adminFilterTotalsAndShopperByIds (null store gives empty) |
| EP-44 | Admin product list can filter by availability | Filter unavailable products | service/ProductAvailabilityOpenSearchTest::adminFilterTotalsAndShopperByIds (total 3); service/OpenSearchAdminAvailabilityFilterTest::unavailableAndRelocatedAreTermFilters; resource/admin/AdminProductResourceTest::passesTheAvailabilityFilterOfEachValueToPagedSearch |
| EP-44 | Admin product list can filter by availability | Filter available products | service/ProductAvailabilityOpenSearchTest::adminFilterTotalsAndShopperByIds (AVAILABLE total 2); service/OpenSearchAdminAvailabilityFilterTest::availableMeansNoAvailabilityValueStored |
| EP-44 | Admin product list can filter by availability | Invalid value | resource/admin/AdminProductResourceTest::rejectsInvalidAvailabilityValueAndTheUnpagedForm |
| EP-44 | Recipe mappings respect product availability | Mapped product is out of stock | admin/service/RecipeServiceTest::unavailableMappedProductIsReportedAsUnavailableInStore (UNAVAILABLE_IN_STORE, product null, message text) |
| EP-44 | Recipe mappings respect product availability | One of two candidates is unavailable | admin/service/RecipeServiceTest::oneUnavailableCandidateOfTwoLeavesMappedWithTheOther |
| EP-44 | Recipe mappings respect product availability | Mapped product was relocated | admin/service/RecipeServiceTest::relocatedMappedProductCarriesItsCurrentPlace |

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
| EP-50 | Mapped errors share one envelope | A client requests an unknown recipe | resource/mobile/MobileRecipeResourceTest::unknownRecipeAnswersWithTheSharedEnvelopeAndTheGermanMessage (404, `error` "Rezept nicht gefunden.", `status`, `path`); ::hidesUnpublishedRecipesThroughService404; resource/ApiErrorEnvelopeContractTest::notFound |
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

## EP-51 add-backend-observability

Status merged-open-human-tasks (reopened fix PR #417 added the guard `openapi/OpenApiExportTest::testClassesDoNotContributeOperations` for the requirement "endpoint not in openapi.yaml", which has no scenario of its own). Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-51 | Every response carries a request id | Valid client id is echoed | config/RequestContextFilterTest::validClientIdIsEchoed |
| EP-51 | Every response carries a request id | Missing id is generated | config/RequestContextFilterTest::missingIdIsGenerated |
| EP-51 | Every response carries a request id | Unsafe id is replaced | config/RequestContextFilterTest::unsafeIdsAreReplaced (`short`, 65 characters, space, empty), ::lineBreakInIdIsNotAccepted (tab); config/RequestIdsTest::replacesUnsafeIdsByUuid (includes CR/LF) |
| EP-51 | Every response carries a request id | Rejected requests carry the id | config/RequestContextFilterTest::rejectedAndUnknownRequestsCarryTheId (anonymous `/q/metrics` and an unknown path) |
| EP-51 | Log lines of a request carry its request id | Id visible inside a resource method | config/RequestContextFilterTest::idIsVisibleInsideResourceMethods (also the blocking variant) |
| EP-51 | Log lines of a request carry its request id | Text format shows the id | config/LoggingConfigTest::textFormatContainsRequestId (reads application.properties) |
| EP-51 | One access log line per request without personal data | Path is normalised and the query is dropped | config/PathTemplatesTest::replacesNumericSegmentsAndDropsQuery; config/RequestContextFilterTest::writesOneAccessLineWithoutQueryOrClientAddress |
| EP-51 | One access log line per request without personal data | UUID segments are replaced | config/PathTemplatesTest::replacesUuidSegments |
| EP-51 | One access log line per request without personal data | Long path is bounded | config/PathTemplatesTest::boundsLength |
| EP-51 | One access log line per request without personal data | Access line for a served request | config/RequestContextFilterTest::writesOneAccessLineWithoutQueryOrClientAddress (exactly one record, `method=GET ... status=404 durationMs=\d+`, MDC equals the response header) |
| EP-51 | One access log line per request without personal data | Probe traffic is quiet | config/RequestContextFilterTest::probeTrafficIsQuietAtInfo |
| EP-51 | Structured logging is an opt-in switch | Default stays plain text | config/LoggingConfigTest::textFormatContainsRequestId (asserts the property text `quarkus.log.console.json=${LOG_JSON:false}`, not the resolved value) |
| EP-51 | Structured logging is an opt-in switch | JSON output contains the request id | config/RequestContextJsonLogTest::accessLineIsJsonWithRequestId |
| EP-51 | Error records share the request id | Unhandled error reports the request id | resource/ErrorPolicyResourceTest::serverErrorsUseTheRequestIdAsCorrelationId (value, mocked `ErrorLogService.record` argument), ::requestIdChangesOnlyTheCorrelationIdValueNotTheBodyFieldSet (same body field set with and without `X-Request-Id`) |
| EP-51 | Error records share the request id | Mapper used outside a request | resource/admin/ApiThrowableUniqueViolationTest::correlationIdIsAUuidOutsideARequest |
| EP-51 | Metrics are exposed to operators only | Anonymous scrape is rejected | config/MetricsEndpointTest::anonymousScrapeIsRejected |
| EP-51 | Metrics are exposed to operators only | Admin scrape lists HTTP meters | config/MetricsEndpointTest::adminScrapeListsHttpAndJvmMeters |
| EP-51 | Metrics are exposed to operators only | Liveness and readiness stay anonymous | config/MetricsEndpointTest::livenessAndReadinessStayAnonymous |
| EP-51 | Domain meters have fixed low-cardinality tags | Rate-limit rejection is counted | config/MobileRateLimitFilterTest::countsRejectedRequestsPerGroup (`SimpleMeterRegistry`: first request passes, second 429, `indooro.ratelimit.rejected{group="upsell"}` is 1) |
| EP-51 | Domain meters have fixed low-cardinality tags | OpenAI outcomes are counted | admin/service/OpenAiRankingClientTest::countsOkHttpErrorIoErrorAndFallbackOutcomes |
| EP-51 | Domain meters have fixed low-cardinality tags | Gauge follows the cached probe result | config/health/DependencyGaugesTest::gaugeFollowsCachedResultAndNeverStartsAProbe |
| EP-51 | Dependency health is reported in a separate group | All dependencies up | config/health/DependencyHealthCheckTest::allUp |
| EP-51 | Dependency health is reported in a separate group | One dependency down keeps readiness unchanged | config/health/DependencyHealthCheckTest::oneDownMakesGroupDownWithDetail; config/HealthDependencyDownHttpTest::oneDownDependencyAnswersTheGroupWith503AndDoesNotTouchLiveness (HTTP 503, `opensearch.detail` unreachable, postgres/keycloak UP, liveness 200; probe results fixed through the mocked cache); config/HealthEndpointTest::liveAndReadyDoNotContainTheDependenciesGroup |
| EP-51 | Dependency health is reported in a separate group | Slow dependency times out | config/health/KeycloakProbeTest::slowAnswerTimesOutWithinTwoAndAHalfSeconds |
| EP-51 | Dependency health is reported in a separate group | Result is cached | config/health/DependencyProbeCacheTest::resultIsCachedForTtl (fake clock: calls at 0 s, 4 s, 6 s give two probe runs) |
| EP-51 | Dependency health is reported in a separate group | No secrets or addresses in the response | config/health/DependencyHealthCheckTest::noSecretOrAddressInResponseAndOpenAiConfigured; config/health/KeycloakProbeUrlTest::reachableKeycloakIsUpAndItsUrlParts_doNotAppearInTheResponse, ::unreachableKeycloakIsDownWithAFixedCodeAndNoUrl (the real `KeycloakProbe` with a realm URL as input; no host, port or realm in the group data); config/HealthEndpointTest::dependencyGroupAnswersForAdminWithAllowedKeysOnly |
| EP-51 | Dependency health is reported in a separate group | OIDC disabled | config/health/KeycloakProbeTest::disabledOidcIsUpAndDisabled; config/health/DependencyHealthCheckTest::disabledKeycloakDoesNotMakeGroupDown |
| EP-51 | Dependency health is reported in a separate group | Group checks do not leak into probes | config/HealthEndpointTest::liveAndReadyDoNotContainTheDependenciesGroup, ::aggregateHealthEndpointDoesNotListTheDependenciesGroup |

## EP-52 add-layout-publish-workflow

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-52 | Every layout publication is recorded | First publish of a draft | admin/service/StoreLayoutDraftLifecycleTest::activatingADraftOverAnActiveVersionRecordsPublish (kind, versions 4 and 3, note, actor, old version ARCHIVED, audit) |
| EP-52 | Every layout publication is recorded | Rollback | admin/service/StoreLayoutDraftLifecycleTest::activatingAnArchivedVersionRecordsRollback |
| EP-52 | Every layout publication is recorded | Save with activation is recorded | admin/service/StoreLayoutDraftLifecycleTest::saveWithActivationRecordsPublishWithChangeNoteAndDraftSaveRecordsNothing, ::legacyFirstSaveRecordsPublishWithoutPrevious |
| EP-52 | Every layout publication is recorded | Failed activation writes nothing | admin/service/StoreLayoutDraftLifecycleTest::validatorFailurePersistsNoRecord (BadRequestException, 0 records, ACTIVE unchanged) |
| EP-52 | Publishing can require that the live version is still the one the editor saw | Stale editor | admin/service/StoreLayoutDraftLifecycleTest::mismatchingExpectedActiveIdAnswers409AndWritesNothing (409 PUBLISH_BASE_CONFLICT, no record, statuses unchanged, no audit) |
| EP-52 | Publishing can require that the live version is still the one the editor saw | Matching precondition | admin/service/StoreLayoutDraftLifecycleTest::matchingExpectedIdSucceedsAndStoreWithoutActiveRowConflictsOnAnyExpectedId |
| EP-52 | Publishing can require that the live version is still the one the editor saw | Legacy call without body | admin/service/StoreLayoutDraftLifecycleTest::nullRequestAndNullFieldSkipThePreconditionAndLongNoteIsRejected |
| EP-52 | Publishing can require that the live version is still the one the editor saw | Note too long | admin/service/StoreLayoutDraftLifecycleTest::nullRequestAndNullFieldSkipThePreconditionAndLongNoteIsRejected (501 characters give BadRequestException, nothing written) |
| EP-52 | Activating the active version changes nothing | Double click | admin/service/StoreLayoutDraftLifecycleTest::activatingTheActiveVersionIsANoOp (200, activatedAt unchanged, 0 records, no audit), ::draftSaveAndNoOpActivationLeaveTheMobileLayoutUnchanged (same ETag) |
| EP-52 | The publication history can be listed | Newest first with limit | admin/service/StoreLayoutDraftLifecycleTest::listPublicationsIsNewestFirstClampedAndEmptyForNewStores |
| EP-52 | The publication history can be listed | Other store | admin/service/StoreLayoutAdminServiceScopeTest::listPublicationsIsDeniedWithoutAnyRead (repository not read); resource/admin/StoreLayoutAdminResourceRoleTest (GET publications per role); admin/service/StoreLayoutDraftLifecycleTest::listPublicationsOfUnknownStoreIsNotFound |
| EP-52 | The mobile layout reflects only the active version | Draft save does not leak | admin/service/StoreLayoutDraftLifecycleTest::draftSaveAndNoOpActivationLeaveTheMobileLayoutUnchanged |
| EP-52 | The editor shows the publication history and sends the publish precondition | Conflict message | admin-ui/tests/browser/editor-route.spec.ts "a PUBLISH_BASE_CONFLICT shows the reload hint and keeps the editor content" |
| EP-52 | The editor shows the publication history and sends the publish precondition | History panel | admin-ui/tests/browser/editor-route.spec.ts (publication list test: two rows newest first, "Veröffentlicht" / "Zurückgerollt", actor, replaced version, note, axe; request body `expectedActiveLayoutId`); admin-ui/src/editor/publications.test.ts |

## EP-56 add-admin-ui-e2e-suite

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-56 | End-to-end suite against the real backend | A UI-to-API contract break is detected | Lokal 6.3 (run `npm run test:e2e` against PostgreSQL and OpenSearch); specs exist: admin-ui/tests/e2e/store-setup.spec.ts, layout-edit.spec.ts, release.spec.ts, catalog-import.spec.ts; none has run in the cloud |
| EP-56 | End-to-end suite against the real backend | Mocked suites are unchanged | admin-ui/playwright.config.ts (`testDir: "tests/browser"`) versus playwright.e2e.config.ts (`testDir: "tests/e2e"`); configuration only, no test |
| EP-56 | Identity in the end-to-end environment | Role check is real | Lokal 6.3 (not run in the cloud): admin-ui/tests/e2e/store-setup.spec.ts "store manager is denied in the UI and by the API", release.spec.ts "store manager has no release button and the API answers 403" (written, not run) |
| EP-56 | Identity in the end-to-end environment | Missing demo access is reported | admin-ui/tests/e2e/support/global-setup.test.ts::"missing demo access stops the run before any spec with the demoAccess message" (stubbed fetch answers 403; run in the `E2E support unit tests` step of admin-e2e.yaml); Lokal 0.4 spike still exercises the real backend |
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

## EP-59 add-crowd-and-body-shadowing-simulation

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-59 | Crowd and carry shadowing are opt-in and leave all other output unchanged | Crowd absent | tools/sim-lab/tests/test_crowd_integration.py::test_no_key_gives_the_ep08_output_and_world_has_no_crowd_section (digest of recording, layout and world equals the EP-08 golden, which includes the parameter hash of the session line) |
| EP-59 | Crowd and carry shadowing are opt-in and leave all other output unchanged | Crowd does not change other draws | tools/sim-lab/tests/test_crowd_signal.py::test_crowd_on_minus_off_is_exactly_the_crowd_loss_and_no_packet_appears, ::test_difference_equals_the_crowd_loss_plus_carry_loss_term_by_term |
| EP-59 | Crowd and carry shadowing are opt-in and leave all other output unchanged | Command line overrides the file | tools/sim-lab/tests/test_crowd_integration.py::test_crowd_off_equals_the_scenario_without_the_key, ::test_command_line_profile_wins_over_the_file_profile |
| EP-59 | Agents are seeded walkers on the walkable grid | Agents stay on walkable cells | tools/sim-lab/tests/test_crowd_agents.py::test_agents_stay_on_walkable_cells_and_respect_the_speed_bound (fixture `ref`) |
| EP-59 | Agents are seeded walkers on the walkable grid | Raising the density keeps the earlier agents | tools/sim-lab/tests/test_crowd_agents.py::test_raising_the_density_keeps_the_earlier_agents_and_a_longer_run_only_extends |
| EP-59 | Agents are seeded walkers on the walkable grid | Agent count follows the density | tools/sim-lab/tests/test_crowd_agents.py::test_agent_count_follows_density_and_area (1000 cells, 3.0: 30 agents) |
| EP-59 | A body on the link adds a bounded, smooth loss | Hand-derived cases | tools/sim-lab/tests/test_crowd_vectors.py::test_case_passes (11 cases of channel/vectors/crowd-shadow.json incl. 10, 5, 0, 0, 0, 0 dB); channel/reference/test_crowd.py::CrowdVectors::test_reference_passes_every_case |
| EP-59 | A body on the link adds a bounded, smooth loss | Cap | tools/sim-lab/tests/test_crowd_vectors.py::test_case_passes (`crowd-two-on-the-link` 20 dB, `crowd-three-capped` 20 dB) |
| EP-59 | A body on the link adds a bounded, smooth loss | Blocking is correlated across beacons | tools/sim-lab/tests/test_crowd_signal.py::test_loss_is_correlated_across_aligned_beacons_but_not_for_the_ar1_term (correlation > 0.5 over 100 packets) |
| EP-59 | A body on the link adds a bounded, smooth loss | Snapshot blocking probability | tools/sim-lab/tests/test_crowd_agents.py::test_snapshot_blocking_probability_matches_the_analytic_value (4000 seeds, 4 standard errors) |
| EP-59 | Carry mode is a documented constant offset | Pocket offset | tools/sim-lab/tests/test_crowd_signal.py::test_pocket_shifts_every_packet_by_pocket_loss |
| EP-59 | Carry mode is a documented constant offset | Unknown mode | tools/sim-lab/tests/test_crowd_params.py::test_unknown_crowd_profile_and_carry_mode_name_allowed_values, ::test_cli_exit_code_2_for_out_of_range_unknown_key_and_bad_values |
| EP-59 | Every crowd parameter has a source class, a range and a reference | Parameter table | tools/sim-lab/tests/test_crowd_params.py::test_every_d5_parameter_is_registered_with_unit_range_and_class, ::test_literature_parameters_cite_sections_and_state_read_versus_snippet |
| EP-59 | Every crowd parameter has a source class, a range and a reference | Documentation drift | tools/sim-lab/tests/test_model_doc.py::test_parameter_table_matches_registry (fails with a unified diff); test_crowd_params.py::test_model_doc_lists_every_crowd_parameter_and_states_the_labels_and_limits |
| EP-59 | All crowd output is labelled simulated and its limits are declared | Provenance | tools/sim-lab/tests/test_crowd_integration.py::test_world_provenance_and_parameter_hash |
| EP-59 | All crowd output is labelled simulated and its limits are declared | Limits text | tools/sim-lab/tests/test_crowd_integration.py::test_describe_limits_names_the_crowd_limits (planar, beacon height, independence) |
| EP-59 | Channel conformance vectors cover the crowd geometry | Vectors agree | channel/reference/test_crowd.py::CrowdVectors::test_reference_passes_every_case; tools/sim-lab/tests/test_crowd_vectors.py::test_edge_and_quarter_edge_values (5 dB, 8.535534 dB); CI-Schritt: channel-model.yaml `run_vectors.py --check` |
| EP-59 | Channel conformance vectors cover the crowd geometry | Case without provenance | channel/reference/test_crowd.py::CrowdVectors::test_case_without_provenance_exits_non_zero_and_names_the_id |
| EP-59 | Channel conformance vectors cover the crowd geometry | Profile drift | tools/sim-lab/tests/test_channel_profile_drift.py::test_drift_names_a_changed_crowd_default |

## EP-60 add-beacon-placement-optimizer

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-60 | Inputs, budget and fixed beacons are validated | Budget below the number of fixed beacons | tools/sim-lab/tests/optimize/test_cli.py::test_budget_below_fixed_exits_2_and_writes_nothing (exit 2, `E_BUDGET_BELOW_FIXED`, output directory absent); tools/sim-lab/tests/optimize/test_inputs.py::test_budget_below_fixed_beacons |
| EP-60 | Inputs, budget and fixed beacons are validated | Position outside the layout | tools/sim-lab/tests/optimize/test_cli.py::test_position_outside_the_layout_exits_2 (exit 2, `E_PLAN_OUTSIDE_LAYOUT`, "minor 9"); tools/sim-lab/tests/optimize/test_inputs.py::test_position_outside_layout_names_the_minor |
| EP-60 | Inputs, budget and fixed beacons are validated | Inputs are not modified | tools/sim-lab/tests/optimize/test_cli.py::test_inputs_are_not_modified_and_only_new_files_appear (SHA-256 of layout and plan, only the output directory is new); tools/sim-lab/tests/optimize/test_inputs.py::test_input_files_are_not_modified |
| EP-60 | Inputs, budget and fixed beacons are validated | Default baseline from the planner | tools/sim-lab/tests/optimize/test_scenarios_ep60.py::test_default_baseline_is_the_planner_and_its_count_is_reported_next_to_the_budget (demo layout, planner count equals `planner_baseline`, report line and `## Budget 20`), ::test_default_baseline_count_stands_beside_every_budget_in_the_table (budget and baseline count in one table row and CSV row); tools/sim-lab/tests/optimize/test_inputs.py::test_default_baseline_comes_from_the_planner |
| EP-60 | Proposed positions come from the planner's admissible mounting positions | Every proposed beacon is a candidate | tools/sim-lab/tests/optimize/test_pipeline.py::test_every_proposed_beacon_is_a_candidate (candidateId exists, x, y and mount equal; mini layout budget 7, not the demo layout with 20) |
| EP-60 | Proposed positions come from the planner's admissible mounting positions | Planner module unavailable | tools/sim-lab/tests/optimize/test_cli.py::test_no_candidates_exits_2 (exit 2, `E_NO_CANDIDATES`); tools/sim-lab/tests/optimize/test_candidates.py::test_no_candidates_without_planner_and_csv |
| EP-60 | Proposed positions come from the planner's admissible mounting positions | Planner candidate list changes | tools/sim-lab/tests/optimize/test_candidates.py::test_demo_layout_conformance_with_the_planner (pinned count and first 10 rows, message names the changed count or rows) |
| EP-60 | Stage 1 builds a start plan from a model-only surrogate | Greedy start plan prefers the candidate that covers more cells | tools/sim-lab/tests/optimize/test_surrogate.py::test_centre_candidate_beats_dead_end_corner |
| EP-60 | Stage 1 builds a start plan from a model-only surrogate | Baseline fitted to a smaller budget | tools/sim-lab/tests/optimize/test_surrogate.py::test_baseline_fitted_trims_by_smallest_surrogate_loss (30 to 20, 10 removed, first removal has the smallest loss), ::test_baseline_fitted_extends_when_smaller_than_the_budget |
| EP-60 | Stage 1 builds a start plan from a model-only surrogate | No estimator run | tools/sim-lab/tests/optimize/test_pipeline.py::test_no_replay_stops_after_stage_one (mode note in JSON and Markdown, no "aisle-correct" in the Markdown, no replay binary) |
| EP-60 | Stage 2 searches with the real strategies on reserved design runs | Move accepted only above the minimum gain | tools/sim-lab/tests/optimize/test_search.py::test_move_below_minimum_gain_is_rejected_and_traced (0.2 pp below 0.5 pp: not accepted, trace row `accepted` false), ::test_move_above_minimum_gain_is_accepted, ::test_interval_must_exclude_zero |
| EP-60 | Stage 2 searches with the real strategies on reserved design runs | Stop at the evaluation limit | tools/sim-lab/tests/optimize/test_search.py::test_stop_at_max_evals_with_incomplete_result (exactly 10 evaluations, `complete` false); tools/sim-lab/tests/optimize/test_pipeline.py::test_two_budgets_are_independent_and_tabled (`--max-evals 5` still writes the proposal) |
| EP-60 | Stage 2 searches with the real strategies on reserved design runs | Convergence | tools/sim-lab/tests/optimize/test_search.py::test_convergence_returns_the_start_plan |
| EP-60 | Stage 2 searches with the real strategies on reserved design runs | Seed overlap is rejected | tools/sim-lab/tests/optimize/test_cli.py::test_invalid_budget_and_seed_overlap_exit_2 (seed 1001: exit 2, `E_SEED_OVERLAP`), ::test_design_seeds_must_not_overlap_the_held_out_suite; tools/sim-lab/tests/optimize/test_suites.py::test_overlapping_or_out_of_range_seed_is_rejected |
| EP-60 | Stage 2 searches with the real strategies on reserved design runs | Same walks for every plan | tools/sim-lab/tests/optimize/test_objective.py::test_same_walks_and_blind_input (one scenario/world/seed list for every plan), ::test_a_moved_beacon_keeps_its_slot_and_the_others_their_packets |
| EP-60 | The proposal is compared with reference plans on held-out runs | Gain on design runs does not carry over | tools/sim-lab/tests/optimize/test_scenarios_ep60.py::test_design_gain_does_not_carry_over_is_flagged_and_stated_beside_both_figures (design +4.0 pp, held-out +1.0 pp, fraction 0.5: JSON flag true, sentence on the line with both figures), ::test_gain_that_carries_over_sets_no_overfit_flag (control); tools/sim-lab/tests/optimize/test_heldout.py::test_overfit_flag_arithmetic |
| EP-60 | The proposal is compared with reference plans on held-out runs | Not distinguishable from the even grid | tools/sim-lab/tests/optimize/test_scenarios_ep60.py::test_interval_containing_zero_sets_flag_and_states_not_distinguishable_from_uniform_grid (interval [-0.02, 0.04]: flag and report sentence), ::test_interval_excluding_zero_does_not_say_not_distinguishable (control); tools/sim-lab/tests/optimize/test_heldout.py::test_headline_table_pairs_and_not_distinguishable |
| EP-60 | The proposal is compared with reference plans on held-out runs | Uniform grid has the budget count | tools/sim-lab/tests/optimize/test_surrogate.py::test_uniform_grid_has_exactly_the_budget_count |
| EP-60 | Several budgets give a table and never a recommendation | Two budgets | tools/sim-lab/tests/optimize/test_pipeline.py::test_two_budgets_are_independent_and_tabled (one row per budget and plan, budget 8 equals a run without budget 6); tools/sim-lab/tests/optimize/test_report.py::test_no_forbidden_words_in_any_output (empfohlen, recommended, best, Preis, price, cost) |
| EP-60 | Several budgets give a table and never a recommendation | Monotonic table is not interpreted | tools/sim-lab/tests/optimize/test_scenarios_ep60.py::test_budget_table_with_values_rising_with_the_budget_lists_values_and_sort_key_without_interpretation (held-out 30, 40, 50 percent for budgets 5, 6, 7: values and sort key listed, no knee or optimal-budget wording in Markdown, CSV, JSON); tools/sim-lab/tests/optimize/test_report.py::test_budget_table_is_listed_but_not_interpreted |
| EP-60 | Every output is labelled as a simulated proposal and lists the remaining field checks | Label in every format | tools/sim-lab/tests/optimize/test_report.py::test_label_in_every_format, ::test_every_csv_and_the_curve_carry_the_label |
| EP-60 | Every output is labelled as a simulated proposal and lists the remaining field checks | Not usable as readiness evidence | tools/sim-lab/tests/optimize/test_schema.py::test_top_level_verdict_and_evidence_fields_are_rejected (passed, recommended, evidence, verdict, ok), ::test_invalid_samples_fail |
| EP-60 | Every output is labelled as a simulated proposal and lists the remaining field checks | Remaining field checks present | tools/sim-lab/tests/optimize/test_report.py::test_field_checks_and_limits_are_imported_from_plan_evaluation (commissioning walk, mounting height and shelf material) |
| EP-60 | The proposal file is usable by the existing tools and deterministic | Proposal can be evaluated | tools/sim-lab/tests/optimize/test_report.py::test_proposal_csv_is_accepted_by_plan_eval_and_the_planner_header (`plan-eval --no-replay` returns 0) |
| EP-60 | The proposal file is usable by the existing tools and deterministic | Byte-identical rerun | tools/sim-lab/tests/optimize/test_report.py::test_byte_identical_rerun (every file, SHA-256), ::test_json_has_no_wall_clock_time_or_absolute_path |
| EP-60 | The proposal file is usable by the existing tools and deterministic | Replay failure | tools/sim-lab/tests/optimize/test_cli.py::test_replay_failure_exits_3_and_names_plan_scenario_world_seed (exit 3, plan b5-e0001, scenario, world, seed 3001) |

## EP-62 add-benchmark-report-generator

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-62 | A command renders one benchmark result as a self-contained HTML report | Valid result | tools/sim-lab/tests/htmlreport/test_cli.py::test_valid_result_twice_is_byte_identical (exit 0, byte-identical) |
| EP-62 | A command renders one benchmark result as a self-contained HTML report | Self-contained | tools/sim-lab/tests/htmlreport/test_report.py::test_self_contained (no `<script`, `http://`, `https://`, `<img`; plain and full report) |
| EP-62 | A command renders one benchmark result as a self-contained HTML report | Unknown schema | tools/sim-lab/tests/htmlreport/test_cli.py::test_unknown_schema_exit_2_without_file (exit 2, names `indooro-benchmark-result/2`, no file); tools/sim-lab/tests/htmlreport/test_load.py::test_unknown_schema_names_the_value |
| EP-62 | A command renders one benchmark result as a self-contained HTML report | Input text is escaped | tools/sim-lab/tests/htmlreport/test_report.py::test_hostile_strategy_id_only_escaped (no raw `<b>x`, only `&lt;b&gt;x&lt;/b&gt;&quot;`), ::test_hostile_title_escaped; tools/sim-lab/tests/htmlreport/test_svg.py::test_hostile_label_is_escaped |
| EP-62 | Every figure and table carries the data origin | Simulated figure keeps its label | tools/sim-lab/tests/htmlreport/test_report.py::test_every_element_has_origin_and_label (every SVG contains "SIMULATED \| corpus " and "\| smoke"); tools/sim-lab/tests/htmlreport/test_provenance.py::test_label_text_table (corpus hash prefix, suite) |
| EP-62 | Every figure and table carries the data origin | Builder without provenance | tools/sim-lab/tests/htmlreport/test_provenance.py::test_builders_refuse_without_provenance (`MissingProvenance` for figure, table and four SVG builders) |
| EP-62 | Every figure and table carries the data origin | Self-check fails on a stripped label | tools/sim-lab/tests/htmlreport/test_provenance.py::test_check_finds_removed_data_origin (table, figure, svg); tools/sim-lab/tests/htmlreport/test_cli.py::test_self_check_failure_exit_3_and_no_file |
| EP-62 | Every figure and table carries the data origin | Mixed origins | tools/sim-lab/tests/htmlreport/test_cli.py::test_mixed_origins_exit_2 (message "mixed origins", no file); tools/sim-lab/tests/htmlreport/test_report.py::test_mixed_origins_and_unknown_schema |
| EP-62 | Every figure and table carries the data origin | External result | tools/sim-lab/tests/htmlreport/test_report.py::test_external_result_has_no_simulated (banner "EXTERNAL: public dataset fixture-dataset", no "SIMULATED") |
| EP-62 | The report shows the primary metrics completely and without verdicts | Four shares together | tools/sim-lab/tests/htmlreport/test_report.py::test_four_shares_together_in_every_row (7 cells per row: strategy, family, seeds, four shares with n) |
| EP-62 | The report shows the primary metrics completely and without verdicts | Failed audit stays visible | tools/sim-lab/tests/htmlreport/test_report.py::test_failed_audit_stays_visible ("AUDIT FAILED" then "held-out"); tools/sim-lab/tests/htmlreport/test_cli.py::test_failed_audit_still_exit_0 |
| EP-62 | The report shows the primary metrics completely and without verdicts | Smoke suite | tools/sim-lab/tests/htmlreport/test_report.py::test_smoke_tuning_scoring_wording ("smoke suite: not a score"), ::test_banner |
| EP-62 | The report shows the primary metrics completely and without verdicts | No verdict wording | tools/sim-lab/tests/htmlreport/test_report.py::test_banner (sentence "It contains no pass or fail verdict", no "PASS", no "REGRESSION"; asserted on the plain report only) |
| EP-62 | Error distribution and zone figures come from kept replay files and are cross-checked | CDF from kept runs | tools/sim-lab/tests/htmlreport/test_scenarios_ep62.py::test_cdf_has_one_curve_per_strategy_and_pooled_counts_in_the_table (CLI with `--replay-dir`: one curve per strategy, pooled epoch counts equal the kept files); tools/sim-lab/tests/htmlreport/test_report.py::test_cdf_from_kept_runs; tools/sim-lab/tests/htmlreport/test_epochs.py::test_pooled_errors_equal_per_run_recomputation |
| EP-62 | Error distribution and zone figures come from kept replay files and are cross-checked | Zone with little data | tools/sim-lab/tests/htmlreport/test_report.py::test_zone_with_little_data_is_marked (regex "insufficient data (n=...)" in the report); tools/sim-lab/tests/htmlreport/test_epochs.py::test_zone_stats_and_insufficient_flag (29 epochs flagged, 30 not); tools/sim-lab/tests/htmlreport/test_tables.py::test_formatting ("insufficient data (n=12)") |
| EP-62 | Error distribution and zone figures come from kept replay files and are cross-checked | Inconsistent replay files | tools/sim-lab/tests/htmlreport/test_report.py::test_inconsistent_replay_files_exit; tools/sim-lab/tests/htmlreport/test_cli.py::test_inconsistent_replay_dir_exit_2 (exit 2, run id `smoke__demo-supermarket__...`, no file); tools/sim-lab/tests/htmlreport/test_epochs.py::test_inconsistent_metric_names_the_run |
| EP-62 | Error distribution and zone figures come from kept replay files and are cross-checked | No replay directory | tools/sim-lab/tests/htmlreport/test_report.py::test_no_replay_dir_shows_markers_and_notice (P50, P75, P90, P95, `--keep-replay`, no CDF figure) |
| EP-62 | Figures are readable without colour and every figure has its data table | Table beside figure | tools/sim-lab/tests/htmlreport/test_report.py::test_at_least_one_table_per_figure_directly_after; ::test_every_element_has_origin_and_label (`check_provenance` finds no origin problem) |
| EP-62 | Figures are readable without colour and every figure has its data table | Interval contains zero | tools/sim-lab/tests/htmlreport/test_scenarios_ep62.py::test_interval_containing_zero_row_says_no_clear_difference_and_marker_is_hollow (0.01 with [-0.02, 0.04]: row text and hollow marker, exactly the zero-containing intervals hollow); tools/sim-lab/tests/htmlreport/test_tables.py::test_no_clear_difference_rule |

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
| EP-63 | The study respects AD-2 and the positioning decision rule | Decision documents untouched | scripts/ci/test_scenario_gaps.py::StudyLeavesDecisionDocumentsAlone::test_no_commit_of_the_study_touches_decision_documents_or_code (per-commit form of the `git diff --name-only` list: no non-merge commit of the study, its checker or its OpenSpec change touches `ARCHITECTURE-DECISIONS.md`, `POSITIONING_DECISION.md` or a path under `swift/`, `backend/`, `admin-ui/`, `tools/`; skipped in a shallow checkout, extra-tests.yaml fetches full history) |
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
| EP-68 | Backend property tests use one pinned library | Property classes run with the normal test goal | scripts/ci/test_scenario_gaps.py::PropertyClassesRunWithTheNormalTestGoal (names end in `PropertyTest`, the three specified classes hold jqwik `@Property`/`@Example`, no class carries `@QuarkusTest`/container annotations, surefire has no include/exclude/skip); the run `mvn -B test -Dtest='*PropertyTest'` is the backend CI test step |
| EP-68 | Layout validation has property tests | Arbitrary JSON never causes an unexpected exception | service/LayoutDocumentValidatorPropertyTest::arbitraryJsonOnlyEverFailsWithBadRequest, ::layoutShapedJsonOnlyEverFailsWithBadRequest, ::mostlyValidLayoutOnlyEverFailsWithBadRequest |
| EP-68 | Layout validation has property tests | Valid layout is accepted unchanged | service/LayoutDocumentValidatorPropertyTest::validLayoutIsAcceptedAndNotModified |
| EP-68 | Layout validation has property tests | Single mutation is rejected | service/LayoutDocumentValidatorPropertyTest::singleMutationIsRejected |
| EP-68 | Layout validation has property tests | Element order does not change the outcome | service/LayoutDocumentValidatorPropertyTest::elementOrderDoesNotChangeTheOutcome, ::elementOrderDoesNotChangeTheOutcomeOfMostlyValidDocuments |
| EP-68 | Reachability analysis has property tests | Findings agree with an independent flood fill | admin/readiness/LayoutReachabilityAnalyzerPropertyTest::unreachableShelvesEqualIndependentFloodFill |
| EP-68 | Reachability analysis has property tests | Failure shrinks to a small layout | testsupport/JqwikFailureHandlingTest::failureReportsShrunkSampleAndSeedAndReplaysFromDatabaseAndSeed (shrunk sample `xs: [10]`, `seed = ` line) |
| EP-68 | Reachability analysis has property tests | Empty floor has no blocking finding | admin/readiness/LayoutReachabilityAnalyzerPropertyTest::emptyFloorHasNoBlockingFinding |
| EP-68 | Reachability analysis has property tests | Analysis failure is contained | admin/readiness/LayoutReachabilityAnalyzerPropertyTest::arbitraryJsonNeverThrows, ::layoutWithInjectedGarbageNeverThrows |
| EP-68 | Import parsing has property tests | Arbitrary text is parsed in bounded time | service/PdfImportServicePropertyTest::arbitraryTextParsesQuicklyWithoutDuplicateLayoutCodes, ::arbitraryUnicodeTextNeverThrows |
| EP-68 | Import parsing has property tests | Rendered items round trip | service/PdfImportServicePropertyTest::renderedItemsParseBackInOrder, ::renderedItemsWithWindowsLineEndingsParseBack, ::exportedProductsAreImportedWithTheSameLayoutCodes |
| EP-68 | Import parsing has property tests | Noise lines are ignored | service/PdfImportServicePropertyTest::linesWithoutDigitsDoNotChangeTheResult |
| EP-68 | Import parsing has property tests | Random bytes end in a known outcome | service/PdfImportServicePropertyTest::randomBytesEndInAListOrAKnownException, ::validPdfWithCutOffTailEndsInAListOrAKnownException, ::validPdfWithOneCorruptedByteEndsInAListOrAKnownException |
| EP-68 | Property failures are reproducible and become example tests | Replay of a failed property | testsupport/JqwikFailureHandlingTest::failureReportsShrunkSampleAndSeedAndReplaysFromDatabaseAndSeed (second run on the same temp database fails again with seed S; `PREVIOUS_SEED` run regenerates the same original sample) |
| EP-68 | Property failures are reproducible and become example tests | Database file stays out of the repository | scripts/ci/test_scenario_gaps.py::JqwikIsTestScopedAndPinned::test_database_file_stays_out_of_the_repository (`git check-ignore` on the configured jqwik.database path, no tracked jqwik-database file) |

## EP-69 add-swift-core-property-and-fuzz-tests

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-69 | Property runner is deterministic and replayable | Same seed gives the same cases | IndooroPropertyKitTests/PropertyRunnerTests::testSameSeedGivesSameCases, ::testDifferentNamesGiveDifferentSeeds |
| EP-69 | Property runner is deterministic and replayable | Failure names the seed | IndooroPropertyKitTests/PropertyRunnerTests::testFailureCarriesCaseIndexSeedAndStopsTheLoop |
| EP-69 | Property runner is deterministic and replayable | Replay of one seed | IndooroPropertyKitTests/PropertyRunnerTests::testReplayOfOneSeedDrawsTheSameValues, ::testIterationOverrideAndInvalidValuesFallBack |
| EP-69 | Property runner is deterministic and replayable | Existing seeded tests keep their numbers | IndooroPropertyKitTests/PropertyRunnerTests::testSplitMix64SequenceIsUnchanged (fixed sequences); the seeded navigation tests run in swift-linux.yaml |
| EP-69 | Parsers of untrusted text never trap and round-trip valid input | UUID spellings | IndooroModelsTests/UUIDNormalizerPropertyTests::testP1SpellingsIdempotenceAndArbitraryText |
| EP-69 | Parsers of untrusted text never trap and round-trip valid input | Non-ASCII digits are not markers | IndooroNavigationTests/RecordingMetadataPropertyTests::testNonASCIIDigitsAreNotMarkers, ::testP4ValidatorsAgreeWithAsciiOracle |
| EP-69 | Parsers of untrusted text never trap and round-trip valid input | Round trip with unknown lines | IndooroNavigationTests/RecordingParserPropertyTests::testP2RoundTripAndUnknownBlankCRLFLines |
| EP-69 | Parsers of untrusted text never trap and round-trip valid input | Truncated and corrupted recording | IndooroNavigationTests/RecordingParserPropertyTests::testP3MutatedRecordingsNeverTrapAndFinishInTime, ::testNestingBombThrowsOrReturns |
| EP-69 | Parsers of untrusted text never trap and round-trip valid input | Hostile identity key | IndooroModelsTests/LayoutDecodingFuzzTests::testIdentityKeyWithRandomPartsDecodesToNilOrCanonical, ::testP5MutatedFixtureValuesNeverTrapAndKeepCanonicalUUIDs |
| EP-69 | Geometry and routing invariants hold for generated input | Projection never beats a vertex | IndooroNavigationTests/SegmentProjectionPropertyTests::testG2ProjectionBoundsAndIdempotence |
| EP-69 | Geometry and routing invariants hold for generated input | Element order does not matter | IndooroNavigationTests/GraphRoutingPropertyTests::testG4GraphAndRouteDoNotDependOnElementOrder |
| EP-69 | Geometry and routing invariants hold for generated input | Symmetric route cost | IndooroNavigationTests/GraphRoutingPropertyTests::testG5SymmetryTriangleInequalityAndRouteStructure |
| EP-69 | Geometry and routing invariants hold for generated input | Tour on a layout with obstacles | IndooroNavigationTests/TourOrderPropertyTests::testG7TourOrderIsPermutationDeterministicAndNeverLongerThanNearestNeighbour |
| EP-69 | Filter invariants hold for generated input | Output stays within the input range | IndooroNavigationTests/KalmanFilterPropertyTests::testF1OutputStaysInsideInputRangeAndResetEqualsFreshFilter |
| EP-69 | Filter invariants hold for generated input | Constant input converges | IndooroNavigationTests/KalmanFilterPropertyTests::testConstantInputScenarioOfTheSpec, ::testF1ConstantInputConvergesMonotonically |
| EP-69 | Filter invariants hold for generated input | Jump needs confirmations | IndooroNavigationTests/PoseFusionPropertyTests::testSpecScenarioJumpWithDefaultConfig, ::testF2JumpNeedsExactlyTheConfiguredConfirmations |
| EP-69 | Found failures are recorded, not hidden | Known seed is replayed | IndooroNavigationTests/PropertyRegressionTests::testEntryReplaysExactlyOneCaseWithItsSeed, ::testDocumentedFailureIsAssertedBothWays, ::testCommittedRegressionFileReplaysWithItsDocumentedOutcome |
| EP-69 | Found failures are recorded, not hidden | Unknown property id | IndooroNavigationTests/PropertyRegressionTests::testUnknownPropertyIdFailsAndNamesTheId, ::testRegistryCoversTheDesignTable |
| EP-69 | Property and fuzz tests are portable, bounded and need no new dependency | Core-only manifest has no external package | partial: scripts/ci/test_scenario_gaps.py::SwiftCorePropertyTestsKeepManifestAndCountContract::test_core_only_manifest_lists_property_kit_and_has_no_external_package (reads `Package.swift` as text: `dependencies: coreOnly ? [] : ...`, `IndooroPropertyKit` and its tests in `portableTargets`, no `.package(` or `.product(`), ::test_manifest_check_flags_an_external_dependency (failing fixture); `swift package describe --type json` is not run by any test or CI step |
| EP-69 | Property and fuzz tests are portable, bounded and need no new dependency | Count guard | partial: scripts/ci/test_scenario_gaps.py::SwiftCorePropertyTestsKeepManifestAndCountContract::test_property_and_fuzz_classes_add_at_least_24_tests (static count of `func test` in the 11 classes of this change: 46, floor 24; not executed tests); swift-linux.yaml "Executed test count is at least 200" guards the executed total, not "before plus 24" |

## EP-70 add-routing-and-search-performance-benchmarks

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-70 | Performance gates use deterministic work counts and never wall-clock time | Slow runner does not fail the gate | perf/NoWallClockInGatesTest::benchmarkSourcesContainNoClockOrTimeout (structural: no clock or timeout token in any gate source, so no gate reads a time; counts are deterministic: service/route/ShoppingRouteOrderWorkBenchmarkTest::countersAreDeterministicForTheSameInput); no test runs the suite on a slowed runner |
| EP-70 | Performance gates use deterministic work counts and never wall-clock time | Time assertion is rejected | perf/NoWallClockInGatesTest::scanRejectsEveryToken (finding names file and token), ::scanRejectsNanoTimeCall, ::informationalIsTheOnlyExemptSourceBesidesTheScanItself |
| EP-70 | Performance gates use deterministic work counts and never wall-clock time | Informational timing | perf/PerfReportTest::reportCarriesLabelsRevisionAndStatusPerScenario (`informational.a.wallMillis`, note "not a gate"), ::tableMentionsTheScenariosAndTheLabel (table has no wallMillis) |
| EP-70 | Budgets are a committed file with revision, reason and bounded headroom | Measured value within the budget | perf/PerfBudgetsTest::measuredValueWithinBudgetPasses (1080 of 1000/1100 passes) |
| EP-70 | Budgets are a committed file with revision, reason and bounded headroom | Regression above the budget | perf/PerfBudgetsTest::regressionMessageNamesScenarioMetricAndNumbers (1101: scenario, metric, 1101, 1000, 1100) |
| EP-70 | Budgets are a committed file with revision, reason and bounded headroom | Unbudgeted metric | perf/PerfBudgetsTest::unbudgetedMetricFails ("no budget for tokens.compound") |
| EP-70 | Budgets are a committed file with revision, reason and bounded headroom | Inflated headroom | perf/PerfBudgetsTest::inflatedHeadroomIsRejected (max 5000, recorded 1000, 10 percent: "exceeds 1200"), ::committedFileIsValid |
| EP-70 | Budgets are a committed file with revision, reason and bounded headroom | Proposal does not touch the committed file | perf/PerfBudgetsTest::proposalHasMaxWithHeadroomAndNeverTouchesCommittedFile (committed `budgets.json` text unchanged) |
| EP-70 | Relative budgets bound the growth of work with input size | Linear growth passes | perf/PerfBudgetsTest::linearGrowthPasses (8 000 and 800 000: ratio 100) |
| EP-70 | Relative budgets bound the growth of work with input size | Super-linear growth fails | perf/PerfBudgetsTest::superLinearGrowthFailsAndNamesBothScenarios (ratio 200, both scenarios named) |
| EP-70 | Routing substrate work is counted by an optional counter without behaviour change | Counter does not change the model | admin/readiness/SpatialModelWorkBenchmarkTest::counterDoesNotChangeTheModelForEveryVectorLayout (blocked, walkable, components, entrance cells; at least 40 vector layouts), ::accessWithCounterEqualsAccessWithout |
| EP-70 | Routing substrate work is counted by an optional counter without behaviour change | Flood fill visits each walkable cell once | admin/readiness/SpatialModelWorkBenchmarkTest::floodFillVisitsEachWalkableCellOnce (`floodPops` = W, `neighbourChecks` = 4 W) |
| EP-70 | Routing substrate work is counted by an optional counter without behaviour change | Same seed, same counts | admin/readiness/SpatialModelWorkBenchmarkTest::sameSeedGivesTheCountsPinnedAsLiterals (counts of the 120 by 90 layout with the fixed seed pinned as literals, so every JVM run must reproduce the same numbers), ::sameSeedGivesSameCountsInOneJvm |
| EP-70 | Routing substrate work is counted by an optional counter without behaviour change | Accidental quadratic step | admin/readiness/SpatialModelWorkBenchmarkTest::derive100x100 / derive300x300 / derive1000x1000 gate absolute budgets, relative rules `routing.derive.floodPops.linear` and `routing.derive.footprintCells.linear` in `src/test/resources/perf/budgets.json` run in `@AfterAll`; rule logic: perf/PerfBudgetsTest::superLinearGrowthFailsAndNamesBothScenarios; no test injects a quadratic step |
| EP-70 | Search request structure is budgeted independent of the query length | Clause count does not depend on the number of words | service/SearchQueryShapeBenchmarkTest::clausesAndDepthDoNotDependOnTheNumberOfWords (1, 4, 12 words equal `clauses` and `maxDepth`); budget rules `search.queryShape.clauses.flat`, `.maxDepth.flat` |
| EP-70 | Search request structure is budgeted independent of the query length | New clause is visible | service/SearchQueryShapeBenchmarkTest::oneWord / fourWords / twelveWords gate `clauses` with `max` equal to `recorded` in `budgets.json`; mechanism: perf/PerfBudgetsTest::regressionMessageNamesScenarioMetricAndNumbers; no test adds a clause |
| EP-70 | Index token amplification and search work are budgeted on a real OpenSearch | Extra n-gram subfield | service/SearchIndexWorkBenchmarkTest::analyzeDemoCatalogue (needs OpenSearch, runs in CI) with perf/PerfBudgetsTest::unbudgetedMetricFails (a new subfield metric has no budget and fails); `search.analyze.demo` budgets only tokens.name, .parts, .prefix, .compound |
| EP-70 | Index token amplification and search work are budgeted on a real OpenSearch | Work grows faster than the catalogue | partial: relative rule `search.work.hitsTotal.linear` (10 000 over 2 000, max 5.75) exists and service/SearchIndexWorkBenchmarkTest::work2000/work10000 run it; the rule bounds result counts, not scoring work (`luceneWork` is not measured, see the next row), so a quadratic scoring change is not detected; task 4.5 (Mensch, values recorded in the cloud on 2026-12-06) stays open |
| EP-70 | Index token amplification and search work are budgeted on a real OpenSearch | Profile counters not deterministic | service/SearchIndexWorkBenchmarkTest::connect (writes the note `search.work.luceneWork` "not measured" into the report; perf/PerfReportTest::noteIsKept); `budgets.json` holds `hitsTotal` and `matches.qNN` only and the stale-budget rule (perf/PerfBudgetsTest::staleBudgetEntryFails) keeps file and code equal; README section "Lucene work is not measured" (no test reads the README) |
| EP-70 | Index token amplification and search work are budgeted on a real OpenSearch | Faster because nothing is found | perf/PerfBudgetsTest::minimumGuardsAgainstLostResults (89 below `min` 90: "below minimum"); `budgets.json` carries `min` for `hitsTotal` and `matches.qNN` of `search.work.*` |
| EP-70 | Index token amplification and search work are budgeted on a real OpenSearch | OpenSearch missing in CI | perf/PerfOpenSearchTest::unreachableInCiFails, ::failureMessageNamesThePort (port and `STORE_ISOLATION_OPENSEARCH_PORT`) |
| EP-70 | Index token amplification and search work are budgeted on a real OpenSearch | OpenSearch missing on a developer machine | perf/PerfOpenSearchTest::unreachableOnDeveloperMachineSkips (pure scenarios are separate classes) |
| EP-70 | Route order work is counted by the planner result and budgeted | Counts are deterministic | service/route/ShoppingRouteOrderWorkBenchmarkTest::countersAreDeterministicForTheSameInput (`moveEvaluations`, `cellVisits`, `totalMeters`) |
| EP-70 | Route order work is counted by the planner result and budgeted | 2-opt budget is visible | service/route/ShoppingRouteOrderWorkBenchmarkTest::moveEvaluationsStopAtTheRuleBudgetAndSaySo (60 stops, 8 checkouts, limit 100: 100 and `budgetExhausted`) |
| EP-70 | Route order work is counted by the planner result and budgeted | Fallback does no search | service/route/ShoppingRouteOrderWorkBenchmarkTest::unmeasuredFallbackDoesNoSearch (`cellVisits` and `moveEvaluations` 0 without walkable mask) |
| EP-70 | Route order work is counted by the planner result and budgeted | Route order regression | service/route/ShoppingRouteOrderWorkBenchmarkTest::routeOrder60Stops / routeOrder60Stops8Checkouts gate `cellVisits` and `moveEvaluations` against `routing.routeOrder.*` in `budgets.json` (revision 2) |
| EP-70 | Benchmark inputs are synthetic, seeded and labelled | Report labels | perf/PerfReportTest::reportCarriesLabelsRevisionAndStatusPerScenario (`origin` synthetic, `measure` work-count, `budgetRevision`, status per scenario) |
| EP-70 | Benchmark inputs are synthetic, seeded and labelled | No production claim in text | scripts/docs/check-benchmark-claims.test.mjs::"Negative control on the real perf README" (README copy plus "Throughput is 500 req/s." exits 1 with the line), ::"Probe: the committed perf README and corpus README yield 0 findings", ::"Disclaimer paragraph deleted: MISSING_MENTION"; the generated report keeps perf/PerfReportTest::reportCarriesLabelsRevisionAndStatusPerScenario (`claims` "no production numbers", table label); step `Benchmark documents` in `docs-check.yaml` |

## EP-71 add-local-dev-stack

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-71 | One command starts the local dependencies | Clean machine | Lokal 5.1 (stack.sh up needs Docker); script parts: scripts/dev/test_stack_files.py::StackScript::test_init_generates_env, ::test_status_exit_code_follows_services |
| EP-71 | One command starts the local dependencies | Service does not become ready | scripts/dev/test_stack_files.py::StackScript::test_up_timeout_names_service_and_log_command |
| EP-71 | One command starts the local dependencies | Base compose file still works alone | scripts/dev/test_stack_files.py::ComposeOverride::test_base_compose_config_valid_alone (`docker compose -f docker-compose.yml config -q` succeeds; skipped without docker), ::test_base_compose_has_no_dev_override_content (base file defines neither the override postgres service nor `STACK_PG_PORT`); the literal `git diff --stat` clause is a review check of the original change, not a test |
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

## EP-72 add-demo-store-seed

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-72 | Demo seed is opt-in and safe by default | Flag off | config/DemoStoreSeederPostgresTest::flagOffWritesNothing (no SYNTH store, region, beacon), ::bootWithDefaultFlagSeededNothing (both flags false by default); needs OpenSearch, else skipped by `Assumptions` |
| EP-72 | Demo seed is opt-in and safe by default | Prod profile without second flag | config/DemoStoreSeederPostgresTest::prodProfileWithoutSecondFlagIsRefused (`REFUSED_IN_PROD`, no store written); ::prodProfileWithoutSecondFlagLogsTheRefusalAndWritesNothing (exactly one INFO line "refused", no region, store, beacon or layout version) |
| EP-72 | Seeded data is labelled synthetic | Labels present | config/DemoStoreSeederPostgresTest::seedsLabelledCompleteGreenStoreAndIsIdempotent (name "SYNTHETISCH Demo-Markt (keine echte Filiale)", notes contain "Keine Messung"; read from the database, not through `GET /api/stores/{id}`); config/DemoSeedDataTest::shippedSeedIsSyntheticAndComplete, ::unlabelledStoreIsRejected |
| EP-72 | Seeded data is labelled synthetic | Wrong origin | config/DemoSeedDataTest::wrongOriginIsRejected (parse rejects origin `measured`); config/DemoStoreSeederPostgresTest::seedFileWithWrongOriginIsRejectedWritesNothingAndLogsOneError (seeder run on a seed file with origin `measured`: `INVALID_SEED`, exactly one ERROR line, nothing written, no audit rows) |
| EP-72 | Seeding is idempotent and never overwrites | Second start | config/DemoStoreSeederPostgresTest::seedsLabelledCompleteGreenStoreAndIsIdempotent (second run `ALREADY_COMPLETE`, audit, layout version, beacon and product counts equal), ::partialStoreIsCompletedOnNextRun; config/DemoStoreSeederStartupPostgresTest::startUpHookSeededRegionStoreBeaconsAndLayout |
| EP-72 | Seeding is idempotent and never overwrites | Foreign store with same code | config/DemoStoreSeederPostgresTest::foreignStoreWithSameCodeIsLeftUntouched (`FOREIGN_DATA`, name "Echter Markt", no layout, no beacon); ::foreignStoreWithSameCodeLogsAWarningNamingTheStore (exactly one WARN naming the store code and "left untouched") |
| EP-72 | Seeded store is complete and valid | Readiness green | config/DemoStoreSeederPostgresTest::seedsLabelledCompleteGreenStoreAndIsIdempotent (`ReadinessReport` status GREEN, no findings, 4 layout beacons with identity) |
| EP-72 | Seeded store is complete and valid | Customer visibility and search | config/DemoStoreSeederPostgresTest::seedsLabelledCompleteGreenStoreAndIsIdempotent (`listStores` contains the store, search "Vollmilch" returns "Frische Vollmilch 1L" at 210/1/1/1; service level, not HTTP) |
| EP-72 | Seed data matches the pilot demo kit | Drift detected | config/DemoSeedKitDriftTest::layoutEqualsKitAfterLabelSubstitution, ::productsEqualKit, ::beaconsEqualKitAfterCodeSubstitution (failure text names `demo/layout.json` or `demo/products.csv` and the kit file) |

## EP-73 add-store-entrance-detection

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-73 | iOS applies store lookup results to the layout | Beacon of a new store | Lokal 3.2, 3.4 (BeaconManager `applyDetectedStore`, layout load and tab switch, macOS/Xcode); decision part: IndooroNavigationTests/StoreEntryTrackerTests::testSwitchAfterSilenceOfCurrentStore |
| EP-73 | iOS applies store lookup results to the layout | Single weak reading | partial: IndooroNavigationTests/StoreEntryTrackerTests::testSingleWeakReadingNeverActivates (decision none, no current store); "no layout loaded, detected store empty" is BeaconManager wiring, Lokal 3.2, 3.4 |
| EP-73 | iOS applies store lookup results to the layout | Unknown beacon | partial: IndooroPositioningTests/StoreDetectionServiceTests::testNotFoundStartsCooldownForSameBeacon (no second lookup within 15 s, lookup again after 16 s, notFound event); clearing `detectedStore` is BeaconManager wiring, Lokal 3.2 |
| EP-73 | iOS confirms store entry before activating a store | Three readings confirm | IndooroNavigationTests/StoreEntryTrackerTests::testThreeReadingsConfirmExactlyOnce |
| EP-73 | iOS confirms store entry before activating a store | Readings too far apart | IndooroNavigationTests/StoreEntryTrackerTests::testReadingsEightSecondsApartDoNotConfirm |
| EP-73 | iOS confirms store entry before activating a store | Readings too weak | IndooroNavigationTests/StoreEntryTrackerTests::testWeakReadingsDoNotConfirm |
| EP-73 | Entry decision never guesses between stores | Two stores heard equally | IndooroNavigationTests/StoreEntryTrackerTests::testTwoStoresHeardEquallyGiveNone, ::testExactlyEqualScoresNeverPickAStore |
| EP-73 | Entry decision never guesses between stores | Switch after silence | IndooroNavigationTests/StoreEntryTrackerTests::testSwitchAfterSilenceOfCurrentStore |
| EP-73 | Entry decision never guesses between stores | Neighbour store while still in store A | IndooroNavigationTests/StoreEntryTrackerTests::testNeighbourWhileCurrentIsFreshGivesNone, ::testSwitchWhenCandidateLeadsByMargin |
| EP-73 | Leaving is reported after silence | Store beacons no longer heard | IndooroNavigationTests/StoreEntryTrackerTests::testLeftAfterSilenceThenNone |
| EP-73 | Manual store choice is not overridden by detection | Pinned store and another entrance | IndooroNavigationTests/StoreEntryTrackerTests::testPinnedStoreGivesSuggestedOnce, ::testPinnedStoreIsNeverLeftOrSwitched (layout of A stays: tracker keeps `currentStoreId`) |
| EP-73 | Store entry detection keeps data in memory only | App restart | IndooroNavigationTests/StoreEntryTrackerTests::testFreshTrackerHasNoMemoryOfEarlierRuns (tracker and mapping are in memory only; BeaconManager holds them without persistence, Lokal 3.1) |

## EP-83 wire-generated-store-families-into-benchmark-corpus

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-83 | Generated store families are committed corpus data that reproduce byte for byte | Reproduction | tools/sim-lab/tests/bench/test_corpus_families.py::test_committed_families_audit_and_verify (marker `corpus`; `verify_families` on the committed files), tools/sim-lab/tests/bench/test_families.py::test_build_is_deterministic_and_writes_the_documented_files |
| EP-83 | Generated store families are committed corpus data that reproduce byte for byte | Archetype file changed | tools/sim-lab/tests/bench/test_families.py::test_verify_exits_5_when_one_archetype_value_is_edited_without_rebuilding (one value `blockLengthM` of the discounter archetype changed in a copied archetype directory, committed outputs untouched: `verify_families` raises exit 5 naming a differing file); ::test_verify_passes_and_exits_5_after_one_changed_byte and ::test_cli_exit_codes (changed committed output file) |
| EP-83 | Generated store families are committed corpus data that reproduce byte for byte | No silent overwrite | tools/sim-lab/tests/bench/test_families.py::test_build_refuses_to_overwrite_without_force, ::test_cli_exit_codes (exit 2) |
| EP-83 | Generated store families are committed corpus data that reproduce byte for byte | Planner target not reached | tools/sim-lab/tests/bench/test_families.py::test_planner_exit_2_is_accepted_and_recorded (`planTargetReached` false, coverage 71.4) |
| EP-83 | The store-families suite is held out from tuning by structure | Shared layout id | tools/sim-lab/tests/bench/test_corpus_families.py::test_shared_layout_id_fails_and_is_named |
| EP-83 | The store-families suite is held out from tuning by structure | Too close to a tuning layout | tools/sim-lab/tests/bench/test_families.py::test_near_existing_candidate_is_skipped_with_reason (NEAR_EXISTING, nearest distance), tools/sim-lab/tests/bench/test_corpus_families.py::test_distance_to_a_tuning_layout_below_the_minimum_fails |
| EP-83 | The store-families suite is held out from tuning by structure | Shared seed | tools/sim-lab/tests/bench/test_corpus_families.py::test_shared_seed_fails_and_is_listed |
| EP-83 | Scenario applicability is explicit | Unexplained generation failure | tools/sim-lab/tests/bench/test_families.py::test_unexplained_generation_error_exits_3_and_names_layout_and_scenario |
| EP-83 | Scenario applicability is explicit | Contradicting reason | tools/sim-lab/tests/bench/test_families.py::test_contradicting_reason_exits_3; tools/sim-lab/tests/bench/test_corpus_families.py::test_exclusion_contradicting_the_layout_fails_the_check |
| EP-83 | Scenario applicability is explicit | Too few scenarios | tools/sim-lab/tests/bench/test_families.py::test_too_few_scenarios_is_skipped_and_recorded |
| EP-83 | Adding the suite leaves the existing suites unchanged | Edited existing section | tools/sim-lab/tests/bench/test_corpus_families.py::test_existing_suites_unchanged (names the section), ::test_pinned_copy_detects_an_edited_section |
| EP-83 | Adding the suite leaves the existing suites unchanged | Baseline after the edit | tools/sim-lab/tests/bench/test_regression.py::test_stale_corpus_hash_exits_5_and_names_both_hashes, ::test_changed_plan_file_changes_the_corpus_hash_and_check_exits_5; tools/sim-lab/tests/bench/test_corpus_families.py::test_committed_corpus_hash_changes_with_one_family_plan_byte |
| EP-83 | Results are reported per archetype and gated like the scoring suite | Two archetypes in the report | tools/sim-lab/tests/bench/test_report.py::test_report_has_one_row_group_per_archetype_with_worst_store, ::test_report_names_the_worst_archetype_next_to_the_worst_family |
| EP-83 | Results are reported per archetype and gated like the scoring suite | Single-store stratum | tools/sim-lab/tests/bench/test_regression.py::test_single_store_stratum_is_reported_but_not_gated |
| EP-83 | Results are reported per archetype and gated like the scoring suite | Regression in the suite | tools/sim-lab/tests/bench/test_regression.py::test_regression_in_a_multi_store_stratum_exits_4 (names strategy, archetype and metric) |
| EP-83 | The suite runs with the scoring schedule, not on every pull request | Pull request without label | CI-Schritt: `.github/workflows/benchmark.yaml` job condition (scoring and store-families only on schedule, dispatch or label `run-benchmark`); workflow, no test |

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

## EP-92 make-backend-tests-port-safe

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-92 | Backend tests start their HTTP server on a random port | Port 8081 is occupied | Lokal 6.1 (listener on 8081 plus single-class runs, open); partial in the suite: config/TestPortConfigTest::serverRunsOnABoundRandomPort asserts the bound test port is > 0 and not 8081, no test occupies 8081 |
| EP-92 | Backend tests start their HTTP server on a random port | Two runs at the same time | Lokal 6.2 (two concurrent Maven runs, open) |
| EP-92 | Backend tests start their HTTP server on a random port | Server runs on a bound random port | config/TestPortConfigTest::serverRunsOnABoundRandomPort |
| EP-92 | Stub servers in tests use a free port chosen at run time | Free port is usable | testsupport/TestPortsTest::freePortIsInRangeAndBindableTwiceInARow |
| EP-92 | Stub servers in tests use a free port chosen at run time | Stub test with a busy former port | Lokal 6.1 (open); partial in the suite: admin/service/OpenAiRankingClientTimeoutTest takes `STUB_PORT` from `TestPorts.sharedFreePort`, no test occupies 18761 |
| EP-92 | Stub servers in tests use a free port chosen at run time | Guard rejects a fixed stub port | scripts/ci/test_check_backend_test_ports.py::FixedPortsTest::test_stub_port_constant_fails (finding names the file), ::MainExitCodeOnDirtyTreeTest::test_fixed_stub_port_exits_1_and_names_the_file (exit code 1 of `main`) |
| EP-92 | One rule resolves the OpenSearch port of every test class | Only the CI variable is set | testsupport/TestPortsTest::onlyCiVariableGivesItsValue; the six classes call `TestPorts.configuredOpenSearchPort()` (grep) |
| EP-92 | One rule resolves the OpenSearch port of every test class | Specific variable wins | testsupport/TestPortsTest::specificVariableWins |
| EP-92 | One rule resolves the OpenSearch port of every test class | Nothing set | testsupport/TestPortsTest::defaultsTo9201WhenNothingOrBlankIsSet, ::blankSpecificVariableFallsThroughToCiVariable |
| EP-92 | One rule resolves the OpenSearch port of every test class | Invalid value | testsupport/TestPortsTest::invalidValuesNameTheVariable |
| EP-92 | One rule resolves the OpenSearch port of every test class | Existing resolver tests stay valid | service/SearchQualityDataTest (unchanged, delegates to `TestPorts`) |
| EP-92 | The Maven wrapper of the backend is executable in git | Fresh checkout | scripts/ci/test_check_backend_test_ports.py::MainTest::test_mvnw_is_executable_and_runs (`os.access` X_OK and `./mvnw -v` exits 0 printing "Maven home"; skipped when the Maven distribution is neither cached nor downloadable), ::test_real_repository_is_clean (git mode 100755) |
| EP-92 | The Maven wrapper of the backend is executable in git | Mode regression is caught | scripts/ci/test_check_backend_test_ports.py::MvnwModeTest::test_non_executable_fails_and_names_file |
| EP-92 | A guard keeps the port rules in CI | Repository is clean | scripts/ci/test_check_backend_test_ports.py::MainTest::test_real_repository_is_clean |
| EP-92 | A guard keeps the port rules in CI | Property removed | scripts/ci/test_check_backend_test_ports.py::TestPortPropertyTest::test_absent_fails, ::test_commented_out_fails (finding), ::MainExitCodeOnDirtyTreeTest::test_removed_test_port_property_exits_1_and_reports_it, ::test_commented_out_test_port_property_exits_1 (exit code 1 of `main`) |
| EP-92 | A guard keeps the port rules in CI | Allow-listed default | scripts/ci/test_check_backend_test_ports.py::FixedPortsTest::test_allow_list_entry_passes |

## EP-95 fix-ops-script-test-discovery

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-95 | Ops script tests load under both discovery forms | Tests directory form | CI-Schritt: `.github/workflows/ci.yaml` step "Test ops scripts (tests directory form)" runs `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'`; the six test modules insert `scripts/ops` into `sys.path` (test_backup_postgres.py and five more) |
| EP-95 | Ops script tests load under both discovery forms | Both forms agree | scripts/ops/tests/test_discovery.py::DiscoveryFormsTest::test_both_discovery_forms_report_the_same_test_count (counts the tests of `discover scripts/ops` and `discover -s scripts/ops/tests -p test_*.py` from the repository root in separate interpreters without running them, counts equal and above 0); both forms also run as separate CI steps |
| EP-95 | Ops script tests load under both discovery forms | New test module with a bare import | CI-Schritt: the tests directory step fails with `ModuleNotFoundError` for a module without the bootstrap (behaviour of the step, no test) |
| EP-95 | Compose files carry no obsolete version key | Obsolete key present | scripts/ops/tests/test_safety.py::ScriptSafetyTest::test_compose_files_have_no_version_key (fails per file and line, scans a non-vacuous file list) |
| EP-95 | Compose files carry no obsolete version key | No warning | scripts/ops/tests/test_discovery.py::ComposeObsoleteWarningTest::test_compose_config_prints_no_obsolete_warning (runs `docker compose -f docker-compose.yml config --no-interpolate -q`, exit 0, no `is obsolete` in stdout or stderr; skipped when Docker Compose v2 is missing); scripts/ops/tests/test_safety.py::ScriptSafetyTest::test_compose_files_have_no_version_key (the cause) |

## EP-96 improve-search-compound-query-matching

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-96 | Compound query terms must match all of their parts | One part is not enough | service/CompoundQueryScenarioRankingTest::onePartIsNotEnoughProductWithBothPartsIsWithinTheFirstThree (real OpenSearch index with distractors: "S-BUDGET Joghurt Erdbeer 500g" is in the top 3 for "Erdbeerjoghurt" and ranks before the Joghurt-only and Erdbeeren-only products; skipped without OpenSearch on localhost, fails instead of skipping when `CI=true`); service/OpenSearchSearchQueryTest::splitCompoundTermReplacesClause6cByAnAllPartsBool (query shape) |
| EP-96 | Compound query terms must match all of their parts | Order of the parts does not matter | service/CompoundQueryScenarioRankingTest::orderOfThePartsDoesNotMatterProductIsWithinTheFirstThree ("Vollmilchschokolade" finds "Schokolade Vollmilch 100g" within the top 3 on a real OpenSearch index; skipped without OpenSearch, fails when `CI=true`); service/OpenSearchSearchQueryTest::mixedQueryGivesOneUnitPerPartAndPerUnsplitTerm, service/CompoundQuerySplitterTest::splitsTheCuratedCompoundsIntoTheirParts |
| EP-96 | Compound query terms must match all of their parts | Query without a splittable term is unchanged | service/OpenSearchSearchQueryTest::queryWithoutSplittableTermKeepsTheSingleCompoundMatch (boost 2, `milch 1l`) |
| EP-96 | Compound query terms must match all of their parts | Term only partly covered by the word list | service/OpenSearchSearchQueryTest::termOnlyPartlyCoveredByTheListIsNotSplit; service/CompoundQuerySplitterTest::doesNotSplitWhatTheListCannotCoverCompletely |
| EP-96 | Compound query terms must match all of their parts | Old index without the subfield | service/OpenSearchSearchQueryTest::oldIndexWithoutCompoundSubfieldHasNoCompoundClauseForASplitTerm |
| EP-96 | Compound query terms must match all of their parts | Splitter failure | service/CompoundQuerySplitterFailureLogTest::unreadableWordListLogsExactlyOneWarningAndTheSearchUsesTheSingleCompoundMatch (exactly one WARNING record containing "Kompositaliste nicht lesbar" and the cause, search succeeds with the single `name.compound` match of boost 2); service/CompoundQuerySplitterTest::loadWordsFailsOpenWithTheEmptySet; service/OpenSearchSearchQueryTest::throwingSplitterFallsBackToClause6cAndTheSearchSucceeds |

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

## EP-99 fix-pdf-export-long-product-ids

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-99 | Exported Belegplan keeps product ids readable up to the largest Integer | Ten-digit id is exported next to its name | service/PdfExportServiceIdColumnTest::idsOfSevenToTenDigitsStaySeparateFromTheName (parameter 2147483647, line `B1-P1 2147483647 Milch 310/1/1/1`) |
| EP-99 | Exported Belegplan keeps product ids readable up to the largest Integer | Eight-digit id does not touch the name | service/PdfExportServiceIdColumnTest::reportedCounterexampleKeepsIdAndName |
| EP-99 | Exported Belegplan keeps product ids readable up to the largest Integer | Widest importable layout code stays on the page | service/PdfExportServiceIdColumnTest::widestImportableLayoutCodeEndsOnThePage |
| EP-99 | Exported Belegplan keeps product ids readable up to the largest Integer | Column geometry keeps a gap for the widest id | service/PdfExportServiceIdColumnTest::idColumnLeavesAGapForTheLongestInteger |
| EP-99 | PDF import accepts product ids of up to ten digits | Largest Integer id is imported | service/PdfImportServiceBoundsTest::lineParserAcceptsTheLargestIntegerId |
| EP-99 | PDF import accepts product ids of up to ten digits | Ten-digit id above Integer.MAX_VALUE keeps the item | service/PdfImportServiceBoundsTest::lineParserKeepsItemWithNullIdWhenTenDigitIdOverflowsInteger |
| EP-99 | PDF import accepts product ids of up to ten digits | Eleven-digit id is not an item line | service/PdfImportServiceBoundsTest::lineParserRejectsElevenDigitId; ::longDigitLineIsRejectedFastWithoutMatches (bounded time) |
| EP-99 | PDF import accepts product ids of up to ten digits | Export and import round trip over the whole id range | service/PdfImportServicePropertyTest::exportedProductsAreImportedWithTheSameLayoutCodes (ids 1..Integer.MAX_VALUE, compares layout codes, ids and names), ::exportedEightDigitIdIsImported, ::exportedLargestIdIsImported |

## EP-100 split-admin-ui-bundle-by-route

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-100 | Route modules are loaded on demand | Entry chunk holds no page code | admin-ui/src/mainLazyRoutes.test.ts "main.tsx imports none of the twelve pages statically and declares each as a lazy dynamic import" (source of the entry module: none of the twelve page modules is a static import, each is `lazy(() => import("./<Page>"))`; the manifest view of a build is the CI step `npm run check:bundle`); admin-ui/tests/browser/lazy-routes.spec.ts "the Suspense fallback is an accessible status region while a route chunk loads" (separate `assets/BeaconsPage-*.js` request) |
| EP-100 | Route modules are loaded on demand | Deep link to a lazy route | admin-ui/tests/browser/lazy-routes.spec.ts "deep link to the lazy route beacons renders one heading and no console errors" (also products, store detail; one `h1`, fallback gone), "the Suspense fallback is an accessible status region while a route chunk loads" (fallback "Seite wird geladen" shown while the chunk is held) |
| EP-100 | Initial JavaScript budget only goes down | Entry chunk grows | admin-ui/src/bundleGateCli.test.ts "exceeding a raw limit names the metric, size and limit and exits 1"; admin-ui/src/bundleGate.test.ts "initialJS and totalJS violations name the metric" |
| EP-100 | Initial JavaScript budget only goes down | Budget file is edited upwards | admin-ui/src/bundleGateCli.test.ts "bundle-budget.json pins the committed initialJS values 300000 raw and 100000 gzip: a raise fails here until a TD-id is cited" (any raise, also below the older caps, fails this test, so the pull request has to edit it and the reviewer sees it; the human review rule "TD-id required" itself is a review step, not testable), "bundle-budget.json guard (D-14): initialJS stays at or below 300000 raw and is never raised" |
| EP-100 | Lazy chunks and routes have their own limits | One route grows | admin-ui/src/bundleGateCli.test.ts "a route above its own committed limit exits 1 and names the route" (the CLI against the committed `routeJS.routes` entry of `src/Dashboard.tsx`: exit 1, stderr `routeJS.raw: <size> exceeds budget <limit> bytes (route src/Dashboard.tsx)`); admin-ui/src/bundleGate.test.ts "committed routeJS: every route exactly at its limit passes, ProductsPage one byte above fails with the exact message", "routeJS.routes: an own entry overrides the ceiling, 7001 fails with the exact message, 7000 passes"; admin-ui/src/bundleGateCli.test.ts "bundle-budget.json pins the routeJS ceiling at 405000 raw and 135000 gzip" (EP-142; the measurement of the real build is the CI-Schritt `npm run check:bundle`, the scenario GIVEN is a build that exceeds the limit, which the fixtures supply) |
| EP-100 | Lazy chunks and routes have their own limits | Shared lazy chunk | admin-ui/src/bundleGate.test.ts "routeJS: initial set + page chunk + its static imports, shared chunk counted once per route, other page not counted" |
| EP-100 | Total JavaScript and CSS budgets follow decision D-14 | Split build passes | CI-Schritt: `.github/workflows/ci.yaml` job `backend-test` step "Test and build admin UI into backend resources" runs `npm run check:bundle` (exit 1 on a limit violation); the budgets 805000/275000 and 120000/20000 are in `admin-ui/scripts/bundle-budget.json`; no test builds the app |
| EP-100 | Total JavaScript and CSS budgets follow decision D-14 | Large lazy chunk | admin-ui/src/bundleGate.test.ts "a lazy chunk above the warning size warns but does not fail the gate" (names `assets/shared.js`, exit code 0) |
| EP-100 | Gate logic is unit tested | Synthetic manifest | admin-ui/src/bundleGate.test.ts "synthetic manifest: initial, route, chunk and total equal the hand-computed numbers"; admin-ui/src/bundleGateCli.test.ts "small fixture: initialJS is the entry and its static imports, totalJS is every js file once, css separate" |

## EP-101 evaluate-continuous-truth-in-positioning-lab

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-101 | Continuous truth of simulated and external recordings is imported as a truth track | Simulated walk with continuous truth only | tools/beacon-lab/src/data/continuousTruthImport.test.ts "simulated: 21 continuous lines become a track, 0 references, info issue" |
| EP-101 | Continuous truth of simulated and external recordings is imported as a truth track | Markers are not inflated by the track | tools/beacon-lab/src/data/continuousTruthImport.test.ts "60 continuous + 2 marker lines: 2 references, 60 track points" |
| EP-101 | Continuous truth of simulated and external recordings is imported as a truth track | Measured recording with continuous lines | tools/beacon-lab/src/data/continuousTruthImport.test.ts "measured: track dropped, warning continuous-truth-ignored"; tools/beacon-lab/src/positioning/reference.test.ts "usableContinuousTruth (origin gate)" real, synthetic and unknown runs never use it |
| EP-101 | Continuous truth of simulated and external recordings is imported as a truth track | Recording without session line | tools/beacon-lab/src/data/continuousTruthImport.test.ts "no session line: dropped, continuous-truth-ignored" (also "/2 recording" and "session without origin") |
| EP-101 | Continuous truth of simulated and external recordings is imported as a truth track | Truth line without kind | tools/beacon-lab/src/data/continuousTruthImport.test.ts "truth line without kind is a marker, not a track point", "recordingTruth: truth line without kind is a marker (continuous false)" |
| EP-101 | Truth at an estimate time follows one shared interpolation rule | Midpoint of a segment | tools/beacon-lab/src/positioning/reference.test.ts "trackTruthAt: interpolates linearly inside the range, both ends included"; tools/beacon-lab/src/positioning/truthVectors.test.ts (vector cases) |
| EP-101 | Truth at an estimate time follows one shared interpolation rule | Outside the track | tools/beacon-lab/src/positioning/reference.test.ts "is absent outside the range (no extrapolation, no clamping)" |
| EP-101 | Truth at an estimate time follows one shared interpolation rule | Track takes precedence inside its range | tools/beacon-lab/src/positioning/reference.test.ts "makeTruthResolver with a continuous track: track takes precedence over a marker inside its range, whatever the matching" |
| EP-101 | Truth at an estimate time follows one shared interpolation rule | Marker rules outside the range | tools/beacon-lab/src/positioning/reference.test.ts "outside the range the marker rules apply unchanged" |
| EP-101 | Truth at an estimate time follows one shared interpolation rule | Shared vectors | tools/beacon-lab/src/positioning/truthVectors.test.ts (TypeScript); recording/conformance/test_conformance.py (Python); IndooroReplayTests/TruthTrackTests (Swift, run in swift-linux.yaml, path filter includes `recording/schema/truth-at-time-vectors.json`) |
| EP-101 | Evaluation of a simulated recording computes error metrics and keeps its origin | Headless evaluation of a simulated recording | tools/beacon-lab/src/cli/main.test.ts "runCli: simulated recording ... default run: error metrics exist, origin simulated, reference continuous-track" (epochsWithTruth > 0, finite median, `cli.resolved`, `reference.source`) |
| EP-101 | Evaluation of a simulated recording computes error metrics and keeps its origin | Gate on a simulated run | tools/beacon-lab/src/cli/main.test.ts "--max-median 100: gate evaluated with the computed median, exit 0" |
| EP-101 | Evaluation of a simulated recording computes error metrics and keeps its origin | Origin override cannot launder simulator truth | tools/beacon-lab/src/cli/main.test.ts "--origin real: the track is not used, epochsWithTruth 0, warning, origin real" |
| EP-101 | Evaluation of a simulated recording computes error metrics and keeps its origin | Unchanged output without a track | tools/beacon-lab/src/cli/main.test.ts "output without a track has no reference key anywhere (golden stays byte-identical)" ; tools/beacon-lab/src/cli/golden.test.ts "weighted-centroid on the synthetic sample matches samples/cli/expected-weighted-centroid.json" |
| EP-101 | Evaluation of a simulated recording computes error metrics and keeps its origin | Figures stay labelled in the browser | tools/beacon-lab/e2e/continuous-truth.spec.ts "Import des simulierten Beispiels, Auswertung zeigt Fehlerkennzahlen mit SIMULIERT" (run card and provenance bar; Playwright job of beacon-lab.yaml) |
| EP-101 | Lab figures on continuous truth are not benchmark figures | Warning text present | tools/beacon-lab/src/positioning/pipeline.test.ts "computes error metrics from the track although there are no references" (warnings hold "keine Benchmark-Kennzahlen" and the simulator-truth text); tools/beacon-lab/src/cli/main.test.ts default run test |

## EP-102 add-swift-spatial-conformance-runner

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-102 | The Swift graph build is checked against the shared spatial vectors | Wall splits the floor | IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors (case `wall-splits-floor-two-components` among all compared cases) |
| EP-102 | The Swift graph build is checked against the shared spatial vectors | Fractional grid size | IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors (case `fractional-grid-5-7x4-2`) |
| EP-102 | The Swift graph build is checked against the shared spatial vectors | Grid below one cell | IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors (case `degenerate-grid`, not in the skip set) |
| EP-102 | The Swift graph build is checked against the shared spatial vectors | Rotated footprint | IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors (footprints.json rotation cases compared; the two boundary cases are skipped with the exact skip-set assertion) |
| EP-102 | The Swift graph build is checked against the shared spatial vectors | One run reports all differences | IndooroNavigationTests/SpatialGridVectorTests::testOneRunReportsAllDifferingCases (file, case id and field per failure) |
| EP-102 | The vectors are found or the test fails | Directory missing | IndooroNavigationTests/SpatialVectorFilesTests::testEmptyOverrideDirectoryFailsAndNamesThePath, ::testMissingOverrideDirectoryDoesNotFallBackToFilePath; IndooroNavigationTests/SpatialGridVectorTests::testMissingVectorsDirectoryFailsThroughTheHelper |
| EP-102 | The vectors are found or the test fails | Default location on Linux | IndooroNavigationTests/SpatialVectorFilesTests::testDefaultLocationFindsTheRepositoryVectors; IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors (`compared` at least `minimumCompared`) |
| EP-102 | The vectors are found or the test fails | Access-cell runner uses the same locator | IndooroNavigationTests/SpatialAccessVectorTests::testMissingVectorsDirectoryMakesTheAccessRunnerFail (the runner path `locateCases`, which `testAccessCellsMatchTheConformanceVectors` uses, is driven with a missing directory: it returns a failure message naming the directory and no cases, which the runner reports with `XCTFail`, not a skip; with the real locator it finds the cases), IndooroNavigationTests/SpatialVectorFilesTests::testMissingOverrideDirectoryDoesNotFallBackToFilePath |
| EP-102 | Known divergences are explicit and cannot go stale | Listed divergence still differs | IndooroNavigationTests/SpatialGridVectorTests::testListedDivergenceThatStillDiffersPasses (committed table: `blocking-types-6x3` in the exact skip set) |
| EP-102 | Known divergences are explicit and cannot go stale | Divergence fixed | IndooroNavigationTests/SpatialGridVectorTests::testStaleDivergenceEntryFails ("stale divergence entry ... remove the entry") |
| EP-102 | Known divergences are explicit and cannot go stale | Unlisted mismatch | IndooroNavigationTests/SpatialGridVectorTests::testOneRunReportsAllDifferingCases (unlisted differing cases fail), ::testUndecodableLayoutOfAnUnflaggedListedCaseFails |
| EP-102 | The coverage of the Swift runner is stated | Coverage line | IndooroNavigationTests/SpatialGridVectorTests::testCoverageLineStatesCountSkipsAndFieldsSwiftDoesNotDerive (asserts the text built by `coverageLine`, which the grid test prints: `SPATIAL grid vectors compared=<n>`, the skipped list and `notDerivableInSwift=[entrances, aisles, aisleAt]`); the stdout capture itself is not asserted |
| EP-102 | Vector changes start the Swift Linux job | Vector-only pull request | CI-Schritt: `.github/workflows/swift-linux.yaml` lists `spatial/vectors/**` in `paths` of `pull_request` and `push`; workflow, no test |

## EP-103 stabilize-beacon-lab-tests-under-load

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-103 | Lab test suite stays green under parallel machine load | Two suites run at the same time | partial: `npm run test:load` (tools/beacon-lab/scripts/test-load.mjs) is the check and ran green three times by hand (task 5.2, PR #423); no test asserts it and no workflow runs it (`beacon-lab.yaml` runs `npm test` once) |
| EP-103 | Lab test suite stays green under parallel machine load | Slow test declares its timeout | tools/beacon-lab/src/test/slowTestsScript.test.ts "exits 1 and names a slow test without an explicit timeout" (runs `tsx scripts/slow-tests.mjs` on a synthetic report: exit 1, "1 test(s) over 1000 ms alone without an explicit timeout", the test title listed) and "exits 0 when the slow test declares its timeout"; tools/beacon-lab/src/test/slowAudit.test.ts "reports a missing timeout", "sees a numeric last argument", "sees a timeout option", "divides the measured duration by the load factor" (helpers); no workflow runs `npm run test:slow` |
| EP-103 | Lab test suite stays green under parallel machine load | Idle machine keeps the base limit | tools/beacon-lab/src/test/perfBudget.test.ts "returns the base on an idle machine" (3000) |
| EP-103 | Lab test suite stays green under parallel machine load | Busy machine scales the limit within bounds | tools/beacon-lab/src/test/perfBudget.test.ts "returns 3 times the base at factor 3" (6000), "is clamped at 5 times the base for factor 20 and 100" (10000) |
| EP-103 | Lab test suite stays green under parallel machine load | Real regression still fails | tools/beacon-lab/src/test/perfBudget.test.ts "still fails a real regression: ten times the alone duration of the 200k CSV import (19 000 ms)" |
| EP-103 | Lab test suite stays green under parallel machine load | Slack never exceeds five times the base | tools/beacon-lab/src/test/perfBudget.test.ts "never exceeds 5 * base and never goes below base", "clamps at 5" |

## EP-115 extract-search-quality-availability-decision

Status merged-open-human-tasks. Quelle: Test gelesen, CI-Lauf `backend-test` 146274906320 von PR #486.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-115 | OpenSearch integration tests skip locally and fail in CI when the service is missing | OpenSearch reachable | testsupport/OpenSearchAvailabilityTest::reachableRunsWithAnyCiValue, ::requireReturnsForRunDecision |
| EP-115 | OpenSearch integration tests skip locally and fail in CI when the service is missing | OpenSearch unreachable on a developer machine | testsupport/OpenSearchAvailabilityTest::unreachableWithoutCiIsSkippedWithReasonNamingThePort, ::requireAbortsForSkipDecision |
| EP-115 | OpenSearch integration tests skip locally and fail in CI when the service is missing | OpenSearch unreachable in CI | testsupport/OpenSearchAvailabilityTest::unreachableInCiFailsWithPortAndClassName, ::requireFailsForFailDecisionAsAssertionFailure |
| EP-115 | OpenSearch integration tests skip locally and fail in CI when the service is missing | Every OpenSearch test class uses the shared decision | partial (one-time check, task 3.1 grep; CI job 146274906320 ran all 16 classes with `Skipped: 0`); no persistent test fails when a new class copies the inline block |
| EP-115 | OpenSearch integration tests skip locally and fail in CI when the service is missing | Tests do not change the REST contract | CI `contract` job (`npm run contract:parity`, 0 unknown) on PR #486; task 3.3 diff of `api/` and `src/main` empty |

## EP-54 add-editor-undo-redo-and-autosave

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-54 | Editor keeps unsaved changes in a local draft | Edit is written after the debounce | admin-ui/tests/browser/editor-autosave.spec.ts "a move is written locally after the debounce and shows the status" (one record under the store-1 key holding the moved shelf x=10, header "Lokal gesichert hh:mm") |
| EP-54 | Editor keeps unsaved changes in a local draft | Saving removes the local draft | admin-ui/tests/browser/editor-autosave.spec.ts "saving removes the record" (one POST, record null, "Gespeichert") |
| EP-54 | Editor keeps unsaved changes in a local draft | Undo back to the saved state removes the local draft | admin-ui/tests/browser/editor-autosave.spec.ts "undo back to the saved state removes the record" |
| EP-54 | Editor keeps unsaved changes in a local draft | Page is hidden before the debounce elapsed | admin-ui/tests/browser/editor-autosave.spec.ts "hiding the page writes before the debounce elapsed" (visibilitychange hidden, record holds the change at once) |
| EP-54 | Editor offers to restore a local draft after a reload | Restore after reload | admin-ui/tests/browser/editor-autosave.spec.ts "reload offers the draft, restore is one undoable unsaved step and calls no API" (notice, x 9 before and 10 after restore, "Ungespeicherte Änderungen", posts 0, Rückgängig back to 9); admin-ui/src/editor/localDraft.test.ts "write and read round trip" |
| EP-54 | Editor offers to restore a local draft after a reload | Discard | admin-ui/tests/browser/editor-autosave.spec.ts "discard removes the record and keeps the document" |
| EP-54 | Editor offers to restore a local draft after a reload | Nothing is overwritten while the notice is pending | admin-ui/tests/browser/editor-autosave.spec.ts "editing while the notice is pending keeps the stored record" |
| EP-54 | Editor offers to restore a local draft after a reload | Server version changed since the draft | admin-ui/tests/browser/editor-autosave.spec.ts "a changed saved version is mentioned in the notice"; admin-ui/src/editor/localDraft.test.ts "decideDraftOffer flags a changed base" |
| EP-54 | Editor offers to restore a local draft after a reload | Expired or corrupt record | admin-ui/tests/browser/editor-autosave.spec.ts "expired, corrupt and invalid records show no notice and are removed"; admin-ui/src/editor/localDraft.test.ts "expiry: 29 days kept, 31 days removed", "invalid JSON, unknown format and failing import validation are removed" |
| EP-54 | Editor works when local storage is unavailable | Blocked storage | admin-ui/tests/browser/editor-autosave.spec.ts "blocked storage keeps editing, undo and saving working"; admin-ui/src/editor/localDraft.test.ts "a throwing or missing storage never throws" |
| EP-54 | Editor works when local storage is unavailable | Oversized document | admin-ui/tests/browser/editor-autosave.spec.ts "an oversized document is not written and says so"; admin-ui/src/editor/localDraft.test.ts "a record above the size cap is not written" |
| EP-54 | Discarding changes on purpose removes the local draft | Leave and discard | admin-ui/tests/browser/editor-autosave.spec.ts "leaving with confirmed discard removes the record" |

## EP-78 add-ios-guidance-banner-ui

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-78 | The banner state is a pure mapping of the instruction | Turn with area name | IndooroNavigationTests/GuidanceBannerStateTests::testTurnWithAreaName |
| EP-78 | The banner state is a pure mapping of the instruction | No route | IndooroNavigationTests/GuidanceBannerStateTests::testNoRoute |
| EP-78 | The banner state is a pure mapping of the instruction | Missing instruction | IndooroNavigationTests/GuidanceBannerStateTests::testMissingInstruction |
| EP-78 | The banner state is a pure mapping of the instruction | Degenerate route | IndooroNavigationTests/GuidanceBannerStateTests::testDegenerateRoute, ::testDegenerateBoundary |
| EP-78 | The banner state is a pure mapping of the instruction | Final arrival stays visible | IndooroNavigationTests/GuidanceBannerStateTests::testFinalArrivalStaysVisible |
| EP-78 | The banner state is a pure mapping of the instruction | Slight and sharp symbols | IndooroNavigationTests/GuidanceBannerStateTests::testSymbolTable, ::testSymbolRawValuesAreSFSymbolNames |
| EP-78 | The banner state is a pure mapping of the instruction | Approximate instruction | IndooroNavigationTests/GuidanceBannerStateTests::testApproximateKeepsTexts |
| EP-78 | The banner state is a pure mapping of the instruction | Imminent boundary | IndooroNavigationTests/GuidanceBannerStateTests::testImminentBoundary |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | First instruction is spoken at once | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testFirstInstructionIsSpokenAtOnce |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Too soon after the last announcement | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testTooSoonAfterLastAnnouncement |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Only the newest pending instruction is spoken | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testOnlyNewestPendingIsSpoken |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Blocked by the arrival suggestion | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testBlockedByArrivalSuggestion |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Policy says no | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testPolicySaysNo |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Approximate instruction | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testApproximateThenTrusted |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Reset after a route change | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testResetForgetsEverything |
| EP-78 | Spoken announcements are spaced and never collide with another announcement | Non-finite time | IndooroNavigationTests/GuidanceAnnouncementSchedulerTests::testNonFiniteTime |
| EP-78 | The banner view renders the state and adapts to the user's settings | Large text wraps | Tagged Lokal 3.1 / 3.2 (macOS/Xcode app unit test `GuidanceBannerLayoutTests` not written; `GuidanceBannerView.swift` exists, no test target file) |
| EP-78 | The banner view renders the state and adapts to the user's settings | Both appearances render | Tagged Lokal 3.1 / 3.2 (same app unit test, open) |
| EP-78 | The banner view renders the state and adapts to the user's settings | One accessibility element | Tagged Lokal 3.1 / 3.2 (same app unit test, open) |
| EP-78 | The banner view renders the state and adapts to the user's settings | Reduce Motion | Tagged Lokal 3.2 (code review of the view on macOS; no test) |
| EP-78 | The page shows the banner without changing the map or existing banners | Banner in a tour at the largest text size | Tagged Lokal 3.4 / 3.5 (`MCindooroAppUITests/GuidanceBannerUITests` not written; xcodebuild test open) |
| EP-78 | The page shows the banner without changing the map or existing banners | Dark appearance | Tagged Lokal 3.4 / 3.5 (UI test with screenshot, open) |
| EP-78 | The page shows the banner without changing the map or existing banners | No route | Tagged Lokal 3.4 / 3.5 (UI test, open) |
| EP-78 | The page shows the banner without changing the map or existing banners | Arrival suggestion is not talked over | Tagged Lokal 3.3 / 3.4 (page wiring on macOS; the scheduler rule itself is tested above in GuidanceAnnouncementSchedulerTests::testBlockedByArrivalSuggestion) |
| EP-78 | The page shows the banner without changing the map or existing banners | Existing behaviour unchanged | Tagged Lokal 3.5 (macOS `xcodebuild test`, empty diff of existing test files) |

## EP-79 add-shopper-list-refresh-by-ids

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-79 | iOS app consumes a fixed set of anonymous routes | By-ids request is built | IndooroNetworkingTests/ProductsByIdsEndpointTests::testIdsAreDistinctSortedAndJoined, ::testStoreIdThenStoreCodeTrimmed |
| EP-79 | Product availability fields are decoded tolerantly | Unknown availability value | IndooroModelsTests/ProductAvailabilityDecodingTests::testUnknownValueYieldsNoAvailabilityAndKeepsProduct |
| EP-79 | Product availability fields are decoded tolerantly | Wrong type | IndooroModelsTests/ProductAvailabilityDecodingTests::testWrongTypeYieldsNoValueAndKeepsProduct, ::testLossyDecodingOfArrayKeepsProductWithBrokenAvailability |
| EP-79 | Product availability fields are decoded tolerantly | Known values | IndooroModelsTests/ProductAvailabilityDecodingTests::testKnownValues |
| EP-79 | List refresh responses never overwrite newer list state | Store changes during refresh | IndooroModelsTests/ShoppingListRefreshCoordinatorTests::testStoreChangeDuringRefreshDiscardsAnswer |
| EP-79 | List refresh responses never overwrite newer list state | Second refresh overtakes the first | IndooroModelsTests/ShoppingListRefreshCoordinatorTests::testOlderRefreshIsDiscardedWhenNewerWasStarted |
| EP-79 | Open list items are refreshed from the backend by product id | Product was moved | IndooroModelsTests/ShoppingListRefreshTests::testRelocatedRememberedPreviousPlace, ::testRelocatedTwiceUsesPlaceBeforeSecondMove |
| EP-79 | Open list items are refreshed from the backend by product id | Product is back in place | IndooroModelsTests/ShoppingListRefreshTests::testBackToAvailableRestoresHomeAndClearsFields |
| EP-79 | Open list items are refreshed from the backend by product id | Item completed while the request was in flight | IndooroModelsTests/ShoppingListRefreshTests::testItemNoLongerOpenIsUntouched |
| EP-79 | Open list items are refreshed from the backend by product id | Product absent from the answer | IndooroModelsTests/ShoppingListRefreshTests::testAbsentProductIsReportedAndUntouched |
| EP-79 | Open list items are refreshed from the backend by product id | More than 100 products | IndooroModelsTests/ShoppingListRefreshCoordinatorTests::testTwoHundredThirtyIdsAreFetchedInThreeSequentialBatches (230 ids, three sequential batches); IndooroModelsTests/ShoppingListRefreshTests::testBatches |
| EP-79 | Open list items are refreshed from the backend by product id | Refresh fails | IndooroModelsTests/ShoppingListRefreshCoordinatorTests::testFailureChangesNothingAndSetsNoCheckDate, ::testPartialBatchFailureKeepsEarlierResults |
| EP-79 | Open list items are refreshed from the backend by product id | Throttled | IndooroModelsTests/ShoppingListRefreshCoordinatorTests::testThrottledWhenCheckedRecently |
| EP-79 | Unavailable items are not route stops | One of three items is unavailable | IndooroNavigationTests/ShoppingStopResolverTests::testUnavailableItemIsNoStopAndNotUnresolved |
| EP-79 | Unavailable items are not route stops | Only unavailable items remain | IndooroModelsTests/ShoppingRouteAvailabilityTests::testOnlyUnavailableItemsRemainFinishesTour (no current stop, remaining 0, progress 1) |
| EP-79 | Unavailable items are not route stops | Shelf holds only an unavailable item | IndooroNavigationTests/ShoppingStopResolverTests::testShelfWithOnlyUnavailableItemsIsNotCounted (totalStopCount 1, currentStop nil, remaining 0) |
| EP-79 | Unavailable items are not route stops | Product returns | IndooroNavigationTests/RefreshedListStopTests::testReturningProductIsRouteStopAtHomeShelfAgain (refresh answer without availability, snapshot built again: stop at shelf 1); IndooroModelsTests/ShoppingListRefreshTests::testBackToAvailableRestoresHomeAndClearsFields |
| EP-79 | Unavailable items are not route stops | Relocated item | IndooroNavigationTests/RefreshedListStopTests::testRelocatedItemIsStopAtNewShelfAndOrderedByTourPlanner (stop at the new shelf 3, tour order [3, 2] instead of [2, 1]); IndooroNavigationTests/ShoppingStopResolverTests::testRelocatedItemIsGroupedAtItsNewShelf |
| EP-79 | Availability notices are shown in customer language | Out of stock | Tagged Lokal 5.1 / 5.2 (row and section "Nicht verfügbar" are app views; texts tested in IndooroModelsTests/ShoppingRouteAvailabilityTests::testNoticeTexts, ::testSectionTitle) |
| EP-79 | Availability notices are shown in customer language | Discontinued | Tagged Lokal 5.1 (row view; text "Nicht mehr im Sortiment" in IndooroModelsTests/ShoppingRouteAvailabilityTests::testNoticeTexts) |
| EP-79 | Availability notices are shown in customer language | Relocated | Tagged Lokal 5.1 (row view; text "Verlegt – neuer Platz in der Karte" in IndooroModelsTests/ShoppingRouteAvailabilityTests::testNoticeTexts) |
| EP-79 | Availability fields are optional in stored lists | Item from an older app version | IndooroModelsTests/ShoppingItemAvailabilityDecodingTests::testOldStoredItemDecodesAsAvailable |
| EP-79 | Availability fields are optional in stored lists | Item without news is encoded as before | IndooroModelsTests/ShoppingItemAvailabilityDecodingTests::testAvailableItemEncodesWithoutNewKeys |

## EP-45 add-offers-and-promotion-placements

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-45 | Staff can manage offers per store | Store manager creates an offer | admin/service/StoreOfferServiceTest::storeManagerCreatesAnOfferAndAuditsIt (state VALID, status ACTIVE, regular price 1.99 in the fake catalogue unchanged, audit OFFER/CREATE); resource/admin/StoreOfferAdminResourceTest::storeManagerCreatesWith201AndLocation (201) |
| EP-45 | Staff can manage offers per store | Other store is refused | resource/admin/StoreOfferAdminResourceTest::foreignStoreIs403AndNeverReachesTheService |
| EP-45 | Staff can manage offers per store | Offer id of another store | admin/service/StoreOfferServiceTest::offerOfAnotherStoreIs404AndUnchanged; resource/admin/StoreOfferAdminResourceTest::offerOfAnotherStoreIs404 |
| EP-45 | Staff can manage offers per store | Invalid period | admin/service/StoreOfferServiceTest::periodErrors (OFFER_PERIOD_INVALID, 400, no row, no audit); resource/admin/StoreOfferAdminResourceTest::reasonCodesAndGermanMessagesReachTheClient |
| EP-45 | Staff can manage offers per store | Period longer than a year or already over | admin/service/StoreOfferServiceTest::periodErrors (2028-01-10 and a period before today, both OFFER_PERIOD_INVALID) |
| EP-45 | Staff can manage offers per store | Invalid price or label | admin/service/StoreOfferServiceTest::priceAndLabelErrors (OFFER_PRICE_INVALID for 0, 1.499, 100000; OFFER_LABEL_INVALID for 81 characters) |
| EP-45 | Staff can manage offers per store | Unknown product | admin/service/StoreOfferServiceTest::unknownProductAndProductOfAnotherStoreDoNotCount (OFFER_PRODUCT_UNKNOWN, id 999 of store S2 does not count) |
| EP-45 | Staff can manage offers per store | Withdraw | admin/service/StoreOfferServiceTest::withdrawTwiceWritesOneAuditEntry (WITHDRAWN, audit CREATE and WITHDRAW only, mobile list empty); resource/admin/StoreOfferAdminResourceTest::withdrawAnswers200WithTheOffer |
| EP-45 | Offers of one product do not overlap | Overlapping period | admin/service/StoreOfferServiceTest::overlappingPeriodIs409NamingTheOtherOffer; admin/repository/StoreOfferRepositoryTest::overlapIsInclusiveOnBothEndsIgnoresWithdrawnAndLocks |
| EP-45 | Offers of one product do not overlap | Adjacent period | admin/service/StoreOfferServiceTest::adjacentPeriodIsCreated |
| EP-45 | Offers of one product do not overlap | Withdrawn offer does not block | admin/service/StoreOfferServiceTest::withdrawnOfferDoesNotBlock |
| EP-45 | Offers of one product do not overlap | Update ignores itself | admin/service/StoreOfferServiceTest::updateIgnoresItself; admin/repository/StoreOfferRepositoryTest::overlapExcludesTheOfferItself |
| EP-45 | Offer state follows the store-local day | Last day is still valid | admin/service/OfferRulesTest::lastDayIsStillValidAt2230Utc, ::stateFollowsTheDayInclusive |
| EP-45 | Offer state follows the store-local day | Day boundary uses the store zone | admin/service/OfferRulesTest::dayBoundaryUsesViennaAt2330Utc, ::summerTimeShiftsTheBoundaryByTwoHours |
| EP-45 | Offer state follows the store-local day | Filter | admin/service/StoreOfferServiceTest::filterByState (upcoming returns only the upcoming offer); admin/repository/StoreOfferRepositoryTest::stateClausesCoverTheDerivedStates |
| EP-45 | An offer may have a second place in the store | Placement on an end cap | admin/service/OfferPlacementResolverTest::placementOnAnEndCapResolvesToThatShelfNotTheProductShelf; admin/service/StoreOfferServiceTest::placementOnAnEndCapResolvesToThatShelf |
| EP-45 | An offer may have a second place in the store | Placement without shelf | admin/service/StoreOfferServiceTest::placementWithoutShelfIsRefused; admin/service/OfferPlacementResolverTest::badCodesAreRefused |
| EP-45 | An offer may have a second place in the store | Base is compared exactly | admin/service/OfferPlacementResolverTest::baseIsComparedExactly |
| EP-45 | An offer may have a second place in the store | Two shelves match | admin/service/OfferPlacementResolverTest::twoShelvesMatchSmallestIdInStringOrderWins |
| EP-45 | An offer may have a second place in the store | No active layout | admin/service/StoreOfferServiceTest::noActiveLayoutRefusesPlacementButNotPlainOffers; admin/service/OfferPlacementResolverTest::noLayoutAndNoElements |
| EP-45 | An offer may have a second place in the store | Layout changes later | admin/service/StoreOfferServiceTest::layoutChangesLaterGiveWarningAndMobileNullPlacement |
| EP-45 | Customer apps read the offers valid today | Only valid offers | admin/service/StoreOfferServiceTest::mobileListsOnlyValidOffers; resource/mobile/MobileOfferResourceTest::publicListWithoutLoginIsNoCache |
| EP-45 | Customer apps read the offers valid today | Product removed by an import | admin/service/StoreOfferServiceTest::removedProductIsHiddenFromShoppersAndWarnedForStaff |
| EP-45 | Customer apps read the offers valid today | Product id reused for another article | admin/service/StoreOfferServiceTest::reusedIdWithAnotherKeyIsHidden, ::offerWithoutStoredKeyMatchesAnyProductWithThatId |
| EP-45 | Customer apps read the offers valid today | Offer survives a re-import | admin/service/StoreOfferServiceTest::reImportKeepsTheOfferAndMovesTheRegularPlace; admin/service/StoreOffersOpenSearchIntegrationTest::offerFollowsTheProductAcrossAReImportThatMovesTheLayoutCode (needs OpenSearch, skipped without it) |
| EP-45 | Customer apps read the offers valid today | Route stop only with a place | admin/service/StoreOfferServiceTest::routeStopNeedsAResolvablePlace |
| EP-45 | Customer apps read the offers valid today | Unavailable or relocated product (EP-44) | admin/service/StoreOfferServiceTest::unavailableProductIsNotShownToShoppersButStaffStillSeeTheOffer, ::relocatedProductUsesTheTemporaryShelfUnlessTheOfferHasItsOwnPlacement |
| EP-45 | Customer apps read the offers valid today | Store not released | admin/service/StoreOfferServiceTest::storeMustBeActiveAndReleased; resource/mobile/MobileOfferResourceTest::unknownInactiveOrUnreleasedStoreIs404 |
| EP-45 | Customer apps read the offers valid today | Catalogue down | resource/mobile/MobileOfferResourceTest::catalogDownIs503WithGermanMessage; admin/service/StoreOfferServiceTest::catalogDownAnswers503WithoutPartialList |
| EP-45 | Offers carry honest warnings | Not cheaper | admin/service/StoreOfferServiceTest::notCheaperIsAWarningNotAnError |
| EP-45 | Admin UI manages offers | Form validation matches the backend | admin-ui/src/offers.test.ts "fixture case: <name>" (shared fixture admin-ui/src/fixtures/offers-cases.json, at least 25 cases); admin/service/OfferRulesTest::sharedFixtureCasesGiveTheExpectedReason (same fixture on the Java side) |
| EP-45 | Admin UI manages offers | Overlap message | admin-ui/tests/browser/offers.spec.ts "overlap answer shows the German message with the other period and keeps the entered values"; admin-ui/src/offers.test.ts "overlap message keeps the backend text that names the other period" |
| EP-45 | Admin UI manages offers | Withdraw needs confirmation | admin-ui/tests/browser/offers.spec.ts "withdraw needs confirmation: declining sends nothing, accepting withdraws" |

## EP-49 add-store-staff-roles

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-49 | Store staff roles below the store manager | Viewer lists stores | admin/service/StoreStaffScopeServiceTest::viewerAndEditorListOnlyTheirOwnStore (real `AdminAccessService` and `StoreAdminService.listStores` over two stores: the page contains only store A and the count is 1 for viewer and editor, admin sees 2); resource/admin/StoreStaffListStoresResourceTest::viewerListsOnlyTheAssignedStore, ::editorListsOnlyTheAssignedStore (REST `GET /api/stores`, real resource and services over mocked repositories: body holds only the assigned store, totalElements 1; control ::adminControlListsBothStores sees 2; mutation check: `effectiveStoreFilter(null)` replaced by `null` in `StoreAdminService.listStores` fails both) |
| EP-49 | Store staff roles below the store manager | Editor requests another store | admin/service/AdminAccessServiceStoreScopeTest::storeStaffRolesHaveTheScopeOfTheStoreManager (`requireStoreAccess` of another store throws Forbidden for editor and viewer) |
| EP-49 | Store staff roles below the store manager | Role in token differs from assignment | resource/admin/StoreStaffRoleTokenMismatchPostgresTest::readIsForbiddenWhenTheTokenRoleDiffersFromTheAssignment, ::writeIsForbiddenWhenTheTokenRoleDiffersFromTheAssignmentAndNothingIsStored (real `AdminAccessService` and PostgreSQL assignment `store-viewer`, token only `store-editor`: layout reads and layout save answer 403, no version stored; control ::matchingViewerTokenReadsButStillCannotWrite answers 200 for the read; mutation check: removing the role comparison in `AdminAccessService.resolveUser` fails the read test) |
| EP-49 | Store staff roles below the store manager | Existing store manager unchanged | resource/admin/StoreStaffRoleResourceTest::storeManagerSavesALayoutAssignsABeaconUpsertsAProductAndArchivesABeacon (store-manager saves a layout (201), assigns a beacon (200), upserts a product (204, store scope set) and archives a beacon (200 with the service response serialised, body id; the status field is the stub's and not asserted; mutation check: archive resource answering 204 fails), services reached); ::storeManagerKeepsStoreManagementOnTheRoleLayer; admin/service/AdminAccessServiceStoreScopeTest::storeManagerMayAccessOwnStore |
| EP-49 | Store viewer is read-only | Viewer reads layout and readiness | resource/admin/StoreStaffRoleResourceTest::viewerReadsLayoutAndBeacons (layout current, versions, beacons answer 200); resource/admin/StoreStaffRoleMatrixTest::everyReadOfTheStoreResourcesIncludesBothStaffRoles (readiness reads list both staff roles) |
| EP-49 | Store viewer is read-only | Viewer tries to save a layout | resource/admin/StoreStaffRoleResourceTest::viewerGetsForbiddenOnEveryWriteWithoutTouchingTheServices (403, services never called, so no version stored); admin/service/StoreStaffRoleServiceTest::viewerCannotSaveOrActivateOrRestoreALayout |
| EP-49 | Store viewer is read-only | Viewer tries a product or beacon mutation | resource/admin/StoreStaffRoleResourceTest::viewerGetsForbiddenOnEveryWriteWithoutTouchingTheServices; admin/service/StoreStaffRoleServiceTest::viewerCannotUpdateAssignReleaseOrArchiveABeacon; resource/admin/StoreStaffRoleMatrixTest::viewerIsNeverListedOnAMutatingMethod |
| EP-49 | Store viewer is read-only | Service called without the resource | admin/service/AdminAccessServiceStoreScopeTest::requireWriteRejectsOnlyTheViewer; admin/service/StoreStaffRoleServiceTest::viewerCannotSaveOrActivateOrRestoreALayout (service level, Forbidden before any repository write) |
| EP-49 | Store editor maintains content but not the store itself | Editor saves a layout and assigns a beacon | partial: resource/admin/StoreStaffRoleResourceTest::editorSavesALayout (save succeeds, services mocked); admin/service/BeaconAssignmentStoreStaffRoleTest::editorAssignsAFreeBeaconToTheOwnStore (real `AdminAccessService`, assignment persisted, ASSIGN audit call made); the audit entry naming the acting user is not asserted (waits for EP-48) |
| EP-49 | Store editor maintains content but not the store itself | Editor updates the store | resource/admin/StoreStaffRoleResourceTest::editorCannotManageTheStoreOrCreateBeacons; admin/service/StoreStaffRoleServiceTest::viewerAndEditorCannotUpdateOrArchiveTheStore; resource/admin/StoreStaffRoleMatrixTest::storeManagementIsClosedToTheEditor |
| EP-49 | Store editor maintains content but not the store itself | Editor archives a beacon | admin/service/StoreStaffRoleServiceTest::editorCannotArchiveABeacon |
| EP-49 | Store editor maintains content but not the store itself | Editor outside own store | admin/service/StoreStaffScopeServiceTest::editorAssigningABeaconToAnotherStoreIsForbiddenAndAssignsNothing (real `BeaconAdminService.assignBeacon`: Forbidden, nothing persisted); resource/admin/StoreStaffRoleResourceTest::editorAssigningABeaconToAnotherStoreGets403WithoutAssignment (403 error envelope); also admin/service/BeaconAssignmentStoreStaffRoleTest::editorAssigningToAnotherStoreIsForbiddenAndNothingIsStored (real `AdminAccessService`, Forbidden, nothing persisted or audited), ::editorCannotTakeABeaconOverFromAnotherStore (beacon of store B stays assigned); admin/service/AdminAccessServiceStoreScopeTest::storeStaffRolesHaveTheScopeOfTheStoreManager; mutation check: removing `requireStoreAccess` from `BeaconAdminService.assignBeacon` fails the first test |
| EP-49 | New mutating endpoints are not writable by viewers by default | Mutating method added with the class-level role list | resource/admin/StoreStaffRoleMatrixTest::viewerIsNeverListedOnAMutatingMethod, ::scanFindsTheStoreResources (scans the store resources, failure names resource and method) |
| EP-49 | Access assignments accept the store staff roles | Admin creates a viewer for one store | admin/service/AccessAssignmentServiceTest::createsStoreEditorAndViewerForOneStoreAndAuditsTheRole; resource/admin/AccessAssignmentResourceTest::adminCreatesStoreEditorAndViewerAssignments |
| EP-49 | Access assignments accept the store staff roles | Editor without store or with region | admin/service/AccessAssignmentServiceTest::storeStaffRolesNeedAStoreAndGetNoRegion |
| EP-49 | Access assignments accept the store staff roles | Database rejects an unscoped store role | admin/StoreStaffRoleMigrationIT::storeStaffRolesRejectMissingStoreOrARegion (IT against real PostgreSQL) |
| EP-49 | Access assignments accept the store staff roles | Unknown role text | admin/service/AccessAssignmentServiceTest::unknownRoleMessageNamesAllFiveRoles |
| EP-49 | Admin UI reflects store staff roles | Viewer opens the store detail page | admin-ui/tests/browser/store-staff-roles-ui.spec.ts "store-viewer sees the store data but no edit, archive or beacon assignment control" (renders StoreDetailPage as store-viewer: data shown, no Bearbeiten, Archivieren, Freigeben, Zuordnen, no write request); controls ::"store-editor keeps the beacon controls but cannot edit or archive the store", ::"store-manager (control) sees the edit control and the beacon release control", ::"admin (control) sees edit, beacon assignment and archive controls"; mutation check: gating `canEditStore`/`canChangeBeacons`/`canAssign` as always true fails the viewer and editor tests
| EP-49 | Admin UI reflects store staff roles | Access form offers the new roles | admin-ui/tests/browser/access-assignments.spec.ts "store-editor is offered in the form, needs a store and sends only the store id" and "store-viewer is ..." (renders AccessAssignmentsPage, `getByLabel("Region")` count 0, POST body has `regionId: null`); admin-ui/src/accessAssignments.test.ts "the two store staff roles are offered with German labels"; mutation check: showing the region picker for store-scoped roles fails both browser tests

## EP-53 add-beacon-plan-review-ui

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-53 | Editor loads a simulated plan evaluation report only when it is labelled and valid | Valid report | admin-ui/tests/browser/editor-plan-review.spec.ts "the label comes first and a valid report shows simulated figures without touching the draft" (panel, indicator stays "Gespeichert"); admin-ui/src/editor/planReport.test.ts "a valid sample is read with both plans, coverage joined by plan id and the strategy parts" |
| EP-53 | Editor loads a simulated plan evaluation report only when it is labelled and valid | Not marked as simulated | admin-ui/tests/browser/editor-plan-review.spec.ts "refused files show a German error and keep the previous report" (message text, no table); admin-ui/src/editor/planReport.test.ts "refusals: other schema version, not simulated, not advisory, wrong label" |
| EP-53 | Editor loads a simulated plan evaluation report only when it is labelled and valid | Other format version | admin-ui/tests/browser/editor-plan-review.spec.ts "refused files show a German error and keep the previous report" (alert names `indooro-plan-evaluation/2`); admin-ui/src/editor/planReport.test.ts "refusals: other schema version, not simulated, not advisory, wrong label" |
| EP-53 | Editor loads a simulated plan evaluation report only when it is labelled and valid | Error keeps the previous report | admin-ui/tests/browser/editor-plan-review.spec.ts "refused files show a German error and keep the previous report" (invalid JSON after a valid report: alert and table both visible); admin-ui/src/editor/planReport.test.ts "an error does not return partial figures" |
| EP-53 | Editor loads a simulated plan evaluation report only when it is labelled and valid | Hand-edited hot cell with too few samples | admin-ui/src/editor/planReport.test.ts "hot cells with n below 10 are dropped with a warning; unknown members and long texts are handled" |
| EP-53 | Plan review shows simulated figures with the label and without a verdict | Headline is the worst world | admin-ui/src/editor/planReportView.test.ts "summary rows: the headline is the worst world, nominal is its own row" |
| EP-53 | Plan review shows simulated figures with the label and without a verdict | Coverage-only report | admin-ui/src/editor/planReportView.test.ts "coverage-only report: coverage rows only and the fixed text"; admin-ui/tests/browser/editor-plan-review.spec.ts "a coverage-only report shows coverage rows and no hot-spot rows" |
| EP-53 | Plan review shows simulated figures with the label and without a verdict | No verdict wording | admin-ui/src/editor/planReportView.test.ts "no view string contains a verdict word; the first line carries the label" |
| EP-53 | Plan review shows simulated figures with the label and without a verdict | Field checks always visible | admin-ui/tests/browser/editor-plan-review.spec.ts "the label comes first and a valid report shows simulated figures without touching the draft" (details "Noch im Feld zu prüfen" has attribute open); admin-ui/src/editor/planReport.test.ts "a valid sample ..." (6 remainingFieldChecks read) |
| EP-53 | Editor tells whether the report matches the open draft | Draft equals the evaluated plan | admin-ui/src/editor/planReport.test.ts "matchDraft: matched"; admin-ui/src/editor/planReportView.test.ts "match line texts"; admin-ui/tests/browser/editor-plan-review.spec.ts "matching draft: layer drawn in three steps, hatch only on the top step, 0.20 listed but not drawn" (layer available) |
| EP-53 | Editor tells whether the report matches the open draft | Beacon moved after the evaluation | admin-ui/tests/browser/editor-plan-review.spec.ts "moving a beacon after loading turns the line to 'weicht ab' and marks the figures veraltet"; admin-ui/src/editor/planReport.test.ts "matchDraft: tolerance 0.01 m, moved, missing, extra and unidentified beacons" |
| EP-53 | Editor tells whether the report matches the open draft | Drag in progress | admin-ui/tests/browser/editor-plan-review.spec.ts "while a beacon is dragged and not yet released the line already says 'weicht ab'" (pointer held down: line and "veraltet" shown, undo still disabled; after release the line stays); admin-ui/src/editor/planReport.test.ts "matchDraft sees a drag preview because it only reads the elements it is given" |
| EP-53 | Editor tells whether the report matches the open draft | Different grid | admin-ui/tests/browser/editor-plan-review.spec.ts "a different grid and an empty draft deviate" (both grid sizes named); admin-ui/src/editor/planReport.test.ts "matchDraft: a different grid never fits" |
| EP-53 | Weak zones and critical beacons are shown as a view-only layer with a text equivalent | Three steps | admin-ui/src/editor/planReportView.test.ts "layer: three steps, hatch only on the top step, 0.20 listed but not drawn"; admin-ui/tests/browser/editor-plan-review.spec.ts "matching draft: layer drawn in three steps, hatch only on the top step, 0.20 listed but not drawn" |
| EP-53 | Weak zones and critical beacons are shown as a view-only layer with a text equivalent | Cell at or below the hot-spot share | admin-ui/src/editor/planReportView.test.ts "layer: three steps, hatch only on the top step, 0.20 listed but not drawn"; admin-ui/tests/browser/editor-plan-review.spec.ts same test (0.20 listed, not drawn) |
| EP-53 | Weak zones and critical beacons are shown as a view-only layer with a text equivalent | Critical beacon | admin-ui/src/editor/planReportView.test.ts "critical beacon rows: selectable or disabled"; admin-ui/tests/browser/editor-plan-review.spec.ts "selecting a critical beacon from the list selects the element; a missing one is disabled" (ring checked in "matching draft: layer drawn ...") |
| EP-53 | Weak zones and critical beacons are shown as a view-only layer with a text equivalent | Critical beacon missing in the draft | admin-ui/tests/browser/editor-plan-review.spec.ts "selecting a critical beacon from the list selects the element; a missing one is disabled" ("Beacon nicht im Entwurf", disabled); admin-ui/src/editor/planReportView.test.ts "critical beacon rows: selectable or disabled" |
| EP-53 | Weak zones and critical beacons are shown as a view-only layer with a text equivalent | Cell outside the draft grid | admin-ui/src/editor/planReportView.test.ts "layer: cells outside the draft grid are skipped and counted; rings only for beacons in the draft" |
| EP-53 | Weak zones and critical beacons are shown as a view-only layer with a text equivalent | Keyboard and screen reader | admin-ui/tests/browser/editor-plan-review.spec.ts "selecting a critical beacon ..." (focus plus Enter), "the loaded review has no axe violations"; admin-ui/src/editor/planReportView.test.ts "status text announces the listed hot cells" |

## EP-74 add-ios-offline-store-package-client

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-74 | The package is stored only as a verified set | Interrupted replacement | IndooroOfflinePackageTests/OfflinePackageStoreTests::testInterruptedStagingIsCleanedAndOldSetUsed, ::testCrashBetweenTheTwoRenamesRestoresTheOldSet, ::testCrashBetweenTheTwoRenamesWithCompleteStagingRestoresTheOldSetAndDropsStaging |
| EP-74 | The package is stored only as a verified set | Part with a wrong hash | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testWrongHashThenSuccess (hash mismatch: part not stored, manifest requested again); IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testUnreadablePartIsNotStored |
| EP-74 | The package is stored only as a verified set | Corrupt stored file | IndooroOfflinePackageTests/OfflinePackageStoreTests::testCorruptFileDiscardsTheSet, ::testMissingFileDiscardsTheSet; IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testCorruptStoredPartIsDownloadedAgain |
| EP-74 | The package is stored only as a verified set | Only changed parts are downloaded | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testOnlyChangedPartIsDownloaded |
| EP-74 | The manifest is validated before any download | Unknown format | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testInvalidManifestsNeverDownload (unsupported format, only the manifest request, stored set absent/unchanged); IndooroOfflinePackageTests/OfflineManifestTests::testUnknownFormat |
| EP-74 | The manifest is validated before any download | Wrong package version | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testInvalidManifestsNeverDownload (manifestInconsistent); IndooroOfflinePackageTests/OfflineManifestTests::testWrongPackageVersion |
| EP-74 | The manifest is validated before any download | Other store | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testInvalidManifestsNeverDownload (storeMismatch, nothing stored); IndooroOfflinePackageTests/OfflineManifestTests::testStoreIdIsCaseInsensitiveAndMismatchIsDetected |
| EP-74 | The manifest is validated before any download | Unchanged package | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testUnchangedPackageSendsNoPartRequest; IndooroOfflinePackageTests/OfflinePackageStoreTests::testTouchConfirmedUpdatesOnlyTheTime |
| EP-74 | Version drift is retried a bounded number of times | Data changed between manifest and part | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testDriftBetweenManifestAndPartSecondManifestMatches |
| EP-74 | Version drift is retried a bounded number of times | Permanent drift | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testPermanentDriftEndsAfterThreeAttempts |
| EP-74 | Failures are silent and keep the stored data | Server busy | IndooroOfflinePackageTests/OfflineScheduleTests::testServerBusyWaitsForRetryAfterAndMinimumInterval (allowed after 30 s only when the 15 minute interval has passed), ::testLongRetryAfterWins; IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testServerBusyCarriesRetryAfter |
| EP-74 | Failures are silent and keep the stored data | No package on the server | IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testNotAvailableKeepsStoredSet |
| EP-74 | Failures are silent and keep the stored data | Store changed during the sync | partial: IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testSyncOfOneStoreWritesOnlyItsDirectory asserts the directory side; "app state of store B unchanged" belongs to the app coordinator test `OfflinePackageCoordinatorTests` (Tagged Lokal 4.1, file not written) |
| EP-74 | Storage is bounded | Sixth store | IndooroOfflinePackageTests/OfflinePackageStoreTests::testEvictionOfTheOldestOfSix, ::testTheStoreBeingReplacedIsNeverEvicted |
| EP-74 | The newest valid layout copy is used offline | Package newer than cache | IndooroOfflinePackageTests/OfflineLayoutChoiceTests::testPackageNewerThanCache; IndooroOfflinePackageTests/OfflineStandTextTests::testKnownTimeInTwoTimeZones (package date in the description) |
| EP-74 | The newest valid layout copy is used offline | Cache newer than package | IndooroOfflinePackageTests/OfflineLayoutChoiceTests::testCacheNewerThanPackage |
| EP-74 | The newest valid layout copy is used offline | Corrupt package | IndooroOfflinePackageTests/OfflineLayoutChoiceTests::testCorruptPackageFallsBackToCache; IndooroOfflinePackageTests/OfflinePackageStoreTests::testCorruptFileDiscardsTheSet |
| EP-74 | Offline product search uses the stored catalogue only after a connectivity failure | Offline search | partial: IndooroOfflinePackageTests/OfflineCatalogueTests::testRanking, ::testWholeWordBeatsPrefix assert the order; the feedback text "Offline-Suche: Ergebnisse können von der Online-Suche abweichen." lives in the app `ProductSearchStore` (Tagged Lokal 4.1 / 4.3, no test) |
| EP-74 | Offline product search uses the stored catalogue only after a connectivity failure | Umlaut and sharp s | IndooroOfflinePackageTests/OfflineCatalogueTests::testUmlautAndSharpS |
| EP-74 | Offline product search uses the stored catalogue only after a connectivity failure | Server error that is not a connectivity problem | Tagged Lokal 4.1 / 4.3 (app `ProductSearchStore` fallback decision; the package core only classifies transport failures in IndooroOfflinePackageTests/OfflinePackageSyncServiceTests::testOfflineAndOtherTransportFailures) |
| EP-74 | Offline product search uses the stored catalogue only after a connectivity failure | Online wins | Tagged Lokal 4.1 / 4.3 (app `ProductSearchStore`, no test) |
| EP-74 | Offline product search uses the stored catalogue only after a connectivity failure | Price missing | partial: IndooroOfflinePackageTests/OfflineCatalogueTests::testProductsWithoutPriceAreExcludedAndCounted asserts exclusion and count; the feedback sentence is app code (Tagged Lokal 4.3) |
| EP-74 | Offline product search uses the stored catalogue only after a connectivity failure | Layout code prefix | IndooroOfflinePackageTests/OfflineCatalogueTests::testLayoutCodePrefixLookup |
| EP-74 | The age and the limits of the stored data are shown | Known time | IndooroOfflinePackageTests/OfflineStandTextTests::testKnownTimeInTwoTimeZones, ::testDayChangesWithTheTimeZone |
| EP-74 | The age and the limits of the stored data are shown | Truncated catalogue | IndooroOfflinePackageTests/OfflineStandTextTests::testTruncatedAddsSecondLine; IndooroOfflinePackageTests/OfflineCatalogueTests::testUnknownKeysAreIgnoredAndTruncatedIsRead |
| EP-74 | The package core is portable and tested without Apple frameworks | Hash vectors | IndooroOfflinePackageTests/OfflineSHA256Tests::testEmptyInput, ::testAbc, ::testFourHundredFortyEightBitMessage, ::testOneMillionA |
| EP-74 | The package core is portable and tested without Apple frameworks | No Apple import | partial: IndooroOfflinePackageTests/OfflineSourceScanTests::testNoForbiddenImport (source scan of Sources/IndooroOfflinePackage for the five modules; it does not prove the Linux build, which stays CI-Schritt swift-linux.yaml) |
| EP-74 | iOS app consumes a fixed set of anonymous routes | Offline package request is built | Tagged Lokal 3.1 (`IndooroNetworkingTests/OfflinePackageEndpointTests.swift` not written; open task, needs macOS/Xcode) |

## EP-80 add-ios-offer-stop-in-route

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-80 | iOS app consumes a fixed set of anonymous routes | Offers request is built | IndooroNetworkingTests/StoreOffersEndpointTests::testPathMethodTimeoutAndRetry |
| EP-80 | Offers are decoded tolerantly and unusable ones are dropped | Valid offer with place | IndooroModelsTests/StoreOfferDecodingTests::testValidOfferWithPlaceIsDecodedWithAllFields |
| EP-80 | Offers are decoded tolerantly and unusable ones are dropped | Impossible date | IndooroModelsTests/StoreOfferDecodingTests::testImpossibleDateDropsOnlyThatOffer, ::testMalformedDateFormsAreDropped, ::testLeapDayIsAcceptedOnlyInLeapYears |
| EP-80 | Offers are decoded tolerantly and unusable ones are dropped | Unknown keys and missing optional fields | IndooroModelsTests/StoreOfferDecodingTests::testUnknownKeysAreIgnoredAndOptionalFieldsMayBeMissing, ::testNullPlacementAndNullRegularPriceAreAccepted |
| EP-80 | Offers are decoded tolerantly and unusable ones are dropped | Markup in text | IndooroModelsTests/StoreOfferDecodingTests::testMarkupInTextIsKeptAsPlainCharacters |
| EP-80 | An offer can become a stop only when it is safe and the shopper asks | Offered | IndooroModelsTests/OfferStopRulesTests::testOfferedWithResolvablePlacementAndEmptyList |
| EP-80 | An offer can become a stop only when it is safe and the shopper asks | Information only | partial: IndooroModelsTests/OfferStopRulesTests::testRouteStopFalseIsInformationOnly, ::testMissingPlacementIsInformationOnly assert the decision and `OfferTexts.caption` ("Nur zur Information"); that the card shows no add button is view code (Tagged Lokal 4.3, no test) |
| EP-80 | An offer can become a stop only when it is safe and the shopper asks | Place not in the loaded layout | IndooroModelsTests/OfferStopRulesTests::testPlaceNotInLayoutWhenElementIdIsUnknown, ::testPlaceNotInLayoutWhenCodeDoesNotMatchTheElement, ::testPlaceNotInLayoutWithEmptyLayout |
| EP-80 | An offer can become a stop only when it is safe and the shopper asks | Already on the list | IndooroModelsTests/OfferStopRulesTests::testAlreadyAddedWhenOpenItemHasSameOfferID, ::testDoneOrSkippedItemAllowsAddingAgain |
| EP-80 | An offer can become a stop only when it is safe and the shopper asks | Limit | IndooroModelsTests/OfferStopRulesTests::testLimitOfFiveOpenOfferItems, ::testDoneOfferItemsDoNotCountForTheLimit |
| EP-80 | The offer item is an ordinary list item at the offer place | Item is created | IndooroModelsTests/OfferItemCodingTests::testInitFromOfferSetsFieldsOneByOne (open, "Butter 250 g", 1.79, `330/2/1/1`, quantity 1, no product id, three offer fields) |
| EP-80 | The offer item is an ordinary list item at the offer place | Regular item of the same product is untouched | IndooroModelsTests/OfferItemCodingTests::testRegularItemOfTheSameProductIsUntouchedWhenOfferItemIsAdded |
| EP-80 | The offer item is an ordinary list item at the offer place | The item becomes a stop | IndooroNavigationTests/OfferItemStopTests::testOfferItemIsPartOfTheStopOfItsShelf (offer item and a regular item at `330/2/1/1` share the stop of shelf 2), ::testOfferOnlyShelfBecomesItsOwnStop, ::testTourPlannerOrdersTheOfferStopLikeAnyOther (`TourPlanner` puts the offer stop where it puts a regular item at the same shelf, list order and optimized) |
| EP-80 | The offer item is an ordinary list item at the offer place | Old stored list | IndooroModelsTests/OfferItemCodingTests::testOldStoredListDecodesAndEncodesWithoutOfferKeys |
| EP-80 | The offer item is an ordinary list item at the offer place | List refresh does not touch it | IndooroModelsTests/ShoppingListRefreshTests::testOfferItemIsNotAmongTheIdsToAskFor (open offer item among product items: ids `[2, 5]`, offer-only list `[]`, not due); IndooroModelsTests/OfferItemCodingTests::testOfferItemHasNoProductIDSoProductRefreshSkipsIt |
| EP-80 | Offers are fetched sparingly and never shown stale | Throttle | partial: IndooroModelsTests/OfferStopRulesTests::testScheduleThrottlesToTenMinutesPerStore asserts the pure schedule; "no request is sent" is the coordinator (Tagged Lokal 4.1, `OffersCoordinatorTests` not written) |
| EP-80 | Offers are fetched sparingly and never shown stale | Store changed during the request | Tagged Lokal 4.1 (`OffersCoordinatorTests` not written) |
| EP-80 | Offers are fetched sparingly and never shown stale | Next day | partial: IndooroModelsTests/OfferStopRulesTests::testNotUsableOnTheNextDayInVienna, ::testNotUsableAfterSixHours assert the cache policy; that nothing is shown until a new fetch is coordinator and view code (Tagged Lokal 4.1) |
| EP-80 | Offers are fetched sparingly and never shown stale | Server error | Tagged Lokal 4.1 (coordinator keeps the previous offers; `OffersCoordinatorTests` not written) |
| EP-80 | Offers are fetched sparingly and never shown stale | Offline start | Tagged Lokal 4.1 / 4.3 (section visibility in the app view, no test) |
| EP-80 | Offers and offer items are labelled honestly | Ended offer item | partial: IndooroModelsTests/OfferItemCodingTests::testOfferItemIsEndedAfterItsLastDay and IndooroModelsTests/OfferStopRulesTests::testStaticTexts ("Aktion beendet") assert the state and the text; "price and place unchanged, can be completed or deleted as before" is not asserted (view, Tagged Lokal 4.3) |
| EP-80 | Offers and offer items are labelled honestly | Last valid day | IndooroModelsTests/OfferItemCodingTests::testOfferItemIsEndedAfterItsLastDay (22:30 UTC on the last day is not ended); IndooroModelsTests/OfferStopRulesTests::testLastValidDayAt2330ViennaHasNotEnded, ::testSummerTimeLastValidDay |
| EP-80 | Offers and offer items are labelled honestly | Card label for VoiceOver | IndooroModelsTests/OfferStopRulesTests::testAccessibilityLabelMatchesSpec (exact string "Wochenaktion, Butter 250 g, Aktionspreis 1,79 Euro, gültig bis 12.12.2026") |

## EP-108 bound-pdf-parsing-time-and-memory

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-108 | PDF parsing uses a bounded stream cache | Decoded page content over the cap is rejected before extraction | service/PdfImportServiceBudgetTest::repeatedOperatorBombIsRejectedAsMemory, ::textOperatorBombWithoutFontIsRejectedAsMemory, ::totalDecodedCapAcrossPagesIsEnforced, ::unbalancedGraphicsStateSaveBombIsRejectedAsMemory, ::decodedCapHasAnObservedExactBoundary (real deflate bombs, reason MEMORY) |
| EP-108 | PDF parsing uses a bounded stream cache | Self-referencing or deeply chained forms are rejected | service/PdfImportServiceBudgetTest::selfReferencingFormIsRejectedAsMemory, ::deepChainOfDistinctFormsIsBoundedBySizeTimesDepth, ::formXObjectBombIsRejectedAsMemory; ::modestFormNestingIsStillParsed (counter case) |
| EP-108 | PDF parsing uses a bounded stream cache | Large legitimate stream below the cap is parsed | service/PdfImportServiceBudgetTest::largeStreamWithinTheDecodedCapIsParsed (no text lines, no new scratch file in java.io.tmpdir) |
| EP-108 | PDF parsing uses a bounded stream cache | Millions of tiny text operators hit the text cap early | service/PdfImportServiceBudgetTest::manyTinyTextOperatorsHitTheTextCapEarly |
| EP-108 | PDF parsing uses a bounded stream cache | Scratch cap overflow maps to MEMORY | service/PdfImportServiceBudgetTest::scratchCapIOExceptionMapsToMemory |
| EP-108 | PDF parsing uses a bounded stream cache | Page limit is checked before extraction | service/PdfImportServiceBudgetTest::pageLimitIsCheckedBeforeExtraction; service/PdfImportServiceBoundsTest (600-page case) |
| EP-108 | PDF parsing has a time and text budget | Text volume over the cap | service/PdfImportServiceBudgetTest::textOverThePageCapIsRejected, ::textOverTheTotalCapIsRejected |
| EP-108 | PDF parsing has a time and text budget | Time budget exceeded (cooperative) | service/PdfImportServiceBudgetTest::cooperativeTimeBudgetWithFakeClock (fake clock, machine independent) |
| EP-108 | PDF parsing has a time and text budget | Hard time bound when the parser does not return | service/PdfImportServiceBudgetTest::hardBoundWhenTheBodyDoesNotReturn |
| EP-108 | PDF parsing has a time and text budget | Body that ignores the interrupt | service/PdfImportServiceBudgetTest::interruptIgnoringBodyTimesOutAndNextCallIsBusy |
| EP-108 | PDF parsing has a time and text budget | Parser pool exhausted | service/PdfImportServiceBudgetTest::poolExhaustedAnswersBusy |
| EP-108 | PDF parsing has a time and text budget | Damaged file returns within the budget | service/PdfImportServiceBudgetTest::damagedFileReturnsWithinTheBound |
| EP-108 | PDF parsing has a time and text budget | Normal Belegplan is unaffected | service/PdfImportServiceBudgetTest::normalBelegplanIsUnaffected, ::legacyImportUsesTheSameBudget; service/PdfImportServiceDetailedTest (unchanged) |
| EP-108 | PDF parsing has a time and text budget | A budget violation is not reported as unreadable | service/PdfImportServiceBudgetTest::textBudgetViolationIsNotReportedAsUnreadable |
| EP-108 | Budget violations answer 422 PDF_TOO_COMPLEX | Belegplan import of an over-budget PDF | admin/catalogimport/BelegplanImportServiceTest::budgetExceededIs422PdfTooComplexAndCreatesNoSession (throws a TIME PdfBudgetExceededException from a stub parser: ImportException 422 PDF_TOO_COMPLEX, no session in the store); resource/admin/BelegplanImportResourceTest::tooComplexPdfIs422 (HTTP 422, body starts "PDF_TOO_COMPLEX:") |
| EP-108 | Budget violations answer 422 PDF_TOO_COMPLEX | Legacy conversion endpoint | resource/PdfBudgetResourceTest::budgetViolationOnTheLegacyEndpointIs422; service/PdfImportServiceBudgetTest::legacyImportRejectsTheBombToo |
| EP-108 | Budget violations answer 422 PDF_TOO_COMPLEX | Existing codes keep their status | resource/admin/BelegplanImportResourceTest::unreadablePdfIs422 (PDF_UNREADABLE:); resource/PdfBoundsResourceTest::oversizedLayoutCodeIsRejectedWithJsonError (400) |

## EP-98 fix-remaining-doc-path-drift

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-98 | Snapshot documents are marked and excluded, not allowed token by token | Runbook snapshot | scripts/docs/check-doc-references.test.mjs "real configuration: snapshots are excluded with a reason, wrong paths are not allowed" (no `allow` entry for docs/RUNBOOK.md, exclude entry with reason); "real repository: zero findings and no stale allow entry with the real configuration"; "real repository: RUNBOOK snapshot carries a history banner in its first ten lines" |
| EP-98 | Snapshot documents are marked and excluded, not allowed token by token | Wrong path hidden by an allow entry | scripts/docs/check-doc-references.test.mjs "real configuration: snapshots are excluded with a reason, wrong paths are not allowed" (no allow entry for `backend/indooro_server/demoproducts.ndjson`); "real repository: zero findings ..." |
| EP-98 | All living entry points are covered by the reference check | Abbreviated path in an entry document | partial: scripts/docs/check-doc-references.test.mjs "real configuration ..." asserts the widened include list (HANDOFF.md, README.md, DEPLOYMENT.md, recording, pilot-showcase, admin-rebuild, sim-lab docs) and "real repository: zero findings" proves the fixed text; the exact finding line `HANDOFF.md:30: MISSING_PATH ...` before the fix is not asserted (generic MISSING_PATH output is covered by "output is deterministic and sorted") |
| EP-98 | All living entry points are covered by the reference check | Generated output | scripts/docs/check-doc-references.test.mjs "real repository: zero findings and no stale allow entry with the real configuration"; "real configuration ..." (every allow entry has a reason) |
| EP-98 | All living entry points are covered by the reference check | Dated verification report | scripts/docs/check-doc-references.test.mjs "real configuration: snapshots are excluded with a reason ..." (exclude entry with reason for docs/admin-rebuild/VERIFICATION_REPORT.md); "exclude removes documents from the scan"; that the report text is unchanged is not asserted |

## EP-106 ignore-layout-elements-without-coordinates

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-106 | Layout elements without coordinates are ignored | One element without x | IndooroModelsTests/LayoutDecodingTests::testElementWithoutXIsDroppedAndOthersKeepTheirOrder (ids [1, 3]) |
| EP-106 | Layout elements without coordinates are ignored | Null coordinate | IndooroModelsTests/LayoutDecodingTests::testElementWithNullYIsDropped |
| EP-106 | Layout elements without coordinates are ignored | Every element lacks a coordinate | IndooroModelsTests/LayoutDecodingTests::testLayoutWhereEveryElementLacksACoordinateDecodesEmpty |
| EP-106 | Layout elements without coordinates are ignored | Wrong type is not missing | IndooroModelsTests/LayoutDecodingTests::testStringCoordinateIsNotMissingAndFailsTheLayout (typeMismatch) |
| EP-106 | Layout elements without coordinates are ignored | Other element errors still fail the layout | IndooroModelsTests/LayoutDecodingTests::testElementWithCoordinatesButWithoutTypeStillFailsTheLayout (keyNotFound), ::testNonObjectElementStillFailsTheLayout |
| EP-106 | Layout elements without coordinates are ignored | Directly decoded element | IndooroModelsTests/LayoutDecodingTests::testSingleElementWithoutXStillThrowsWhenDecodedDirectly (keyNotFound) |
| EP-106 | Layout elements without coordinates are ignored | Conformance vector | IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors, ::testLayoutWithElementWithoutCoordinatesBuildsAGraphWithoutIt, ::testUndecodableLayoutOfAnUnflaggedListedCaseFails (case no longer flagged as not decodable) |

## EP-105 fix-recording-marker-combining-scalars

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-105 | Label grammar is checked on Unicode scalars by every parser | Marker with a combining scalar is rejected | IndooroNavigationTests/RecordingMetadataTests (EP-105 block: `isValidMarker` false for "M5\u{301}", "M1\u{20E3}", "M5\u{200D}", "M5\n", fullwidth digit); IndooroNavigationTests/RecordingConformanceTests::testLabelsOfEverySampleFollowTheHelpers (sample `invalid/v3-truth-marker-combining-scalar`); recording/conformance/test_conformance.py::test_label_grammar_is_ascii_only, ::test_every_invalid_sample_violates_one_rule_only (runner rule per sample); IndooroNavigationTests/RecordingMetadataPropertyTests (P4.combining) |
| EP-105 | Label grammar is checked on Unicode scalars by every parser | Sync label with a combining scalar is rejected | IndooroNavigationTests/RecordingMetadataTests (`isValidSyncLabel` false for "sync-5\u{301}" and others); IndooroNavigationTests/RecordingConformanceTests::testLabelsOfEverySampleFollowTheHelpers; recording/conformance/test_conformance.py::test_label_grammar_is_ascii_only, ::test_combining_samples_keep_the_escape |
| EP-105 | Label grammar is checked on Unicode scalars by every parser | Plain labels stay valid | IndooroNavigationTests/RecordingMetadataTests (M0, M999, sync-0, sync-9999 valid; M1000 invalid); recording/conformance/test_conformance.py::test_label_grammar_is_ascii_only (M0, M999, sync-9999 give no violation) |
| EP-105 | Label grammar is checked on Unicode scalars by every parser | Lab drops the label but keeps the position | tools/beacon-lab/src/data/recordingConformance.test.ts "a marker with a combining scalar drops the label but keeps the position" |

## EP-109 ignore-non-positive-element-sizes-in-ios-graph

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-109 | Elements without usable geometry block no cell | Zero width and negative height are ignored | IndooroNavigationTests/ElementGeometryTests::testNonPositiveOrAbsentSizeTable (a present size <= 0 blocks nothing for every rotation), ::testZeroWidthShelfDoesNotCutAnAisle, ::testAccessCellsSkipInvalidShelves, ::testUnreachableShelvesSkipsInvalidElements |
| EP-109 | Elements without usable geometry block no cell | Small positive size still blocks one cell | IndooroNavigationTests/ElementGeometryTests::testNonPositiveOrAbsentSizeTable (golden counts for 0.01 and other positive sizes) |
| EP-109 | Elements without usable geometry block no cell | Rotation does not change the rule | IndooroNavigationTests/ElementGeometryTests::testNonPositiveOrAbsentSizeTable (rotations nil, 0, 360, 45) |
| EP-109 | Elements without usable geometry block no cell | Entrance of zero size | IndooroNavigationTests/ElementGeometryTests::testEntranceWithoutUsableGeometryIsNotSnapped; ::testExemptTypesStayExempt |
| EP-109 | Elements without usable geometry block no cell | Conformance vector | IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors (vector `invalid-size-ignored-and-missing-size`, not in `knownDivergences`) |

## EP-104 fix-layout-decoding-number-overflow

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-104 | Store and layout responses are decoded tolerantly | Coordinates arrive as strings | IndooroModelsTests/StoreDecodingTests::testCoordinatesGivenAsStringsAreDecodedAsNumbers (`"latitude": "48.2680495"` and a string longitude decode to the numbers) |
| EP-104 | Store and layout responses are decoded tolerantly | Layout is wrapped | IndooroModelsTests/LayoutDecodingTests::testStoreLayoutCurrentDecodesWithSingleEntrance (decodes `MobileLayoutResponse`, nested layout with 48 elements) |
| EP-104 | Store and layout responses are decoded tolerantly | Layout id is numeric | IndooroModelsTests/LayoutDecodingTests::testValidNumbersAreUnchanged (layoutId 1718000000000 gives "1718000000000") |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Beacon major beyond Int | IndooroModelsTests/LayoutDecodingTests::testBeaconMajorAndMinorOutsideIntThrowDataCorrupted (dataCorrupted, key beaconMajor); IndooroModelsTests/LayoutDecodingFuzzTests::testOutOfRangeNumbersAtEveryNumericKeyNeverTrap |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Value between Int64 and Double range | IndooroModelsTests/LayoutDecodingTests::testBeaconMajorAndMinorOutsideIntThrowDataCorrupted (9.3e18, 18446744073709551615) |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Measured power and aliases use the same rule | IndooroModelsTests/LayoutDecodingTests::testMeasuredPowerAndAliasesOutsideIntThrowDataCorrupted |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Layout id beyond Int64 | IndooroModelsTests/LayoutDecodingTests::testLayoutIdOutsideInt64ThrowsDataCorrupted |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Valid numbers are unchanged | IndooroModelsTests/LayoutDecodingTests::testValidNumbersAreUnchanged |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Fraction and unparsable string keep their behaviour | IndooroModelsTests/LayoutDecodingTests::testFractionAndUnparsableStringKeepTheirBehaviour |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Grid size outside the backend limit | IndooroModelsTests/LayoutDecodingTests::testGridSizeOutsideBackendLimitThrowsDataCorrupted (throws, so no graph is built) |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Element geometry beyond the bound | IndooroModelsTests/LayoutDecodingTests::testElementGeometryBeyondBoundThrowsDataCorrupted |
| EP-104 | Layout numbers outside their range are rejected, not trapped | Token Foundation cannot hold | IndooroModelsTests/LayoutDecodingTests::testTokenFoundationCannotHoldNeverTraps |
| EP-104 | Display and pipeline conversions of decoded numbers never trap | Huge recipe quantity | IndooroModelsTests/RecipeDecodingTests::testHugeIngredientQuantityDoesNotTrap ("1e+30" for `amountText` and `quantityTextForList`) |
| EP-104 | Display and pipeline conversions of decoded numbers never trap | Infinite recipe quantity | IndooroModelsTests/RecipeDecodingTests::testHugeIngredientQuantityDoesNotTrap ("inf") |
| EP-104 | Display and pipeline conversions of decoded numbers never trap | Stored list item with an absurd date | IndooroModelsTests/ShoppingListDecodingTests::testEffectiveSortOrderSaturatesForAbsurdDate (Int.max and Int.min); IndooroModelsTests/NumericConversionTests::testClampedInt |
| EP-104 | Display and pipeline conversions of decoded numbers never trap | Reference power not representable | IndooroNavigationTests/ReferenceRSSITests (`select(layout: 1e30, byte: -59)` equals -59, also -1e30) |

## EP-110 complete-compound-word-list-for-common-products

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-110 | Compound word list parts come from reviewed catalogue evidence | Listed word without evidence | service/CompoundWordListTest::everyListedWordIsAPartOfAFixtureLine |
| EP-110 | Compound word list parts come from reviewed catalogue evidence | Accidental sub-word in a product name | service/CompoundWordListTest::noCatalogueTokenGetsASubWordOutsideItsFixtureParts; service/CompoundWordListAnalysisTest::noCatalogueTokenOfEightOrMoreLettersGetsASubWordOutsideItsFixtureParts (Lucene, needs OpenSearch) |
| EP-110 | Compound word list parts come from reviewed catalogue evidence | Fixture token missing from the catalogue | service/CompoundWordListTest::fixtureTokensExistInTheCatalogueOrTheCompoundQueryRows |
| EP-110 | Common product compounds are found by their parts | Part query reaches name.compound | service/CompoundWordListAnalysisTest::nameCompoundIndexesMineralwasserWithTheTokensOfItsParts (tokens mineral, wasser; runs against OpenSearch, skipped locally without it, failure when CI=true); service/PartQueryCompoundRankingTest::mineralwasserIsReturnedAndRanksAboveAProductThatMatchesOnlyThroughNameParts |
| EP-110 | Common product compounds are found by their parts | Compound query is split like the index | service/CompoundQuerySplitterTest::splitsTheCuratedCompoundsIntoTheirParts; service/CompoundWordListTest::splitterAndIndexReadTheSameWords |
| EP-110 | Common product compounds are found by their parts | Quality floors hold | service/SearchQualityTest::measureSearchQuality (OpenSearch service in CI, compared with baseline.json by SearchQualityBaseline); service/CompoundQueryScenarioRankingTest::onePartIsNotEnoughProductWithBothPartsIsWithinTheFirstThree (Erdbeerjoghurt top 3) |
| EP-110 | Common product compounds are found by their parts | Existing index keeps the old list | service/CompoundWordListIndexVersionTest::indexCreatedBeforeAListChangeKeepsTheOldListUntilANewVersionIsActivated (real OpenSearch: index 1 from the committed list, word added to the list; stored `word_list` and `_analyze` of index 1 and its alias unchanged, also after index 2 is created; only after the alias moves to index 2 does the new word split) |
| EP-110 | Common product compounds are found by their parts | Perf gate is not loosened | service/SearchIndexWorkBenchmarkTest (counts `tokens.compound`, checked against `perf/budgets.json` max 798); that budgets.json is unchanged is only visible in the diff |
| EP-110 | Common product compounds are found by their parts | Previously unsplittable compound is split | service/CompoundQuerySplitterTest::splitsTheCuratedCompoundsIntoTheirParts (Mineralwasser), ::partsShorterThanFourLettersAreIgnored, ::doesNotSplitWhatTheListCannotCoverCompletely |

## EP-113 bound-code-built-element-geometry-in-ios-graph

Status merged-open-human-tasks. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-113 | Graph building is total for any element geometry and grid size | Huge element number | IndooroNavigationTests/GraphTotalityTests::testHugeElementNumbersThroughDoubleCore |
| EP-113 | Graph building is total for any element geometry and grid size | Huge size inside the grid | IndooroNavigationTests/GraphTotalityTests::testBoundaryValuesAreUsable; IndooroNavigationTests/ElementGeometryTests::testWidth2000AtOriginBlocksOnlyGridCells (2000 wide at (0, 0) blocks exactly the 400 grid cells) |
| EP-113 | Graph building is total for any element geometry and grid size | Non-finite rotation | IndooroNavigationTests/GraphTotalityTests::testRotationInfinityDoesNotCrash |
| EP-113 | Graph building is total for any element geometry and grid size | Finite rotation that overflows in radians | IndooroNavigationTests/GraphTotalityTests::testFiniteRotationOverflowDecodedByDefaultDecoder |
| EP-113 | Graph building is total for any element geometry and grid size | Huge rotation stays valid | IndooroNavigationTests/GraphTotalityTests::testHugeFiniteRotationBuildsInsideGrid |
| EP-113 | Graph building is total for any element geometry and grid size | Grid size from code | IndooroNavigationTests/GraphTotalityTests::testGridSizeFromCodeDoesNotCrash (columns 1000, rows 0) |
| EP-113 | Graph building is total for any element geometry and grid size | Integer grid out of range | IndooroNavigationTests/GraphTotalityTests::testIntegerGridOutOfRangeDoesNotCrash |
| EP-113 | Graph building is total for any element geometry and grid size | Valid layouts do not change | IndooroNavigationTests/ElementGeometryTests::testNonPositiveOrAbsentSizeTable (golden counts); IndooroNavigationTests/SpatialGridVectorTests::testGridBlockedCellsAndComponentsMatchTheConformanceVectors; IndooroNavigationTests/GraphTotalityTests::testBoundaryValuesAreUsable |

## EP-111 split-editor-shared-contracts-chunk

Status merged. Quelle: Suche im Testcode, Test gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-111 | Editor code is split into dependency-ordered chunk groups | Listed module is mapped to its group | admin-ui/src/chunkGroups.test.ts "listed modules map to their group for posix ids, Windows-style ids and ids with a query", "every listed module is mapped and every listed module file exists" |
| EP-111 | Editor code is split into dependency-ordered chunk groups | Unlisted or foreign module is not mapped | admin-ui/src/chunkGroups.test.ts "LayoutEditor, unlisted editor modules, foreign modules and node_modules are not mapped" |
| EP-111 | Editor code is split into dependency-ordered chunk groups | A group imports a higher group | admin-ui/src/chunkGroups.test.ts "dependency order: a module imports only its own group or editor-base, nothing unlisted inside src/editor, never LayoutEditor", "foundation modules are in no group and import only each other" |
| EP-111 | No lazy chunk above 120000 bytes raw | Built output stays within the limit | partial: admin-ui/src/bundleGate.test.ts "committed bundle-budget.json limits the largest lazy chunk to 120000 raw and 45000 gzip at most" pins the budget; the measurement of the real build is the CI-Schritt `npm run check:bundle` in ci.yaml (admin-ui and admin-ui-browser jobs), no test |
| EP-111 | No lazy chunk above 120000 bytes raw | A lazy chunk grows past the limit | admin-ui/src/bundleGate.test.ts "a lazy chunk of 120001 bytes raw fails with the exact message, 120000 passes" |
| EP-111 | No lazy chunk above 120000 bytes raw | A lazy chunk is exactly at the limit | admin-ui/src/bundleGate.test.ts "a lazy chunk of 120001 bytes raw fails with the exact message, 120000 passes" (120000 passes); admin-ui/src/bundleGateCli.test.ts "a value exactly on the limit passes" |
| EP-111 | No lazy chunk above 120000 bytes raw | Budget file is edited upwards | admin-ui/src/bundleGate.test.ts "committed bundle-budget.json limits the largest lazy chunk to 120000 raw and 45000 gzip at most"; admin-ui/src/bundleGateCli.test.ts "bundle-budget.json pins the committed initialJS values 300000 raw and 100000 gzip: a raise fails here until a TD-id is cited" |
| EP-111 | Chunk groups do not change what a route loads | Editor route still loads the editor | admin-ui/tests/browser/editor.spec.ts, editor-states.spec.ts, editor-multiselect.spec.ts and the other editor specs (run by the ci.yaml job admin-ui-browser, visual baselines unchanged) |
| EP-111 | Chunk groups do not change what a route loads | Route sizes are compared | partial: `initialJS`, `totalJS`, `css` and (since EP-142) the per-route `routeJS.routes` limits are enforced by the CI-Schritt `npm run check:bundle` (admin-ui/src/bundleGateCli.test.ts "a route above its own committed limit exits 1 and names the route" proves the gate); the "at most 3 percent raw growth per route" comparison against the pre-change sizes was a one-time measurement in the PR, no test |
| EP-111 | Chunk groups do not change what a route loads | Plan review stays lazy | admin-ui/src/editor/planReviewLazy.test.ts "the editor entry reaches the plan review reader, view helpers, body and layer only through dynamic imports"; admin-ui/src/chunkGroups.test.ts "the lazy plan review modules and the editor entry are in no group" |

## EP-112 lazy-load-store-only-editor-panels

Status merged-open-human-tasks (task 5.3 Mensch: Baselines prüfen, visual `layout-editor` screenshot, is open and is an extra check, not the only owner of any scenario). Quelle: Suche im Testcode, Test gelesen; CI-Lauf von PR #487: Job admin-ui-browser 146312393234 491 functional passed, 11 bekannte visual-Fehler (visual/ zählt nicht als Covered); `npm test`. Browser-Specs: admin-ui/tests/browser/editor-lazy-panels.spec.ts (functional-Projekt, läuft in admin-ui-browser).

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-112 | Store-only editor modules are not loaded in legacy mode | Legacy route does not fetch the store group | admin-ui/tests/browser/editor-lazy-panels.spec.ts "legacy route fetches no store group and shows no store-only section" (no request for `editor-import-`/`editor-store-` scripts after networkidle; headings Grundrissbild, Regalreihe, Routenvorschau absent) |
| EP-112 | Store-only editor modules are not loaded in legacy mode | Store route fetches the store group | admin-ui/tests/browser/editor-lazy-panels.spec.ts "store route fetches the store group and shows every store-only section in the old order" (group request seen, Grundrissbild, Regalreihe, Routenvorschau visible) |
| EP-112 | Store-only editor modules are not loaded in legacy mode | Eager code does not import the lazy group statically | admin-ui/src/editor/storePanelsLazy.test.ts "the editor entry reaches no store-only module through a static import" (failure message names importer and imported module: `<from> imports <module> statically`), "the lazy members exist, belong to a lazy chunk group, and LayoutEditor loads them with import()" |
| EP-112 | Store-only editor modules are not loaded in legacy mode | Budgets stay | partial: admin-ui/src/bundleGate.test.ts "committed bundle-budget.json limits the largest lazy chunk to 120000 raw and 45000 gzip at most" and admin-ui/src/bundleGateCli.test.ts "bundle-budget.json pins the committed initialJS values 300000 raw and 100000 gzip: a raise fails here until a TD-id is cited" pin the budget values; exit code 0 of `npm run check:bundle` is the CI-Schritt in ci.yaml (admin-ui and admin-ui-browser jobs), no test; no test or step asserts `initialJS` at most the pre-change value plus 1000 bytes (only task 0.3/4.1 measurement in the PR) |
| EP-112 | A failed store group degrades to a message | Chunk request is blocked | admin-ui/tests/browser/editor-lazy-panels.spec.ts "a blocked store group shows the message once, disables the import and keeps editing and saving usable" (message once, "Grundriss importieren" disabled, no `.le-route-layer`, no `div` inside `svg.le-canvas`, selecting an existing element, changing its label and saving) and "a blocked store group still lets the user create an element, which appears and is saved" (creates a Theke via the palette and keyboard, layer count plus one, saved draft POST carries the new `counter`, message still once); admin-ui/src/editor/storePanelsLazy.test.ts "failure shape: ..." pins the single message site |
| EP-112 | Store-only editor tools keep their behaviour when loaded on demand | Import dialog opened before the chunk arrived | admin-ui/tests/browser/editor-lazy-panels.spec.ts "a click on 'Grundriss importieren' during a delayed chunk is kept and opens a fresh dialog" (route delayed 1500 ms, dialog opens with file step and no table, no error message) |
| EP-112 | Store-only editor tools keep their behaviour when loaded on demand | Import still applies in one undo step | admin-ui/tests/browser/editor-lazy-panels.spec.ts "after apply the next dialog shows the empty first step, and one undo removes the import" (elements appear, one undo restores the count, dialog closed, second open shows empty first step without the file name); also admin-ui/tests/browser/editor-floorplan-import.spec.ts |
| EP-112 | Store-only editor tools keep their behaviour when loaded on demand | Repeat line starts the import dialog | admin-ui/tests/browser/editor-lazy-panels.spec.ts "'Regalreihe' with two valid points opens the import dialog with the proposals" (dialog "Regalreihe prüfen", the floorplan panel in repeat mode, with a proposal table) |
| EP-112 | Store-only editor tools keep their behaviour when loaded on demand | Section order is unchanged | admin-ui/tests/browser/editor-lazy-panels.spec.ts "store route fetches the store group and shows every store-only section in the old order" (h2 order Grundrissbild, Regalreihe, Beacon-Abdeckung, Plan-Prüfung (simuliert), Routenvorschau, Erreichbarkeit, Beacon-Vorschlag); task 5.3 (Mensch) additionally compares the visual baseline, not needed for Covered |
| EP-112 | Store-only editor tools keep their behaviour when loaded on demand | Legacy editor keeps its tools | admin-ui/tests/browser/legacy-editor.spec.ts "global editor sends raw layout JSON and confirms immediate publication" (element editing and "Global veröffentlichen"); admin-ui/tests/browser/editor-lazy-panels.spec.ts "legacy route fetches no store group and shows no store-only section" and "legacy route runs the coverage overlay and the reachability check without the store group" (legacy route: unreachable shelf listed and marked, coverage overlay layer and summary after enabling, no store group request) |

## EP-120 fix-no-truth-warning-for-continuous-only-recordings

Status merged-open-human-tasks (task 0.3 Mensch: Archivreihenfolge gegen EP-64 prüfen, ist offen und besitzt kein Szenario). Quelle: Suche im Testcode, Test gelesen; PR #504.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-120 | Recording quality problems are reported as warnings | Hole in the measurement stream | scripts/field/test_validate_recording.py::TimelineRules.test_gap_of_three_second_synthetic_example ("measurement-gap" at line 5 = t 1016, 14.0 s) and ::TimelineRules.test_measurement_gap (14.0 s, `errors == []` so still valid) |
| EP-120 | Recording quality problems are reported as warnings | Same marker pressed twice at one place | scripts/field/test_validate_recording.py::TimelineRules.test_marker_pressed_twice_at_one_place (M3 at (4.0,5.0) and (4.2,5.1): no `marker-moved`) |
| EP-120 | Recording quality problems are reported as warnings | Marker pressed at two places | scripts/field/test_validate_recording.py::TimelineRules.test_marker_at_two_places (one `marker-moved` naming M3, line 43, names "Zeile 42") |
| EP-120 | Recording quality problems are reported as warnings | Continuous simulated truth | scripts/field/test_validate_recording.py::TimelineRules.test_simulated_track_gives_info_not_warning (codes == only `truth-track`: no `no-truth`, no `marker-moved`; info message has "40 Punkte" and "simulated") |
| EP-120 | Recording quality problems are reported as warnings | External track | scripts/field/test_validate_recording.py::TimelineRules.test_external_track_gives_info (only `truth-track`, message names "external", so no `no-truth`) |
| EP-120 | Recording quality problems are reported as warnings | Measured recording with only a track | scripts/field/test_validate_recording.py::TimelineRules.test_measured_track_keeps_no_truth (codes == `no-truth`, no `truth-track`) |
| EP-120 | Recording quality problems are reported as warnings | Unknown origin is not trusted | scripts/field/test_validate_recording.py::TimelineRules.test_unknown_origin_keeps_no_truth (subTests: /2 schema, no session, origin "lab", no origin: each codes == `no-truth`) |
| EP-120 | Recording quality problems are reported as warnings | Simulated recording without any truth | scripts/field/test_validate_recording.py::TimelineRules.test_simulated_without_any_truth_keeps_no_truth (codes == `no-truth`) |
| EP-120 | Recording quality problems are reported as warnings | Info does not fail strict mode | scripts/field/test_validate_recording.py::CommandLine.test_info_does_not_fail_strict (exit 0 with `--strict`, "Info [truth-track]", no "Warnung", "in Ordnung") and ::CommandLine.test_json_has_infos_and_track_points (`infos` has truth-track, `warnings` empty) |
| EP-120 | Recording quality problems are reported as warnings | Calibration run without markers | scripts/field/test_validate_recording.py::TimelineRules.test_no_truth_not_for_calibration (session role calibration, codes == []) and ::TimelineRules.test_calibration_with_simulated_track_is_silent |
| EP-120 | Recording quality problems are reported as warnings | Warnings are capped | scripts/field/test_validate_recording.py::TimelineRules.test_warning_cap_lists_five_and_counts_all (5 listed, total 40, notes contain "insgesamt 40") |

## EP-107 record-replay-binary-provenance

Status merged-open-human-tasks. Quelle: Tests gelesen, PR #484.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-107 | sim-lab compares the replay binary's provenance with the checked-out tree | Stale binary refused in CI mode | tools/sim-lab/tests/bench/test_provenance_cli.py::test_stale_binary_is_refused_with_require_and_nothing_is_generated (exit 2, both tree ids in stderr, no calls log, no work dir); the other commands: ::test_sensitivity_run_require, ::test_plan_eval_require, ::test_plan_optimize_require, ::test_external_static_path_is_checked_too |
| EP-107 | sim-lab compares the replay binary's provenance with the checked-out tree | Stale binary only warns locally | tools/sim-lab/tests/bench/test_provenance_cli.py::test_stale_binary_only_warns_locally (warning text, exit 0, `replay.provenance.problems` has the `tree mismatch` entry) |
| EP-107 | sim-lab compares the replay binary's provenance with the checked-out tree | Matching binary | tools/sim-lab/tests/bench/test_provenance_cli.py::test_matching_binary_runs_under_require (exit 0, `problems` == []); tools/sim-lab/tests/bench/test_provenance.py::test_match_has_no_problems, ::test_verify_match_under_require |
| EP-107 | sim-lab compares the replay binary's provenance with the checked-out tree | Old binary without --version | tools/sim-lab/tests/bench/test_provenance_cli.py::test_old_binary_without_version (require: exit 2 and `unstamped`; warn: exit 0, `replay.provenance` null); tools/sim-lab/tests/bench/test_provenance.py::test_verify_old_binary |
| EP-107 | sim-lab compares the replay binary's provenance with the checked-out tree | Invalid policy | tools/sim-lab/tests/bench/test_provenance_cli.py::test_invalid_policy_is_exit_2 (exit 2, `warn`, `require`, `off` in stderr); tools/sim-lab/tests/bench/test_provenance.py::test_invalid_policy_names_the_allowed_values |
| EP-107 | The result and the reports record the provenance | Old result still valid | tools/sim-lab/tests/bench/test_result_schema.py::test_valid_samples_pass (minimal, stub-run and small-simulated carry no `replay.provenance`), ::test_provenance_null_and_unstamped_are_valid |
| EP-107 | The result and the reports record the provenance | Provenance does not influence the gate | tools/sim-lab/tests/bench/test_result_schema.py::test_results_differing_only_in_the_replay_block_give_the_same_check (same exit code, stdout and stderr for different `replay.provenance` and `replay.sha256`) |
| EP-107 | indooro-replay reports the source it was built from | Stamped build | partial: IndooroReplayTests/ReplayCLIExitCodeTests::testVersionPrintsOneStampLineAndExitsWith0 asserts one line, exit 0 and the pattern, but runs the binary as built (unstamped unless stamped) and does not compare `tree=` with git or require `dirty=false`; tools/sim-lab/tests/bench/test_stamp_script.py::test_clean_checkout_is_stamped_with_tree_and_commit asserts the script writes tree == `git rev-parse HEAD:<dir>` and `dirty=false` in a temporary repository; the real stamped build is checked only by the CI step `indooro-replay --version` in benchmark.yaml and plan-eval.yaml (no assertion) and Mensch 5.3 |
| EP-107 | indooro-replay reports the source it was built from | Unstamped developer build | partial: IndooroReplayTests/ReplayCLIExitCodeTests::testVersionPrintsOneStampLineAndExitsWith0 accepts `tree=unstamped` and exit 0 but does not require it; tools/sim-lab/tests/bench/test_stamp_script.py::test_unstamped_output_equals_the_committed_default pins the committed `BuildStamp.swift` default to the script's unknown output; no test builds without the script and asserts `tree=unstamped` |
| EP-107 | indooro-replay reports the source it was built from | Version does not disturb the existing call | IndooroReplayTests/ReplayCLIExitCodeTests::testWithoutArgumentsTheUsageIsStillPrintedWithExitCode2AndMentionsVersion, ::testVersionIgnoresEveryOtherArgument, ::testHelpStillExitsWith0, ::testWithoutLayoutTheUsageIsPrintedAndTheExitCodeIs2 (the tests skip when `indooro-replay` is not built next to the test bundle) |
| EP-107 | The stamp script describes the checkout and ignores its own file | Dirty tree | tools/sim-lab/tests/bench/test_stamp_script.py::test_tracked_change_is_dirty (`dirty` true), ::test_untracked_file_is_dirty, ::test_the_stamp_file_itself_never_makes_the_tree_dirty, ::test_ignored_files_are_not_dirty |
| EP-107 | The stamp script describes the checkout and ignores its own file | Running twice | tools/sim-lab/tests/bench/test_stamp_script.py::test_running_twice_is_idempotent (byte-identical, `dirty` false) |
| EP-107 | The stamp script describes the checkout and ignores its own file | No git | tools/sim-lab/tests/bench/test_stamp_script.py::test_without_git_everything_is_unknown_and_exit_is_0 (`unstamped`, `unknown`, `unknown`, exit 0) |

## EP-85 add-read-only-editor-mode-for-viewers

Status merged-open-human-tasks (task 4.4 Mensch: Rollen prüfen, Banner-Wortlaut und 403 bei erzwungenem POST mit echtem Keycloak-Nutzer). Quelle: Suche im Testcode, Test gelesen; PR #513, CI admin-ui-browser job 146335490332 (editor-read-only.spec.ts 11 passed).

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-85 | Layout editor opens read-only for roles that cannot write | Viewer opens the editor of the assigned store | admin-ui/tests/browser/editor-read-only.spec.ts "shows the plan and the banner, and offers no write control" (all layers listed, role=status banner "Nur Lesen", no Speichern, Veröffentlichen, JSON importieren, Grundriss importieren or Neues Layout button, no note field) |
| EP-85 | Layout editor opens read-only for roles that cannot write | Drag and keyboard do not change the layout | admin-ui/tests/browser/editor-read-only.spec.ts "drag, Delete, arrows, Ctrl+Z and Ctrl+D leave the layout unchanged" (exported JSON equals loaded layout, save indicator "Nur Lesen", no "Ungespeicherte Änderungen", no dialog) |
| EP-85 | Layout editor opens read-only for roles that cannot write | Viewer can still inspect | admin-ui/tests/browser/editor-read-only.spec.ts "inspect, zoom, export and route preview keep working; the inspector is text" (zoom changes, export equals fixture elements, route preview region visible, inspector dl rows X, Y, Breite, Höhe, Winkel, Kategorie, Bezeichnung equal the fixture shelf, no input, select or textarea); admin-ui/src/editor/readOnlyRender.test.ts "viewer with a selected shelf: inspector shows x, y, rotation, category and label as text and offers no edit action" (dt/dd X 9, Y 8, Breite 4, Höhe 8, Winkel 0, Kategorie 310/1, Bezeichnung) and "viewer inspector shows every fixture element's values as text, for each element type, with no Elementtyp select or input" (entrance, shelf with rotation 270, beacon: dt/dd set equals the fixture values exactly, no input, select or textarea, no Elementtyp select) |
| EP-85 | Layout editor opens read-only for roles that cannot write | No write request and no local draft | admin-ui/tests/browser/editor-read-only.spec.ts "every request is a GET and no local draft exists" (no non-GET request recorded, no localStorage key with DRAFT_KEY_PREFIX) |
| EP-85 | Layout editor opens read-only for roles that cannot write | Unknown role is read-only | admin-ui/src/editor/readOnly.test.ts "isEditorReadOnly is true for the viewer and for unknown or missing roles"; admin-ui/src/editor/readOnlyRender.test.ts "an unknown or missing role renders a read-only editor with the banner" (roles "intern", "", null, undefined: banner role=status, save indicator "Nur Lesen", no Speichern, Veröffentlichen, JSON importieren, Neues Layout, Duplizieren, Löschen, no handle); admin-ui/tests/browser/editor-read-only.spec.ts "an unknown role never reaches a writable editor" (route guard shows the access-denied alert) |
| EP-85 | Layout editor opens read-only for roles that cannot write | Writers and the legacy editor are unchanged | admin-ui/src/editor/readOnlyRender.test.ts "writing roles render the editor unchanged: controls, handles, align group and no banner" (admin, region-manager, store-manager, store-editor via isEditorReadOnly) and "the legacy global editor renders unchanged for an admin" (mode legacy: Global veröffentlichen, JSON importieren, Neues Layout, handles, no banner); admin-ui/tests/browser/editor-read-only.spec.ts "store-editor still sees the controls and saves with a POST" and "store-manager shows no banner and the restore button" |
| EP-85 | Layout editor opens read-only for roles that cannot write | Canvas toolbar and inspector offer no edit action | admin-ui/src/editor/readOnlyRender.test.ts "viewer with a selected shelf: inspector shows x, y, rotation, category and label as text and offers no edit action" (no 90° drehen, Duplizieren, Löschen, Nach hinten, Kopieren, Einfügen, Rückgängig, Wiederholen, Gesperrt, no input, select or textarea) and "viewer with several selected elements: no align button and no group action" (no Ausrichten group); "viewer with a selected shelf: no resize or rotate handle (the gate of EP-85)"; admin-ui/tests/browser/editor-read-only.spec.ts "shows the plan and the banner, and offers no write control" and "drag, Delete, arrows, Ctrl+Z and Ctrl+D leave the layout unchanged" (`.le-handle` count 0) |
| EP-85 | Layout editor opens read-only for roles that cannot write | A change that slips past the UI is dropped | admin-ui/src/editor/readOnly.test.ts "guardReadOnly drops every document change driven by the real model functions" (move, delete, patch, document, replaceDocument, redo, undo dropped; selection-only change passes) and "guardReadOnly keeps the loaded document and an empty history" |
| EP-85 | Layout editor opens read-only for roles that cannot write | Reason is announced | admin-ui/tests/browser/editor-read-only.spec.ts "keyboard: Tab reaches the canvas, which is described by the banner" (canvas aria-describedby text contains "Nur Lesen: Ihre Rolle darf das Layout ansehen"); banner as role=status asserted in "shows the plan and the banner, and offers no write control" |
| EP-85 | Layout editor opens read-only for roles that cannot write | Version list offers no restore to a viewer | admin-ui/tests/browser/editor-read-only.spec.ts "the version list offers Öffnen and Vergleichen but no restore and no note field" (two rows with Öffnen and Vergleichen, no "Als Entwurf wiederherstellen", no Notiz zur Veröffentlichung field) |

## EP-90 add-layout-version-retention

Status merged-open-human-tasks (tasks 0.4, 6.2 Mensch: TD-21 retention count; 5.2 not done: would edit EP-47 files, covered by this change's own MODIFIED delta). Quelle: Suche im Testcode, Test gelesen; PR #503.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-90 | Opt-in retention step for layout versions | Default configuration | RetentionPolicyTest::defaultsRegisterNineStepsInOrderWithEffectiveValues (nine ids, layout-versions value 0, enabled false); RetentionPolicyTest::layoutVersionsStepIsOffByDefaultAndEnabledWhenPositive (id, target, value 0, enabled false, property) |
| EP-90 | Opt-in retention step for layout versions | Negative value | RetentionPolicyTest::negativeLayoutVersionsValueIsRejectedWithThePropertyName (validate() throws, message names the property; onStart calls validate(), the start hook itself is not tested for this property) |
| EP-90 | Opt-in retention step for layout versions | Step is skipped when off | DataRetentionJobTest::layoutVersionsStepIsSkippedAtZero (purgeAll never called, no runLog entry for layout-versions) |
| EP-90 | Opt-in retention step for layout versions | Failure of the step does not stop the others | DataRetentionJobTest::failingLayoutVersionsStepIsRecordedFailedAndLaterStepsStillRun (layout-versions not ok, audit-actors still runs) |
| EP-90 | Opt-in retention step for layout versions | Legacy step names the right target | RetentionPolicyTest::legacyStepNamesTheSearchIndexNotTheTable (target "Layout-Index (OpenSearch)"); RetentionResourceTest::adminSeesNineStepsWithDefaults (steps.target[5] OpenSearch, steps.target[6] layout_versions) |
| EP-90 | Retention policy registry | All steps are registered | RetentionPolicyTest::defaultsRegisterNineStepsInOrderWithEffectiveValues (exactly the nine ids in order, enabled flags) |
| EP-90 | Admin retention endpoint | Admin reads the policy | RetentionResourceTest::adminSeesNineStepsWithDefaults (200, nine ids, values, enabled, property, target); RetentionResourceTest::responseContainsOnlyTheSpecifiedKeys (step keys and lastRun keys); RetentionResourceTest::lastRunIsNullUntilRecordedThenFilled (lastRun null, then filled) |
| EP-90 | Admin retention endpoint | Non-admin is refused | RetentionResourceTest::storeManagerIsForbidden (403); RetentionResourceTest::regionManagerIsForbidden (403) |
| EP-90 | Admin retention endpoint | Anonymous is refused | RetentionResourceTest::anonymousIsUnauthorized (401) |
| EP-90 | Layout version history is bounded per store when retention is configured | Old unpublished versions are deleted | LayoutVersionPurgerPostgresTest::oldUnpublishedVersionsAreDeleted (12 rows, N=5: 1 to 7 deleted, 8 to 12 remain) |
| EP-90 | Layout version history is bounded per store when retention is configured | Active version outside the newest N is kept | LayoutVersionPurgerPostgresTest::activeVersionOutsideTheNewestNIsKept (10 rows, active 2, N=3: 2, 8, 9, 10 remain) |
| EP-90 | Layout version history is bounded per store when retention is configured | Published version is kept | LayoutVersionPurgerPostgresTest::publishedVersionIsKeptTogetherWithItsPublicationRow (3, 9, 10 remain; publication row still references version 3) |
| EP-90 | Layout version history is bounded per store when retention is configured | Fresh restore copy is kept | LayoutVersionPurgerPostgresTest::freshRestoreCopyIsKept (version 10 DRAFT with restore note, N=2: 9 and 10 remain, 1 gone). Note: version 10 lies inside the newest 2 anyway, so the restore exception itself is not isolated |
| EP-90 | Layout version history is bounded per store when retention is configured | Off by default | DataRetentionJobTest::layoutVersionsStepIsSkippedAtZero (no purge at 0); LayoutVersionPurgerPostgresTest::keepZeroDeletesNothing (keep 0, 12 rows stay); LayoutVersionRetentionTest::zeroOrNegativeKeepDeletesNothingAndRunsNoQuery (no query, no purge). Note: 12 rows, not 100; default value 0 via RetentionPolicyTest |
| EP-90 | Layout version history is bounded per store when retention is configured | Other stores are not touched | LayoutVersionPurgerPostgresTest::otherStoresAreNotTouched (store A 8 to 12 remain, store B 1, 2, 3 remain, purgeAll(5)) |
| EP-90 | Layout version history is bounded per store when retention is configured | Next version number after a purge | LayoutVersionPurgerPostgresTest::nextVersionNumberAfterAPurgeIsNotReused (`nextVersionNo` 13); ::saveAfterAPurgeTakesTheNumberAfterTheNewestAndNeverAPurgedOne (`StoreLayoutAdminService.saveLayoutVersion` after purging 12 to 5 rows creates version 13); ::restoreAfterAPurgeTakesTheNumberAfterTheNewestAndNeverAPurgedOne (restore creates 13); ::saveAndRestoreKeepCountingUpAcrossRepeatedPurges (13, 14, 15 with purges in between). Run in CI only (needs PostgreSQL) |
| EP-90 | Layout version history is bounded per store when retention is configured | Purged version is not found | LayoutVersionPurgerPostgresTest::purgedVersionIsNotFoundThroughTheApi (purged id, GET /api/stores/{storeId}/layout/versions/{id} gives 404) |
| EP-90 | Layout version history is bounded per store when retention is configured | Locked store is skipped | partial: LayoutVersionRetentionTest::lockTimeoutOfOneStoreLetsOthersRunAndEndsWithFailureNamingSkippedCount (lock error only mocked as WebApplicationException 409; store B purge called; ends with IllegalStateException naming "skipped"; rows of store A and the FAILED record at step level are not asserted) |
| EP-90 | Layout version history is bounded per store when retention is configured | Second run changes nothing | LayoutVersionPurgerPostgresTest::secondRunDeletesNothing (second purge returns 0, 5 rows remain) |

## EP-35 add-device-rssi-offset-calibration

Status merged-open-human-tasks. Quelle: Tests gelesen, PR #507.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-35 | Device offset table format | Round trip | IndooroNavigationTests/DeviceRSSIOffsetTableTests::testRoundTripIsByteIdentical (encode, decode, encode byte-identical, decoded values), ::testEncodingIsSortedAndRoundedToHundredths |
| EP-35 | Device offset table format | Invalid tables are rejected with the field name | IndooroNavigationTests/DeviceRSSIOffsetTableTests::testOriginUnknownMissingAndForeignAreRejected (`origin`), ::testOffsetAbove30IsRejected (`offsetDb`), ::testDuplicateKeyIsRejected (`entries`), ::testMisspelledAndUnknownKeysAreRejectedByName (`offsetdb`), ::testReferenceEntryMustBeZero (`entries`) |
| EP-35 | Offset sign and rebasing | Lookup of an absent receiver | IndooroNavigationTests/DeviceRSSIOffsetTableTests::testLookupOfAbsentReceiverAndSource |
| EP-35 | Offset sign and rebasing | Rebase to another reference | IndooroNavigationTests/DeviceRSSIOffsetTableTests::testRebaseToAnotherReference (A +8.0, B 0.0, C +12.0) |
| EP-35 | Offset sign and rebasing | Rebase without an entry for the new reference | IndooroNavigationTests/DeviceRSSIOffsetTableTests::testRebaseWithoutEntryForNewReferenceFails, ::testRebaseFailsWhenOneSourceHasNoEntryForTheNewReference; IndooroReplayTests/DeviceOffsetsCommandTests::testRebaseToReceiverWithoutEntryExitsWithTwo |
| EP-35 | Paired estimator | Exact offset is recovered | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testExactOffsetIsRecovered (-8.0, sigma 0.0, pairs 40, beacons 4, cells 10) |
| EP-35 | Paired estimator | Outlying keys do not move the median | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testOutlyingKeysDoNotMoveTheMedian |
| EP-35 | Paired estimator | Too little overlap | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testTooLittleOverlapIsRejected (12 keys, `tooFewPairs`, no entry) |
| EP-35 | Paired estimator | Sources are not mixed | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testSourcesAreNotMixed, ::testSourcesAreFittedSeparately |
| EP-35 | Paired estimator | Truth rule | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testTruthRuleHoldReadingsArePairedAndGapReadingsAddNone (hold readings at `minCells` cells x the beacons for `minPairs`, read from `Limits`, give an entry with exactly those pairs/beacons/cells and the exact offset; the 4 gap readings are skipped and add no pair); ::testTruthRuleHoldInterpolationAndGap (gap skipped and counted, `skipped.noTruth` 4); ::testInterpolationWithinTwoSecondsIsUsed asserts the hold and gap rule on `DeviceOffsetTruth.position(at:)` directly; IndooroReplayTests/DeviceOffsetTruthAgreementTests::testHoldCasesAgree pins agreement with `TruthTrack` |
| EP-35 | Paired estimator | Order independence | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testOrderIndependence (shuffled and reversed inputs, identical bytes) |
| EP-35 | Paired estimator | Recovery over seeded noise | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testRecoveryOverSeededNoise (20 seeds, -15..+15 dB, 3 dB noise, 240 pairs, within 1.0 dB) |
| EP-35 | Provenance is preserved and never upgraded | Mixed origins | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testMixedOriginsFail; IndooroReplayTests/DeviceOffsetsCommandTests::testMixedOriginsExitWithTwo |
| EP-35 | Provenance is preserved and never upgraded | Legacy recording | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testLegacyRecordingFailsWithUnknownOrigin |
| EP-35 | Provenance is preserved and never upgraded | Simulated stays simulated | IndooroNavigationTests/DeviceRSSIOffsetEstimatorTests::testSimulatedStaysSimulatedAndExternalStaysExternal |
| EP-35 | Calibrating strategy wrapper | Negative offset raises the value | IndooroNavigationTests/DeviceCalibratedStrategyTests::testNegativeOffsetRaisesTheValue (-80 to -72) |
| EP-35 | Calibrating strategy wrapper | Fractional offset rounds | IndooroNavigationTests/DeviceCalibratedStrategyTests::testFractionalOffsetRounds (-70 to -74), ::testRoundingIsAwayFromZeroOnHalves |
| EP-35 | Calibrating strategy wrapper | Invalid readings pass through | IndooroNavigationTests/DeviceCalibratedStrategyTests::testInvalidReadingsPassThrough (0, 127, also -111 and -19) |
| EP-35 | Calibrating strategy wrapper | Upper clamp | IndooroNavigationTests/DeviceCalibratedStrategyTests::testClampsIntoTheValidRange (-25 to -20) |
| EP-35 | Calibrating strategy wrapper | Source specific entry | IndooroNavigationTests/DeviceCalibratedStrategyTests::testSourceSpecificEntry |
| EP-35 | Calibrating strategy wrapper | Other members are forwarded | IndooroNavigationTests/DeviceCalibratedStrategyTests::testOtherMembersAreForwarded (estimate, calibrate, reconfigure, reset, motion observations, beaconReadings with a probe) |
| EP-35 | No behaviour change without a table | Golden traces unchanged | IndooroNavigationTests/GoldenTraceTests (existing trilateration golden tests, e.g. ::testDemoWalkSeed1, ::testRSSIOnlyRecording) pass with the golden files untouched by this branch (no diff under `NavigationFixtures/golden`); identity without a table: IndooroNavigationTests/DeviceCalibratedStrategyTests::testEmptyAndMissingTableIsIdentity, IndooroReplayTests/DeviceOffsetsReplayTests::testEmptyTableAndZeroOffsetChangeNothing |
| EP-35 | No behaviour change without a table | Reversible shift in replay | IndooroReplayTests/DeviceOffsetsReplayTests::testReversibleShiftGivesIdenticalTicks (tick CSV equal to the original with the table, different without it; exact equality, stricter than the tolerance policy) |
| EP-35 | Replay option and command line | Fit writes a table | IndooroReplayTests/DeviceOffsetsCommandTests::testFitWritesATableAndCheckAcceptsIt (exit 0, origin simulated, offset -8.0, `check` exit 0), ::testFitOutputIsByteIdenticalOnASecondRun; IndooroReplayTests/DeviceOffsetFixtureTests::testFitRecoversTheSimulatedOffset |
| EP-35 | Replay option and command line | Legacy input | IndooroReplayTests/DeviceOffsetsCommandTests::testLegacyRecordingExitsWithTwoAndNamesUnknownOrigin |
| EP-35 | Replay option and command line | Replay shows the correction | IndooroReplayTests/DeviceOffsetsReplayTests::testOutputStatesReferenceOriginAndOffset, ::testOutputWithoutTableSaysSo (library level, text and JSON); ::testReplayShowsTheCorrectionAndTheAbsenceOfOne runs the `indooro-replay --device-offsets` binary (skips when the binary is not built) |
| EP-35 | Tables are labelled by origin and never presented as measurements | Fixture labels | IndooroReplayTests/DeviceOffsetFixtureTests::testNoCommittedTableOrRecordingHasOriginMeasured, ::testReadmeStatesOriginAndGeneratorCommand |
| EP-35 | Tables are labelled by origin and never presented as measurements | App accepts measured tables only | IndooroNavigationTests/DeviceRSSIOffsetTableTests::testAcceptedForAppOnlyForMeasured (the pure function; the app wiring itself is Lokal 6.1, not a scenario) |

## EP-94 add-generator-validator-parity-check

Status merged. Quelle: Suche im Testcode, Test gelesen.

Abbreviations: `Parity` = `service/LayoutDocumentParityTest` (Java; cases run as dynamic tests of `everyCaseMatchesTheFile`, named by case id, from `tools/sim-lab/storegen/parity/layout-document-parity.json`); `PyParity` = `tools/sim-lab/tests/storegen/test_layout_parity.py`; `PyCI` = `tools/sim-lab/tests/storegen/test_parity_ci_paths.py`; `PyVal` = `tools/sim-lab/tests/storegen/test_validate.py`.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-94 | Backend layout rejection rules are covered by the parity inventory | Rejected case carries its rule | Parity::everyCaseMatchesTheFile (dynamic test `id-duplicate`: `publish` asserts status 400, `checkCase` asserts the message ends with the listed literal of `id-duplicate`) |
| EP-94 | Backend layout rejection rules are covered by the parity inventory | Reworded message | LayoutDocumentParityTest::rewordedMessageLiteralFailsNamingTheCase (mutation: listed literal of `id-duplicate` reworded, `checkCase` fails with `parity mismatch: case id-duplicate` and `the message must end with ...`), ::unmutatedControlCasesPass; Parity::everyCaseMatchesTheFile on the real file |
| EP-94 | Backend layout rejection rules are covered by the parity inventory | Element count limit | Parity::everyCaseMatchesTheFile (dynamic tests `elements-5001` rejected with literal of `element-count`, `elements-5000` accepted); PyParity::test_case[elements-5000], [elements-5001] |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Copy and backend agree on every case | Parity::everyCaseMatchesTheFile (all 108 cases plus `case count and summary`, which prints `layout parity: N cases, M divergent`); PyParity::test_case (all cases), ::test_case_count_and_summary (prints the same line) |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Backend rule tightened | LayoutDocumentParityTest::wrongExpectJavaAcceptFailsNamingTheCase and ::wrongExpectJavaRejectFailsNamingTheCase (mutation: `expect.java` flipped, fails with `parity mismatch: case <id>` naming expected and actual verdict); tools/sim-lab/tests/storegen/test_layout_parity.py::test_case_fails_naming_the_case_when_expect_python_is_wrong_accept, ::..._wrong_reject (mutation: `expect.python` flipped, `parity mismatch: case <id>`), ::test_case_passes_for_the_unmutated_control_cases |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Falling case count | LayoutDocumentParityTest::fewerCasesThanMinCasesFails (mutation: `minCases` = count + 1, message names both numbers); tools/sim-lab/tests/storegen/test_layout_parity.py::test_case_count_below_min_cases_fails_with_both_numbers, ::test_deleting_a_case_below_min_cases_fails (107 cases against minCases 108); real-file check stays in Parity (`case count and summary`) |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Cases agree in count | partial: Parity (`case count and summary`) and PyParity::test_case_count_and_summary both print the case count of the one fixture file, so N is equal by construction; no test compares the two printed numbers or the 5 separately reported generator fixtures count in the summary line |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Non-object layout does not crash the copy | PyParity::test_case[top-array], [top-string], [top-null], [top-number] and PyVal::test_validate_non_object_layout_is_a_finding (`[1]`, `"x"`, `None`, `42`) assert a non-empty list without exception and that every finding has the code `E_BACKEND_RULE`; Parity::everyCaseMatchesTheFile `top-array` asserts the backend 400 (`layout-not-object`)
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Text length counts UTF-16 units | Parity::everyCaseMatchesTheFile (`label-emoji-100` accept, `label-emoji-101` reject `text-field`); PyParity::test_case[label-emoji-100], [label-emoji-101]; PyVal::test_validate_text_length_counts_utf16_units |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Numeric layout code is rejected without a category | Parity::everyCaseMatchesTheFile (`no-category-numeric-layoutcode`, reject `shelf-targets-need-category`); PyParity::test_case[no-category-numeric-layoutcode]; PyVal::test_validate_routing_product_targets_need_category (`layoutCode` 5) |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Copy accepts what the backend rejects | Parity::everyCaseMatchesTheFile and PyParity::test_case (`category-nbsp-prefix`, `" 1/2"`, both expect reject); PyVal::test_validate_routing_trim_keeps_no_break_space (U+00A0 prefix rejected, control characters trimmed) |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Unicode digits are not accepted in a shelf section | Parity::everyCaseMatchesTheFile and PyParity::test_case (`category-unicode-digit`, `"1/2٣"`, both reject `shelf-category-pattern`); PyVal::test_validate_routing_ascii_digits_only |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Product targets without a category are rejected | Parity::everyCaseMatchesTheFile and PyParity::test_case (`no-category-layoutcode`, empty `category` plus `layoutCode` `"1/2/3/4"`, both reject `shelf-targets-need-category`); PyVal::test_validate_routing_product_targets_need_category |
| EP-94 | The generator's copy of the backend document rules is pinned by shared parity cases | Committed generator layouts are publishable | Parity::committedGeneratorLayoutsArePublishable (asserts exactly 5 `*.layout.json` files in `storegen/fixtures`, each accepted by the publish sequence) |
| EP-94 | Every rejection rule of the backend validator is listed, and every difference is registered | New backend rejection is not in the inventory | tools/sim-lab/tests/storegen/test_layout_parity.py::test_a_new_java_rejection_is_reported_with_literal_and_line inserts a `throw badRequest(...)` into the real source and asserts the report names the literal and line 10; ::test_extractor_reads_plain_and_concatenated_calls; ::test_inventory_equals_java_source on the real source
| EP-94 | Every rejection rule of the backend validator is listed, and every difference is registered | Reworded message with overlapping tail | tools/sim-lab/tests/storegen/test_layout_parity.py::test_a_reworded_literal_with_overlapping_tail_is_new_and_gone rewords ` ist erforderlich.` in the real source (new and gone both reported) and adds a literal that only contains it (reported as new); ::test_inventory_equals_java_source
| EP-94 | Every rejection rule of the backend validator is listed, and every difference is registered | Unparsable rejection site | PyParity::test_extractor_fails_on_multi_line_call (`ExtractError` matching `cannot parse rejection at line 2`, no `IndexError`), ::test_extractor_fails_on_non_literal_argument, ::test_extractor_fails_on_foreign_throw |
| EP-94 | Every rejection rule of the backend validator is listed, and every difference is registered | Divergence without a register entry | tools/sim-lab/tests/storegen/test_layout_parity.py::test_divergent_case_without_register_entry_fails_naming_the_case (crafted case java reject, python accept, no `divergence`, fails naming `case crafted`); ::test_file_structure on the real file; LayoutDocumentParityTest::fileIsStructurallySound
| EP-94 | Every rejection rule of the backend validator is listed, and every difference is registered | Stale divergence | tools/sim-lab/tests/storegen/test_layout_parity.py::test_cited_divergence_whose_verdicts_agree_fails_as_stale (crafted case citing D-01 with agreeing verdicts fails with `stale divergence D-01`; consistent cases pass); ::test_file_structure on the real file; LayoutDocumentParityTest::fileIsStructurallySound
| EP-94 | Every rejection rule of the backend validator is listed, and every difference is registered | Intentional divergences are visible | PyParity::test_storegen_md_lists_the_divergence_ids (set of `D-nn` ids equals the file) and ::test_storegen_md_lists_what_is_not_mirrored_and_how_it_closes (each D-row in `tools/sim-lab/docs/STOREGEN.md` has filled reason, generator impact and closing step)
| EP-94 | Parity checks run when either side changes | Validator-only change runs the Python side | PyCI::test_sim_lab_workflow_runs_when_only_the_java_side_changes (`LayoutDocumentValidator.java` and `LayoutDocumentParityTest.java` in `push.paths` and `pull_request.paths` of `sim-lab.yaml`) |
| EP-94 | Parity checks run when either side changes | Fixture-only change runs the Java side | PyCI::test_backend_filter_runs_when_only_the_fixtures_change (`ci.yaml` `filters.backend` has `tools/sim-lab/storegen/parity/**` and `tools/sim-lab/storegen/fixtures/**`, not `tools/sim-lab/**`) |

## EP-127 drop-unassertable-process-scenarios-from-specs

Status in-progress (PR open). Quelle: Test gelesen, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNetworkingTests/EndpointRequestTests.swift`. Die Zeile entsteht durch das eine Szenario, das diese Aenderung hinzufuegt.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-127 | iOS app consumes a fixed set of anonymous routes | Store list request is built | IndooroNetworkingTests/EndpointRequestTests::testListStores (GET, path `/mobile/stores`, `httpBody` nil, retry `.idempotentRead`) |

## EP-118 extend-pdf-decoded-size-guard-to-patterns-and-type3

Status merged-open-human-tasks (task 0.3 Mensch). Scope narrowed to font programs and Type 3 glyph procedures; also fixes the EP-108 JPEG2000 regression (raw COS XObject walk). Quelle: Suche im Testcode, Test gelesen; PR #508.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Type 3 glyph procedure bomb is rejected | service/PdfImportServiceBudgetTest::type3GlyphProcedureBombIsRejectedAsMemory (`parseDetailed` and `importFromPdf` both throw reason MEMORY; an OutOfMemoryError would fail the test) |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Embedded font program bomb is rejected | service/PdfImportServiceBudgetTest::fontFileBombIsRejectedAsMemory (`/FontFile2`, MEMORY); ::type0DescendantFontBombIsRejectedAsMemory (descendant font, MEMORY); ::fontInsideFormBombIsRejectedAsMemory (font in form resources, MEMORY) |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Cycle and nesting of forms with fonts are rejected | service/PdfImportServiceBudgetTest::formCycleWithFontIsRejectedAsMemory (self-reachable form, MEMORY); ::fontChainOver16IsRejectedAsMemory (17 nested forms, MEMORY) |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Legitimate fonts below the caps are parsed | service/PdfImportServiceBudgetTest::sharedFontAndType3On50PagesAreCountedOnceAtAboutThreeMiB (50 pages, one 3 MiB font and one small Type 3 font: parses with total cap 3 MiB + 256 KiB, is rejected MEMORY with total cap 3 MiB - 1, so the font is counted once at about 3 MiB); ::sharedFontOnFiftyPagesIsCountedOnce; ::legitimateType3FontIsParsed |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Total cap applies across fonts and pages | service/PdfImportServiceBudgetTest::distinctFontsSumOverTheTotalCap (six pages with six distinct 25 MiB fonts, MEMORY) |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Stream kinds the stripper does not read are not rejected | service/PdfImportServiceBudgetTest::patternAndImageStreamsAreNotDecoded (tiling pattern and image of 200 MiB each parse without exception) |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Every glyph procedure counts, also when the shown code has a width | service/PdfImportServiceBudgetTest::type3ProcedureWithWidthsIsNotDecoded (20 MiB procedure with `/Widths` parses, 200 MiB procedure MEMORY) |
| EP-118 | The decoded-size guard covers Type 3 glyph procedures and embedded font programs | Images are never decoded by the guard | service/PdfImportServiceBudgetTest::repositoryBelegplanPdfsAreParsed (`Demo_Belegplan.pdf` and `Belegplan_ocr.pdf` parse without exception) |

## EP-87 add-lab-aisle-correctness-metric

Status merged. Quelle: Tests gelesen, PR #518.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-87 | Evaluation results report aisle correctness from positions only | Estimate in the same aisle is correct | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::8 correct, 1 wrong, 1 undecided of 10 epochs (epochs 10, correct 8, wrong 1, undecided 1, failed 0, correctShare 0.8, four shares sum to 1) |
| EP-87 | Evaluation results report aisle correctness from positions only | A failed estimate counts in the denominator | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::a failed estimate counts in the denominator (failed 2, correctShare 0.8, not 1) |
| EP-87 | Evaluation results report aisle correctness from positions only | Truth outside every aisle is reported but not counted | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::truth outside every aisle is reported but not counted (truthOutsideAisle 2, all.epochs 10) |
| EP-87 | Evaluation results report aisle correctness from positions only | Non-finite estimate does not crash | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::a non-finite estimate counts as undecided and does not throw |
| EP-87 | Aisle segments come from the shared spatial model | CLI derives the model from the layout file | tools/beacon-lab/src/cli/headless.test.ts::--layout with a two-aisle layout gives results[0].aisle.model.aisleCount 2; tools/beacon-lab/src/cli/main.test.ts::--layout: results[0].aisle with the model of the layout file, labelled simulated, no gate |
| EP-87 | Aisle segments come from the shared spatial model | Wrapped layout documents are accepted | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::aisleModelFromLayoutDocument accepts wrapped layout documents and gives the model of the unwrapped one; tools/beacon-lab/src/cli/headless.test.ts::the model is derived from a wrapped layout document too |
| EP-87 | Walking epochs are reported separately from holds | Hold epochs are excluded from the walking figure | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::walking epochs are reported separately from holds (walking.correctShare 1, all.correctShare 10/15), ::without holds both figures are equal |
| EP-87 | Missing layout or aisles gives no figure and says why | No layout document leaves results unchanged | tools/beacon-lab/src/positioning/pipeline.test.ts::without a model the result object has no `aisle` key and the same configHash as before (result equal apart from computedAt); tools/beacon-lab/src/cli/main.test.ts::--demo-plan: no aisle key and one info line on stderr; tools/beacon-lab/src/cli/headless.test.ts::without a layout file (demo plan) there is no aisle key and no layout document; tools/beacon-lab/src/cli/golden.test.ts::weighted-centroid on the synthetic sample matches samples/cli/expected-weighted-centroid.json |
| EP-87 | Missing layout or aisles gives no figure and says why | Layout without aisles | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::a layout without aisles gives zero epochs, null shares and the note; tools/beacon-lab/src/positioning/pipeline.test.ts::a layout without aisles gives zero epochs and the note |
| EP-87 | Missing layout or aisles gives no figure and says why | Scale other than one metre per cell | tools/beacon-lab/src/positioning/pipeline.test.ts::a scale other than 1 m per cell adds the cell-grid warning, scale 1 does not |
| EP-87 | Aisle figures carry origin and uncertainty, and set no threshold | Few epochs are exploratory | tools/beacon-lab/src/positioning/aisleCorrectness.test.ts::30 epochs are exploratory, 100 are not; tools/beacon-lab/src/report/aisle.test.ts::flags few epochs as not reliable and shows no pass/fail mark ("nicht belastbar|explorativ") |
| EP-87 | Aisle figures carry origin and uncertainty, and set no threshold | Simulated run is labelled | tools/beacon-lab/src/ui/pages/PositioningPage.test.tsx::a simulated run shows SIMULIERT next to the aisle figure (EP-87), ::with a layout document it shows the row 'Im richtigen Gang' with origin and Lab-Näherung, no pass/fail (EP-87); tools/beacon-lab/src/report/aisle.test.ts::has a row 'Im richtigen Gang' with share, interval and epoch count, ::flags few epochs as not reliable and shows no pass/fail mark; tools/beacon-lab/src/report/aisle.test.ts::CSV gets aisle_correct_share, aisle_epochs, aisle_walking_correct_share and aisle_label with `aisle` (last cell `SIMULIERT · Lab-Näherung`, with and without runs); tools/beacon-lab/src/cli/main.test.ts::--format csv gets the aisle columns only with a layout (CLI row ends with `SIMULIERT · Lab-Näherung`) |
| EP-87 | Aisle figure is visible in the Lab and the exports | Report table row | tools/beacon-lab/src/report/aisle.test.ts::has a row 'Im richtigen Gang' with share, interval and epoch count |
| EP-87 | Aisle figure is visible in the Lab and the exports | CSV without aisle keeps its columns | tools/beacon-lab/src/report/aisle.test.ts::CSV header is unchanged without `aisle`, and has no aisle column; tools/beacon-lab/src/cli/main.test.ts::--format csv gets the aisle columns only with a layout |

## EP-123 return-problem-envelope-for-admin-bulk-and-index-errors

Status merged-open-human-tasks (keine offene getaggte Task; 3.4 Mensch-Tag ist erledigt). Quelle: Suche im Testcode, Test gelesen; PR #521.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-123 | Admin bulk import answers a transport failure with the error envelope | Transport failure during a bulk import | AdminProductBulkTest::transportFailureReturns503WithUnknownRowsAndIsNotCached (503, code SERVICE_UNAVAILABLE, correlationId notNull, unknown 2, rows[0].status unknown) |
| EP-123 | Admin bulk import answers a transport failure with the error envelope | Retry with the same idempotency key after a transport failure | AdminProductBulkTest::transportFailureReturns503WithUnknownRowsAndIsNotCached (second POST 200, Idempotent-Replay absent, saved 2, indexProducts called twice) |
| EP-123 | Admin bulk import answers a transport failure with the error envelope | Problem media type on request | resource/admin/AdminProductBulkTest::transportFailureHonoursProblemJsonAccept (503 with `Accept: application/problem+json`: Content-Type, status, code SERVICE_UNAVAILABLE, correlationId, title, type, instance, `unknown`, no exception text; the members equal those of the plain `application/json` answer) |
| EP-123 | Search index maintenance answers an unreachable OpenSearch with CATALOG_UNAVAILABLE | Reindex while OpenSearch is down | AdminIndexResourceTest::unreachableOpenSearchOnReindexReportsServiceUnavailableWithoutInternals (503, CATALOG_UNAVAILABLE, body without "timed out") |
| EP-123 | Search index maintenance answers an unreachable OpenSearch with CATALOG_UNAVAILABLE | Activate while OpenSearch is down | AdminIndexResourceTest::unreachableOpenSearchOnActivateReportsServiceUnavailableWithoutInternals (503, CATALOG_UNAVAILABLE, body without "timed out") |
| EP-123 | Search index maintenance answers an unreachable OpenSearch with CATALOG_UNAVAILABLE | Count mismatch after the copy | resource/AdminIndexResourceTest::reindexCountMismatchKeepsInternalServerError (500 with the whole envelope: code INTERNAL_ERROR, status, title, type, instance, correlationId, no internal message) |

## EP-126 make-runaway-pdf-parse-threads-visible

Status merged-open-human-tasks (task 0.3 Mensch: Team-Entscheid, offen, besitzt kein Szenario). Quelle: Suche im Testcode, Test gelesen; PR #526.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-126 | Abandoned and rejected parses are visible to the operator | Timed-out parse that ignores the interrupt is counted until it ends | PdfImportServiceBudgetTest::abandonedParseIsCountedUntilItEnds (TIME; abandoned 1, gauge 1, WARN "abandoned"; after release gauge 0, counter 1, INFO "body ended") |
| EP-126 | Abandoned and rejected parses are visible to the operator | Saturated pool counts a rejection and logs once per episode | PdfImportServiceBudgetTest::rejectionsAreCountedAndLoggedOncePerEpisode (3x BUSY, rejected 3, exactly one WARN "pool saturated"; new line after next saturation) |
| EP-126 | Abandoned and rejected parses are visible to the operator | Parse that finishes in time changes nothing | PdfImportServiceBudgetTest::parseThatFinishesInTimeChangesNothing (result returned, counters and gauge 0) |
| EP-126 | Abandoned and rejected parses are visible to the operator | Queued parse that times out is not abandoned | PdfImportServiceBudgetTest::queuedParseThatTimesOutIsNotAbandoned (abandoned 1, gauge 1, queued body never started) |
| EP-126 | Abandoned and rejected parses are visible to the operator | Service without a meter registry still works | PdfImportServiceBudgetTest::serviceWithoutRegistryStillWorks (no exception, WARN abandoned, INFO ended, WARN pool saturated logged) |

## EP-131 make-aisle-label-at-total-for-non-finite-input

Status merged-open-human-tasks (task 3.4 Mensch: archive order after EP-87). Quelle: Suche im Testcode, Test gelesen; PR #532.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-131 | Aisle label lookup is total | NaN coordinate is in no aisle | tools/beacon-lab/src/spatial/spatialModel.test.ts "aisleLabelAt is total > NaN in either coordinate gives 0 and aisleAt gives null" (NaN x, NaN y, both NaN: `toBe(0)` and `aisleAt` `toBeNull()`) |
| EP-131 | Aisle label lookup is total | Infinite coordinate is in no aisle | tools/beacon-lab/src/spatial/spatialModel.test.ts "aisleLabelAt is total > Infinity in either coordinate gives 0" (it.each Infinity, -Infinity in x and y: `toBe(0)`, `aisleAt` null) |
| EP-131 | Aisle label lookup is total | Finite input is unchanged | tools/beacon-lab/src/spatial/spatialModel.test.ts "aisleLabelAt is total > finite input is unchanged: aisle non-zero, shelf 0, outside the grid 0" (inside aisle `toBe(1)`, plus shelf and outside-grid 0) |

## EP-119 consolidate-backend-test-service-reachability-probes

Status merged-open-human-tasks. Quelle: Tests gelesen, CI `backend-test` 146353010858 von PR #525.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-119 | Backend tests probe service ports through one helper | Probe of a listening port | testsupport/ServiceProbeTest::listeningPortIsReachable (asserts true for `isReachable` and `isLocalReachable`); partial: the closing of the probing socket is not asserted by any test (try-with-resources in `ServiceProbe`, read only) |
| EP-119 | Backend tests probe service ports through one helper | Probe of a closed port | testsupport/ServiceProbeTest::closedPortIsNotReachableAndDoesNotThrow; further false cases ::unresolvableHostIsNotReachable, ::unroutableHostIsNotReachable |
| EP-119 | Backend tests probe service ports through one helper | OpenSearch probe uses the local 500 ms probe | testsupport/OpenSearchAvailabilityTest::probeIsTrueForAListeningPortAndFalseAfterClose |
| EP-119 | Backend tests probe service ports through one helper | A new inline probe fails the guard | testsupport/ServiceProbeGuardTest::inlineProbeIsReportedWithFileAndLine (file:line, text names `ServiceProbe`), ::fullyQualifiedSocketIsReported, ::lineNumbersSurviveStrippedComments |
| EP-119 | Backend tests probe service ports through one helper | The allow list and comments do not trigger the guard | testsupport/ServiceProbeGuardTest::ownerAndAllowListedFileAreNotReported, ::commentsAndStringLiteralsAreNotReported |
| EP-119 | Backend tests probe service ports through one helper | The real test tree is clean | testsupport/ServiceProbeGuardTest::testTreeHasNoPrivateProbe |
| EP-119 | Backend tests probe service ports through one helper | Outcomes of the converted classes are unchanged | partial (CI job 146353010858 per-class `Tests run` equal to baseline job 146274906320, `Skipped: 0` for the OpenSearch classes and DemoStoreSeederPostgresTest, suite 1906/0/0/1; task 3.2); no persistent test compares outcomes |
| EP-119 | Backend tests probe service ports through one helper | Unreachable service keeps the CI rule after conversion | partial (decision logic by testsupport/OpenSearchAvailabilityTest::unreachableWithoutCiIsSkippedWithReasonNamingThePort, ::unreachableInCiFailsWithPortAndClassName; the per-class skip/fail runs of SearchQualityTest, ProductWriteVisibilityIntegrationTest, BelegplanImportOpenSearchTest are the one-time local check task 3.3, no test runs a converted class without OpenSearch) |

## EP-121 stabilize-ios-store-card-opening-in-ui-tests

Status merged-open-human-tasks (open: 6.2 number of consecutive green runs, 6.3 Lokal, 6.4 Mensch). Quelle: Suche im Testcode, Test gelesen, CI-Logs von #524 gelesen.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-121 | UI test readiness waits cope with slow simulator runs | One slow evaluation does not end the wait | IndooroUITestReadinessTests/ReadinessWaiterTests::testSlowFirstEvaluationDoesNotEndTheWait (29 s false, then true: `ready`, trace of 2); ::testSlowEvaluationPastBudgetStillGetsTheMinimumNumberOfLooks |
| EP-121 | UI test readiness waits cope with slow simulator runs | A condition that never holds ends by budget after the minimum | IndooroUITestReadinessTests/ReadinessWaiterTests::testNeverTrueEndsByBudgetAfterMinimumEvaluations (reason `budgetAfterMinimum`, at least 3 evaluations, stops at the first evaluation ending at or after 30 s) |
| EP-121 | UI test readiness waits cope with slow simulator runs | Slow evaluations end by the hard cap | IndooroUITestReadinessTests/ReadinessWaiterTests::testSlowEvaluationsEndByHardCapAfterThree (60 s each: reason `hardCap`, 3 evaluations, a fourth never starts) |
| EP-121 | UI test readiness waits cope with slow simulator runs | Waiter terminates when the clock does not advance | IndooroUITestReadinessTests/ReadinessWaiterTests::testStoppedClockEndsAfterTwoHundredEvaluations (reason `hardCap`, 200 evaluations); ::testBackwardsClockIsClampedToZeroElapsed |
| EP-121 | UI test readiness waits cope with slow simulator runs | Failure text carries the trace | partial: IndooroUITestReadinessTests/ReadinessWaiterTests::testSummaryContainsCountAndDurationsAndNoMockHint asserts the waiter summary (`3 Auswertungen`, 29.1/33.0/31.5 s, 150 s, no `Mock läuft`); the helper message in `MCindooroAppUITests/UITestSupport.swift` that embeds this summary has no test (UI-test code, compiled only by the macOS CI job) |
| EP-121 | UI test readiness waits cope with slow simulator runs | A late card is reported as late | **fehlt** (the late re-check in `UITestSupport.openStoreLayout` runs only when a UI test fails; no test forces a timed-out wait with a card that appears during the diagnostics; assertable with a `-uiTesting` hook that delays the store card, test owed in the swift lane) |
| EP-121 | UI test readiness waits cope with slow simulator runs | Readiness trace is visible in CI | partial: IndooroUITestReadinessTests/ReadinessWaiterTests::testTraceLineForReadyAndTimedOut asserts the exact line format; CI-Schritt evidence: swift-tests jobs 146352708719 and 146366300235 (two consecutive green runs on #524) each log 8 `READINESS karte-filialkarte ready` lines and 35 `READINESS` lines in total; no check counts one line per call |

## EP-125 prove-jqwik-shrinking-and-seed-replay

Status merged (open: 2.2 full mvn test, proven by CI backend-test on 5e21b75b). Quelle: Suche im Testcode, Test gelesen; PR #539.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-125 | Failure reporting and replay of property tests are proven by a deliberate failure | Deliberately failing property reports a shrunk sample and a seed | testsupport/JqwikFailureHandlingTest::failureReportsShrunkSampleAndSeedAndReplaysFromDatabaseAndSeed (first run: `Shrunk Sample`, `xs: [10]`, `seed` line via `seedOf`) |
| EP-125 | Failure reporting and replay of property tests are proven by a deliberate failure | Same database replays the same failure | testsupport/JqwikFailureHandlingTest::failureReportsShrunkSampleAndSeedAndReplaysFromDatabaseAndSeed (second run on the same temp database: fails, `xs: [10]`, seed equals S) |
| EP-125 | Failure reporting and replay of property tests are proven by a deliberate failure | Reported seed regenerates the same original sample | testsupport/JqwikFailureHandlingTest::failureReportsShrunkSampleAndSeedAndReplaysFromDatabaseAndSeed (third run with `jqwik.failures.after.default=PREVIOUS_SEED`: seed S and `Original Sample` equal the first run, `xs: [10]`) |
| EP-125 | Failure reporting and replay of property tests are proven by a deliberate failure | Normal test goal does not run the fixture | partial: testsupport/JqwikFailureHandlingTest::fixtureNameIsNotSelectedByTheDefaultSurefirePatterns checks only the class name (no `Test`/`Tests`/`TestCase` suffix, no `$`); no test asserts the THEN (no surefire report for ShrinkingHarnessFixture, build not failing); scripts/ci/test_scenario_gaps.py::PropertyClassesRunWithTheNormalTestGoal::test_surefire_has_no_include_or_exclude_and_no_skip is a static pom check only |

## EP-137 label-lab-aisle-figure-in-csv-export

Status in review (PR draft). Quelle: Tests gelesen; Szenarien aus openspec/changes/archive/2026-12-12-label-lab-aisle-figure-in-csv-export.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-137 | Results CSV labels the aisle figure | Simulated run is labelled in the CSV | tools/beacon-lab/src/report/aisle.test.ts::CSV gets aisle_correct_share, aisle_epochs, aisle_walking_correct_share and aisle_label with `aisle` (SIMULIERT · Lab-Näherung, header count equals cell count); tools/beacon-lab/src/cli/main.test.ts::--format csv gets the aisle columns only with a layout |
| EP-137 | Results CSV labels the aisle figure | Mixed list leaves the label empty without a figure | tools/beacon-lab/src/report/aisle.test.ts::a mixed list keeps the columns for every row (empty cells for a result without aisle) (row ends with `,,,,`, same cell count) |
| EP-137 | Results CSV labels the aisle figure | Header without aisle is unchanged | tools/beacon-lab/src/report/aisle.test.ts::CSV header is unchanged without `aisle`, and has no aisle column; tools/beacon-lab/src/cli/main.test.ts::--format csv gets the aisle columns only with a layout (demo plan: no aisle column, no Lab-Näherung) |
| EP-137 | Results CSV labels the aisle figure | Unknown origin is quoted | tools/beacon-lab/src/report/aisle.test.ts::an aisle figure of unknown origin gets a quoted aisle_label cell |

## EP-128 return-problem-envelope-for-availability-bulk-errors
Status in review (PR draft). Quelle: Tests gelesen; Szenarien aus openspec/changes/return-problem-envelope-for-availability-bulk-errors.

## EP-84 add-ci-gates-for-simulated-outputs

Status in review (PR draft #573). Quelle: Tests gelesen; Szenarien aus openspec/changes/add-ci-gates-for-simulated-outputs.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-84 | Every generated simulated output is registered | Unclaimed generated file | scripts/ci/test_check_simulated_outputs.py::RegisterRules::test_unclaimed_file_under_a_root_exits_3_and_names_the_file_and_root; RealRegister::test_real_register_passes_check_register |
| EP-84 | Every generated simulated output is registered | Excluded entry without a reason | scripts/ci/test_check_simulated_outputs.py::RegisterRules::test_excluded_reason_shorter_than_20_characters_exits_2 |
| EP-84 | Every generated simulated output is registered | Covering test was renamed | scripts/ci/test_check_simulated_outputs.py::RegisterRules::test_renamed_covering_test_exits_2_and_names_id_file_and_function; ::test_missing_covering_file_exits_2 |
| EP-84 | Regenerated outputs equal the committed files | Unchanged repository | scripts/ci/test_check_simulated_outputs.py::UnchangedAndMutation::test_unchanged_repository_exits_0_and_lists_every_output_as_equal; CI-Schritt `simulated-outputs.yaml` job fast (tier pr on the real corpus, green) |
| EP-84 | Regenerated outputs equal the committed files | Edited committed output (mutation proof) | scripts/ci/test_check_simulated_outputs.py::UnchangedAndMutation::test_edited_committed_output_is_reported_with_id_path_and_regeneration_command |
| EP-84 | Regenerated outputs equal the committed files | Generator changed without refreshing the output | scripts/ci/test_check_simulated_outputs.py::JsonAndLabel::test_json_difference_names_the_path_and_both_values; UnchangedAndMutation::test_unaffected_entries_are_still_reported_equal |
| EP-84 | Regenerated outputs equal the committed files | Work tree untouched | scripts/ci/test_check_simulated_outputs.py::UnchangedAndMutation::test_work_tree_is_untouched_after_a_failing_run; ::test_out_dir_keeps_regenerated_files_for_an_artefact |
| EP-84 | Regenerated outputs equal the committed files | JSON difference names the path | scripts/ci/test_check_simulated_outputs.py::JsonAndLabel::test_json_difference_names_the_path_and_both_values (`params.p1m_dbm`, -65.0 and -66.0) |
| EP-84 | Non-determinism is excluded or controlled, never ignored | Unpinned numpy | scripts/ci/test_check_simulated_outputs.py::Environment::test_unpinned_numpy_exits_2_and_compares_nothing; ::test_constraints_option_overrides_the_default_file |
| EP-84 | Non-determinism is excluded or controlled, never ignored | Tolerance without reason | scripts/ci/test_check_simulated_outputs.py::RegisterRules::test_float_tolerance_without_reason_exits_2 |
| EP-84 | Non-determinism is excluded or controlled, never ignored | Output without wall-clock content | scripts/ci/test_check_simulated_outputs.py::RealRegister::test_research_json_has_the_eight_keys_and_no_timestamp_or_absolute_path |
| EP-84 | The research results are regenerated in CI on a defined schedule | Only a research output changed | scripts/ci/test_check_simulated_outputs.py::Affected::test_slow_entry_triggers_only_on_its_prpaths; RealWorkflow::test_research_outputs_do_not_trigger_the_fast_tier; CI-Schritt: decide step of job slow (`--affected --tier slow`) |
| EP-84 | The research results are regenerated in CI on a defined schedule | Unrelated pull request | scripts/ci/test_check_simulated_outputs.py::Affected::test_unrelated_file_does_not_trigger; RealWorkflow::test_paths_filter_covers_every_pr_input_and_output_including_the_planner_script (the `paths:` filter itself is evaluated by GitHub) |
| EP-84 | The research results are regenerated in CI on a defined schedule | Path filter covers the register | scripts/ci/test_check_simulated_outputs.py::RealWorkflow::test_paths_filter_covers_every_pr_input_and_output_including_the_planner_script |
| EP-84 | The research results are regenerated in CI on a defined schedule | CI never regenerates in place | scripts/ci/test_check_simulated_outputs.py::RealWorkflow::test_ci_never_regenerates_in_place; ::test_timeouts |
| EP-84 | Committed research results are current and stay labelled simulated | Parameters match the registry | tools/sim-lab/tests/test_research_results_current.py::test_committed_params_equal_the_signal_registry |
| EP-84 | Committed research results are current and stay labelled simulated | Label preserved | scripts/ci/test_check_simulated_outputs.py::JsonAndLabel::test_label_that_changes_is_the_first_difference; ::test_a_regenerated_measured_label_is_never_accepted; tools/sim-lab/tests/test_research_results_current.py::test_committed_label_is_the_simulated_one |
| EP-84 | Committed research results are current and stay labelled simulated | Stale results are detected | scripts/ci/test_check_simulated_outputs.py::JsonAndLabel::test_json_difference_names_the_path_and_both_values; CI-Schritt: run 47765893861 job slow on the stale files, `first difference: params.p1m_dbm: committed -65.0, regenerated -66.0` (PR #573) |

## EP-152 hide-unavailable-products-in-offline-store-package

Status in progress (PR #560). Quelle: Suche im Testcode, Test gelesen. UNAVAILABLE is not specified (TD-26).

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-128 | Product availability bulk answers its errors with the error envelope | Transport failure while writing availability | resource/admin/AdminProductAvailabilityResourceTest::openSearchDownAnswers503WithUnknownRows (503, `code` SERVICE_UNAVAILABLE, `correlationId`, `unknown` 2, `rows[0].status` unknown), ::lookupFailureAnswers503 |
| EP-128 | Product availability bulk answers its errors with the error envelope | Problem media type on request | resource/admin/AdminProductAvailabilityResourceTest::transportFailureHonoursProblemJsonAccept (with `Accept: application/problem+json` and without) |
| EP-128 | Product availability bulk answers its errors with the error envelope | Missing store | resource/admin/AdminProductAvailabilityResourceTest::requestLimitsAndMissingStoreAreRefused (400, `code` STORE_REQUIRED, `status`, `path`, `error`) |
| EP-128 | Product availability bulk answers its errors with the error envelope | Empty list | resource/admin/AdminProductAvailabilityResourceTest::requestLimitsAndMissingStoreAreRefused (400, `code` BAD_REQUEST, `path`, `error` Produktliste ist erforderlich.) |
## EP-152 hide-unavailable-products-in-offline-store-package
Status in progress (PR #560). Quelle: Suche im Testcode, Test gelesen. UNAVAILABLE is not specified (TD-26).
| EP-152 | Catalogue part shows relocated products at their current place | Relocated product | service/offline/OfflinePackageBuilderTest::relocatedProductCarriesTheTargetAsLayoutCode; service/offline/OfflinePackageOpenSearchIntegrationTest::relocatedProductIsShippedAtItsTargetShelf (runs in CI, skips without OpenSearch) |
| EP-152 | Catalogue part shows relocated products at their current place | Relocated product without target | service/offline/OfflinePackageBuilderTest::relocatedProductWithoutTargetKeepsItsHomeLayoutCode (null, empty, blank target) |
| EP-152 | Catalogue part shows relocated products at their current place | Product without availability data keeps its bytes | service/offline/OfflinePackageBuilderTest::productsWithoutAvailabilityDataKeepTheirGoldenBytesAndVersion (literal JSON and SHA-256 produced with the unchanged builder; the `packageVersion` follows from the part version by the manifest formula, pinned by OfflinePackageBuilderTest::manifestHasPartsInFixedOrderAndTheDocumentedVersionFormula) |
| EP-152 | Catalogue part shows relocated products at their current place | Relocation changes the part version | service/offline/OfflinePackageServiceTest::relocationBetweenTwoBuildsChangesOnlyTheCatalogueAndPackageVersion (settable clock, 29 999 ms same, 30 000 ms new) |
| EP-152 | Catalogue part shows relocated products at their current place | Relocation does not add or remove entries | service/offline/OfflinePackageBuilderTest::relocationAddsAndRemovesNoEntryAndKeepsOrderAndCount; ::cataloguePartNeverContainsAvailabilityFields |
## EP-163 reject-non-finite-figures-in-positioning-verdict
Status merged-open-human-tasks (open: 3.4 Mensch, archive order). Quelle: Tests gelesen, Review #581.
| EP-163 | Non-finite figures are never computed | NaN candidate figures | scripts/field/test_positioning_verdict.py::NonFiniteFigureTests::test_nan_candidate_figures_reject_all_runs_and_the_verdict_is_exploratory |
| EP-163 | Non-finite figures are never computed | Infinite figure in either strategy | scripts/field/test_positioning_verdict.py::NonFiniteFigureTests::test_infinite_candidate_p90_is_not_computable; ::test_negative_infinite_baseline_median_is_not_computable |
| EP-163 | Non-finite figures are never computed | Non-finite epoch count | scripts/field/test_positioning_verdict.py::NonFiniteFigureTests::test_non_finite_epoch_count_does_not_count |
| EP-163 | Non-finite figures are never computed | Integer beyond the float range | scripts/field/test_positioning_verdict.py::NonFiniteFigureTests::test_integer_beyond_the_float_range_is_not_computable_and_raises_nothing |
| EP-163 | Non-finite figures are never computed | Legacy schema is covered | scripts/field/test_positioning_verdict.py::NonFiniteFigureTests::test_legacy_v1_engine_nan_is_exploratory; ::test_legacy_v1_infinite_figures_are_not_computable |
| EP-163 | Non-finite figures are never computed | Finite input is unchanged | scripts/field/test_positioning_verdict.py::NonFiniteFigureTests::test_finite_equal_runs_are_still_equivalent (plus reviewer diff of old/new output on the 4 repo comparison files: identical) |
## EP-164 keep-items-before-first-header-in-legacy-pdf-to-json
Status merged. Quelle: Tests gelesen, Review #582, CI backend-test auf e6c2b798.
| EP-164 | Legacy conversion keeps item lines above the first header | Items above the first header are kept | backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest::legacyKeepsItemsAboveFirstHeader (category and meter "?"); ::legacyNoiseAboveFirstHeaderAddsNothing |
| EP-164 | Legacy conversion keeps item lines above the first header | Legacy and detailed parser agree | backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest::legacyAndDetailedParserAgreeOnLayoutCodes |
| EP-164 | Legacy conversion keeps item lines above the first header | A layout code above and below the first header | backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest::legacyDedupKeepsFirstOccurrenceAcrossLeadBlock |
| EP-164 | Legacy conversion keeps item lines above the first header | Text without lead items is unchanged | backend/indooro_server/src/test/java/at/htl/service/PdfImportServiceDetailedTest::legacyTextStartingWithHeaderIsUnchanged |

## EP-117 make-by-ids-endpoint-init-non-trapping

Status in review (PR draft #553). Quelle: Tests gelesen; Szenarien aus openspec/changes/make-by-ids-endpoint-init-non-trapping. `IndooroNetworkingTests` laufen nur im macOS-Job `swift-tests`; bis dahin nicht ausgefuehrt.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-117 | By-ids request refuses more than 100 ids without crashing | 101 distinct ids | IndooroNetworkingTests/ProductsByIdsEndpointTests::testHundredAndOneDistinctIdsThrow; ::testCountIsMeasuredOnDistinctIds (macOS job only) |
| EP-117 | By-ids request refuses more than 100 ids without crashing | Duplicates do not count twice | IndooroNetworkingTests/ProductsByIdsEndpointTests::testDuplicatesDoNotCountTwice (macOS job only) |
| EP-117 | By-ids request refuses more than 100 ids without crashing | Exactly 100 ids | IndooroNetworkingTests/ProductsByIdsEndpointTests::testHundredIdsAreAccepted (macOS job only) |
| EP-117 | By-ids request refuses more than 100 ids without crashing | The limit matches the refresh batch size | IndooroNetworkingTests/ProductsByIdsEndpointTests::testMaxIDsMatchesRefreshBatchSize (macOS job only) |

## EP-165 keep-all-run-origins-in-lab-export-and-reimport

Status in progress (draft PR). Quelle: Tests gelesen; Szenarien aus openspec/changes/archive/2026-12-12-keep-all-run-origins-in-lab-export-and-reimport.

| Change | Requirement | Scenario | Test (Datei::Name) / Status |
|---|---|---|---|
| EP-165 | Campaign bundle round trip keeps every run origin | Every origin survives export and re-load | tools/beacon-lab/src/data/export.test.ts::campaign bundle keeps run origin %s through export and re-load (it.each over real, synthetic, simulated, external, unknown) |
| EP-165 | Campaign bundle round trip keeps every run origin | Missing or foreign origin is still rejected | tools/beacon-lab/src/data/export.test.ts::campaign bundle rejects a run origin that is missing / measured (code bundle-run) |
| EP-165 | CSV and JSON import restore every exported run origin and never turn it into a measurement | Exported samples CSV of each origin re-imports with the same origin | tools/beacon-lab/src/data/export.test.ts::samplesToCsv re-imports a samples CSV of origin %s with the same origin (five origins, origin-column-not-measured for three) |
| EP-165 | CSV and JSON import restore every exported run origin and never turn it into a measurement | Long-format CSV with reference columns keeps its origin | tools/beacon-lab/src/data/export.test.ts::samplesToCsv keeps the origin of a long-format CSV with reference columns |
| EP-165 | CSV and JSON import restore every exported run origin and never turn it into a measurement | Mixed file takes the least-measured origin | tools/beacon-lab/src/data/import.test.ts::JSON import origin column mixed real and simulated takes the least measured; ::orders unknown before synthetic before simulated before external before real |
| EP-165 | CSV and JSON import restore every exported run origin and never turn it into a measurement | Unrecognised value is not guessed | tools/beacon-lab/src/data/import.test.ts::JSON import origin column an unrecognised value is unknown, never guessed; ::ignores empty cells; ::alias (it.each) |
| EP-165 | CSV and JSON import restore every exported run origin and never turn it into a measurement | JSON root origin | tools/beacon-lab/src/data/import.test.ts::JSON import origin column JSON root origin external; ::JSON root unrecognised is unknown |
| EP-165 | CSV and JSON import restore every exported run origin and never turn it into a measurement | JSON root and row origins disagree | tools/beacon-lab/src/data/import.test.ts::JSON import origin column JSON root real with simulated rows is simulated and mixed |
| EP-165 | Import wizard never presets measured data without a statement | Re-imported simulated CSV is not labelled measured | tools/beacon-lab/src/ui/pages/DataPage.test.tsx::DataPage does not label a re-imported simulated CSV as measured |
| EP-165 | Import wizard never presets measured data without a statement | File without origin declaration | tools/beacon-lab/src/ui/pages/DataPage.test.tsx::DataPage imports a CSV through the wizard and stores a run (select unknown, then real); buildRunFromOutcome guesses origin from file name |
| EP-165 | Import wizard never presets measured data without a statement | User choice wins | tools/beacon-lab/src/ui/pages/DataPage.test.tsx::DataPage keeps the user's origin choice over the file's suggestion |
