# Scenario-to-test audit: EP-02, EP-12, EP-15 (2026-12-06)

Scope: every `#### Scenario:` of `define-spatial-store-model`, `add-layout-reachability-validation` and
`add-catalog-import-sessions` (state of `eng/integration` at 583a5b9a). Method: read the spec scenarios, grep the suites
(`spatial/**`, `backend/indooro_server/src/test/**`, `admin-ui/src/**` and `admin-ui/tests/browser/**`, Swift tests),
read the matching test bodies. "Lokal" means the scenario is owned by an open `(Lokal: ...)` task.

## Summary

| Change | Scenarios | Covered before | Lokal-owned (not audited) | Gap before | Tests added | Defects |
|---|---|---|---|---|---|---|
| EP-02 define-spatial-store-model | 39 | 37 | 2 (iOS) | 1 | 1 | 0 |
| EP-12 add-layout-reachability-validation | 24 | 20 | 3 (iOS) | 1 (partial) | 1 | 0 |
| EP-15 add-catalog-import-sessions | 27 | 27 | 0 | 0 | 0 | 0 |
| Total | 90 | 84 | 5 | 2 | 2 | 0 |

Weak spots that stay (covered, but only indirectly), see "Notes": EP-02 "Pull request touches a vector" (structural
test of the workflow file only), EP-15 "Restart" (storage round trip, no real restart).

## EP-02 define-spatial-store-model

Python tests: `spatial/reference/test_spatial_model.py` (class::test). Vector runners in other languages:
`SpatialModelVectorTest.javaDerivationMatchesEveryVectorCase` (Java), `admin-ui/src/editor/spatialModel.test.ts` (TypeScript).

| Scenario | Test |
|---|---|
| Element order does not matter | DerivationScenarios::test_element_order_does_not_matter |
| No stored graph | DerivationScenarios::test_no_stored_graph |
| Fractional grid size | DerivationScenarios::test_fractional_grid_size |
| Degenerate grid | DerivationScenarios::test_degenerate_grid |
| Types on a 6 by 3 grid | DerivationScenarios::test_types_on_6x3_grid |
| Invalid size | DerivationScenarios::test_invalid_size |
| Unrotated fractional position | DerivationScenarios::test_unrotated_fractional_position |
| Thin wall | DerivationScenarios::test_thin_wall |
| Shelf rotated by 90 degrees | DerivationScenarios::test_shelf_rotated_90 |
| Shelf rotated 45 degrees about a grid corner | DerivationScenarios::test_shelf_rotated_45_about_grid_corner |
| Thin rotated wall between two columns | DerivationScenarios::test_thin_rotated_wall_between_two_columns |
| Diagonal obstacle | DerivationScenarios::test_diagonal_obstacle |
| Exact edge contact | DerivationScenarios::test_exact_edge_contact |
| Element outside the grid | DerivationScenarios::test_element_outside_grid |
| Single shelf | DerivationScenarios::test_single_shelf |
| Cells outside the store boundary | DerivationScenarios::test_cells_outside_store_boundary |
| Partial plan with unfinished walls | DerivationScenarios::test_partial_plan_with_unfinished_walls |
| Wall splits the floor | DerivationScenarios::test_wall_splits_the_floor |
| Entrance on free floor | DerivationScenarios::test_entrance_on_free_floor |
| Entrance walled in | DerivationScenarios::test_entrance_walled_in |
| Long side, tie by node id | DerivationScenarios::test_long_side_tie_by_node_id |
| Access angle selects the side | DerivationScenarios::test_access_angle_selects_side |
| Shelf behind a wall | DerivationScenarios::test_shelf_behind_wall |
| Reachable side preferred | DerivationScenarios::test_reachable_side_preferred |
| Two shelf blocks form one vertical aisle | DerivationScenarios::test_two_shelf_blocks_form_one_vertical_aisle |
| Open room has no aisle | DerivationScenarios::test_open_room_has_no_aisle |
| Id stays stable when another aisle is added | DerivationScenarios::test_aisle_id_stays_stable |
| Reference runs all vectors | VectorScenarios::test_reference_runs_all_vectors (+ CI step `run_vectors.py --check`) |
| Malformed vector file | VectorScenarios::test_malformed_vector_missing_expected_fails, ::test_malformed_vector_unknown_provenance_fails |
| Rule change without vector change | VectorScenarios::test_rule_change_without_vector_change_fails |
| Pull request touches a vector | VectorScenarios::test_workflow_runs_on_spatial_paths (structural, see Notes) |
| Divergence scan | DivergenceScenarios::test_divergence_scan_lists_layouts_and_exits_zero |
| Known defect documented | DivergenceScenarios::test_known_defect_anchor_is_blocked_by_java_rule_only |
| Layout is loaded by mobile app (store-layout-management) | Lokal (Swift): `LayoutGraphSnapshotTests`, `RoutingTests`; not run here |
| Physical scale is needed (store-layout-management) | Documentation rule only (README/spec convention, no behaviour); `spatial/README.md` states the scale |
| Distance in metres from layout units | PARTIAL: DerivationScenarios::test_grid_cell_size_is_one_layout_unit (grid has no scale factor); the client distance computation is not tested here — gap stays open |
| Product maps to shelf slot | Vectors `components-and-access.json` via Python, Java and TypeScript runners (access cell next to the shelf, never inside); iOS part Lokal (`UnreachableShelfTests`) |
| Shelf has access angle metadata | DerivationScenarios::test_access_angle_selects_side + vector `access-angle-0-90-180-270` |
| Access cell is derived, not stored | test_no_stored_graph + all three vector runners agree on the same vectors |

## EP-12 add-layout-reachability-validation

Backend: `backend/indooro_server/src/test/java/at/htl/admin/readiness/` (`LayoutReachabilityVectorTest::everyCaseProducesTheExpectedFindings`
runs `spatial/vectors/reachability.json`; TypeScript: `admin-ui/src/editor/reachability.test.ts::every vector case yields ...`).

| Scenario | Test |
|---|---|
| Target on an unreachable shelf (ios) | Lokal (task 6.x, open) |
| Release build (ios) | Lokal (task 6.2, open) |
| Reachable shelf (ios) | Lokal (task 6.x, open) |
| Shelf enclosed by other shelves | vector `shelf-enclosed` (Java + TS) |
| Wall splits the store | vector `wall-splits-store` |
| Order independence | `LayoutReachabilityAnalyzerTest::randomLayoutsAgreeWithNaiveFloodFillAndAreOrderIndependent`; `reachability.test.ts::element order does not change the findings` |
| Region with a target shelf | vector `wall-splits-store-target`; `StoreReadinessReachabilityTest::productMatchedShelfMakesTheIsolatedRegionBlockingAndTheReportRed` |
| Empty region outside the building | vector `empty-region-outside-building`; `StoreReadinessReachabilityTest::withoutAMatchingProductTheRegionIsOnlyAWarning` |
| Three-cell pocket | vector `pocket-three-cells` |
| Entrance opens into a shelf | vector `entrance-blocked-by-shelf` |
| Checkout behind a counter | vector `checkout-enclosed` |
| Gap of 0.6 m between two shelf rows | vector `aisle-gap-half-metre` (0.6 m raw gap rounds to 0.5 m) |
| Normal 2 m aisle | vector `aisle-two-metres` |
| accessAngle points into a wall | vector `access-angle-into-wall` |
| Location of a shelf finding | vector `location-of-shelf-finding`; `StoreReadinessReachabilityTest::jsonKeepsOldFieldsAndOldClientsCanReadIt` |
| Old client | `StoreReadinessReachabilityTest::jsonKeepsOldFieldsAndOldClientsCanReadIt` |
| Oversized grid | vector `grid-too-large`; `LayoutReachabilityAnalyzerTest::largeGridFinishesWithinBudgetAndOversizedGridReturnsImmediately`; browser `editor-reachability.spec.ts::oversized grid says ...` |
| Time bound | `LayoutReachabilityAnalyzerTest::largeGridFinishesWithinBudgetAndOversizedGridReturnsImmediately` |
| Activation with an unreachable shelf | `StoreLayoutDraftLifecycleTest::activationWithEnclosedShelfSucceedsAndCarriesFindings` |
| Draft save | `StoreLayoutDraftLifecycleTest::draftWithEnclosedShelfReturnsReachabilityFindingsAndIsStored` |
| Divergence between implementations | vector `rotated-gap-bounding-box-closes` in the Java and TypeScript runners |
| Closing an aisle | `editor-reachability.spec.ts::enclosed shelf is listed ...` loads the enclosed state (panel, overlay, 1 s) but never moves a shelf. ADDED: `reachability.test.ts::closing an aisle by moving a shelf reports the enclosed shelf within one second` (analysis part of the drag; drag gesture itself still untested) |
| Link from the readiness page | `readiness.spec.ts::readiness page shows a red summary ...` (href with elementId) + `editor-reachability.spec.ts::elementId in the URL selects the element on load` |
| Unreachable shelf on the page | `readiness.spec.ts::readiness page groups reachability findings with coordinates and says so when not computed`; `readiness.test.ts::reachability findings: location text, grouping ...` |

## EP-15 add-catalog-import-sessions

Backend dir `backend/indooro_server/src/test/java/at/htl/admin/catalogimport/` (abbrev. `ci/`), resource tests in `.../resource/admin/`,
UI in `admin-ui/src/` and `admin-ui/tests/browser/`.

| Scenario | Test |
|---|---|
| Preview of an updated file | `ci/CatalogImportApplyTest::createComputesTheSummaryAndWritesNothing`; `CatalogImportPlannerTest::updatedFileHasNewChangedUnchangedMissing`; browser `catalog-import-session.spec.ts::preview shows all five classes ...` |
| Store without layout | `CatalogImportApplyTest::storeWithoutActiveLayoutIsRefusedAndNoSessionExists`; `CatalogImportSessionResourceTest::noActiveLayoutIs409WithCodePrefix` |
| Out-of-scope manager | `CatalogImportSessionResourceTest::foreignStoreIs403`, `::everyEndpointRejectsAForeignStoreWith403` |
| Too many rows | `CatalogImportApplyTest::tooManyRowsAreRefusedAndNothingIsStored` (10 001 -> 400, 10 000 ok) |
| Unknown shelf | `CatalogImportPlannerTest::everyReasonCodeIsReportedWithGermanText`; browser `a row with an unknown shelf is sent to the server ...` |
| Duplicate ids in the file | `CatalogImportPlannerTest::everyReasonCodeIsReportedWithGermanText` (asserts `ID_DUPLICATE_IN_FILE` on both rows) |
| Prefix is not a match | `CatalogImportPlannerTest::prefixOfACategoryIsNotAShelf` |
| Re-import without ids | `CatalogImportPlannerTest::rowWithoutIdAdoptsTheUniqueMatchByNameAndLayoutCode`, `::sameFileTwiceIsAllUnchanged`; `CatalogImportSessionOpenSearchTest::importingTheSame205ProductsTwiceWritesNothingTheSecondTime` |
| Rejected row does not remove | `CatalogImportPlannerTest::rejectedRowNeverMakesItsProductMissing` |
| Apply with removal | `CatalogImportApplyTest::applyWithRemovalLeavesTheExpectedCatalogue`; `CatalogImportSessionOpenSearchTest::missingProductsAreRemovedAndRestoredByRollback` |
| Wrong confirmation | `CatalogImportApplyTest::wrongConfirmationIsRefusedAndNothingIsWritten`; `catalogImportSession.test.ts::a wrong typed removal count ...`; browser `a wrong removal confirmation blocks apply ...` |
| Catalogue changed meanwhile | `CatalogImportApplyTest::catalogueChangedMeanwhileMarksTheSessionStale`, `::layoutChangedMeanwhileMarksTheSessionStale`; resource `staleSessionIs409` |
| Repeat after success | `CatalogImportApplyTest::applyingAnAppliedSessionReplaysWithoutWriting`; resource `applyOfAppliedSessionReplays200` |
| Resume after failure | `CatalogImportApplyTest::interruptedApplyResumesWithOnlyTheRemainingRows`; `CatalogImportSessionOpenSearchTest::resumeAfterAForcedFailureCompletesWithoutDuplicates` |
| OpenSearch commits before timing out | `CatalogImportApplyTest::writeThatCommittedBeforeTimingOutIsVerifiedNotRewritten` |
| Rollback restores prices | `CatalogImportRollbackTest::rollbackRestoresTheCatalogueByHash`; `CatalogImportSessionOpenSearchTest::priceChangeAppliesAndRollbackRestoresTheIdenticalHash` |
| Edited after apply | `CatalogImportRollbackTest::productEditedAfterApplyIsPreservedAndReported` |
| Older session | `CatalogImportRollbackTest::onlyTheNewestAppliedSessionCanBeRolledBack` |
| Retry of a lost create response | `CatalogImportApplyTest::sameKeyAndRowsReplayDifferentRowsConflict`, `::parallelCreateWithTheSameKeyAnswersWithTheWinnersSession`; resource `createReplayAnswers200WithHeader` |
| Restart | `CatalogImportSessionPostgresTest::sessionRowsAndSnapshotRoundTrip` (state is read from PostgreSQL; no JVM restart, see Notes) |
| Script posts an unknown shelf | `AdminProductBulkLayoutCheckTest` |
| Validation switched off | `AdminProductBulkLayoutCheckOffTest` |
| Row without shelf | `catalog-import-session.spec.ts::a row with an unknown shelf ...`, `catalogImportSession.test.ts::rejected rows block apply until they are skipped ...`, `CatalogImportApplyTest::rejectedRowsBlockApplyUntilSkippedExplicitly` |
| Retry after network loss | `catalogImportRunner.test.ts::a 503 block is unknown, a retry reuses its key ...`; `CatalogImportApplyTest::writeThatDidNotCommitIsRetriedOnResume` |
| Wrong file imported | `CatalogImportRollbackTest::rollbackRestoresTheCatalogueByHash`; browser `apply shows progress, then the result and offers rollback ...` |
| Same id in two stores | `OpenSearchStoreScopeTest::indexUsesStoreScopedDocumentIdAndSameProductIdInTwoStoresDoesNotCollide`, `::searchWithStoreCodeAddsFilterAndNeverReturnsOtherStore` |
| Replace by id | `CatalogImportSessionOpenSearchTest::priceChangeAppliesAndRollbackRestoresTheIdenticalHash`; `CatalogImportApplyTest::createComputesTheSummaryAndWritesNothing`/apply tests (CHANGED row keeps id) |

## Defects found

None. No added test failed against the product code.

## Notes

- EP-02 "Pull request touches a vector": only the workflow file is checked textually; whether GitHub runs it on a
  PR is a CI property, verified by the existing workflow runs, not by a test.
- EP-15 "Restart": no test restarts the JVM; the Postgres round trip proves state lives in the database. Accepted.
- EP-12 "Closing an aisle": the drag gesture in the editor canvas has no browser test; the analysis and overlay are covered.
- Test inventory: no new test file was added, so `.github/test-inventory.json` is unchanged and
  `python3 scripts/ci/check_test_inventory.py` stays green.
