# Scenario-to-test audit: EP-41, EP-38, EP-42, EP-20, EP-64 (2026-12-06, third pass)

Scope: every `#### Scenario:` of `add-offline-store-package`, `optimize-shopping-route-order`,
`improve-product-search-relevance`, `add-layout-save-concurrency-and-history` and `harden-field-scripts` (state of
`eng/integration` at 0fdf27b9). Method as in the earlier passes: read the spec scenarios, grep the suites, read the
matching test bodies. Tests added by this audit are marked **NEW**. "Tagged" means an open `(Lokal/Geraet/Mensch)` task
owns it; "deferred" means another change owns it; "partial" means part of the scenario text is not asserted by any test.

## Summary

| Change | Scenarios | Covered before | Tagged / deferred | Partial | Gap before (now covered) | Tests added | Defects |
|---|---|---|---|---|---|---|---|
| EP-41 add-offline-store-package | 28 | 25 | 2 deferred (client change) | 1 | 0 | 0 | 0 |
| EP-38 optimize-shopping-route-order | 25 | 25 | 0 | 0 | 0 | 0 | 0 |
| EP-42 improve-product-search-relevance | 16 | 12 | 0 | 3 | 1 (Response fields) | 9 (7 + 2) | 0 |
| EP-20 add-layout-save-concurrency-and-history | 12 | 11 | 0 | 1 | 0 | 0 | 0 |
| EP-64 harden-field-scripts | 22 | 22 | 0 | 0 | 0 | 3 (requirement without scenario) | 0 |
| Total | 103 | 95 | 2 | 5 | 1 | 12 | 0 |

Notes. EP-42 "A change makes a kind worse" was covered before only by the OpenSearch-gated test; the gate's comparison
logic now also has a unit test. No `missing` scenario that is cheap to test remains; the 5 partial ones need a database or
a live OpenSearch, or are process steps (reasons in the tables). The 12 added tests are 7 + 2 Java and 3 Python.

## EP-41 add-offline-store-package

Backend (`backend/indooro_server/src/test/java/at/htl/`): `RES` = resource/mobile/MobileOfflinePackageResourceTest,
`SVC` = service/offline/OfflinePackageServiceTest, `BLD` = OfflinePackageBuilderTest, `CAN` = CanonicalJsonTest,
`CAC` = CatalogueExcerptCacheTest, `RDR` = StoreCatalogueExcerptReaderTest, `OSI` = OfflinePackageOpenSearchIntegrationTest
(real OpenSearch, skipped locally without it, fails in CI).

| Scenario | Test |
|---|---|
| Manifest of an active store | RES::manifestReturns200WithStrongEtagAndNoCache; SVC::beaconAssignmentChange... (counts 1 and 2); OSI::catalogueHoldsExactlyTheOwnProductsSortedById (205) |
| Nothing changed since the last manifest | RES::manifestAnswers304ForQuotedWeakListAndWildcard; ::manifestWithOtherEtagReturns200 |
| Identical data gives an identical manifest | SVC::identicalDataGivesIdenticalManifestBytes; BLD::manifestBytesAreStableForIdenticalParts; CAC::reusesWithinTimeToLiveAndRebuildsAfterIt (after expiry) |
| Unknown or inactive store | RES::unknownStoreIs404; SVC::inactiveOrUnknownStoreGivesNotFound |
| Client verifies a part | RES::partReturns200WithBodyHashEqualToVersionAndEtag; BLD::versionIsTheSha256OfTheBytes; CAN::sha256OfFixedDocumentEqualsHandComputedConstant |
| Only the changed part differs | SVC::beaconAssignmentChangeChangesOnlyTheBeaconsVersionAndThePackageVersion |
| Unknown part name | RES::unknownPartIs404; SVC::unknownPartGivesNotFound |
| Key order does not change the version | BLD::layoutKeyOrderDoesNotChangeTheVersion; CAN::keyOrderDoesNotChangeTheBytes |
| Active layout | SVC::layoutPartEqualsTheLayoutRouteBodyForAnActiveStore; BLD::layoutPartForActiveAndDefaultResponses |
| Store without active layout | SVC::layoutPartForADefaultStore |
| Layout content changes behind the same layout id | SVC::sameLayoutIdWithChangedLayoutJsonGivesANewLayoutVersion |
| Assigned and archived beacons | partial: SVC::archivedBeaconsAreLeftOut, BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised, ::beaconTieIsBrokenByBeaconCode cover archive and sort; "beacon of another store" and "released assignment" rest on the query `store.id = ?1 and isActive = true` in `BeaconAssignmentRepository.listActiveByStoreId`, which no test runs (the repository is mocked everywhere, no database test exists in the backend) |
| UUID-only registration | BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised |
| Hyphenated UUID in the registry | BLD::beaconsAreSortedWithNullsFirstAndUuidsNormalised; ::invalidUuidIsSkippedAndCounted |
| Store with its own catalogue | OSI::catalogueHoldsExactlyTheOwnProductsSortedById; RDR::searchAfterIsForwardedAndRequestFiltersByStoreCodeAndSortsById; SVC::cataloguePartIsSortedAndUsesTheStoreCode |
| Store without own products | OSI::storeWithoutOwnProductsGetsAnEmptyCatalogue; BLD::emptyCatalogueIsValid; RDR::emptyStore |
| More products than the limit | OSI::oneProductAboveTheLimitIsTruncated; RDR::twentyFullPagesFollowedByNonEmptyProbeIsTruncated; BLD::catalogueExposesOnlyFourFieldsAndPassesTruncatedThrough; BLD::manifestEntryMapsCountAndTruncated |
| Exactly the limit | OSI::exactlyTheLimitIsNotTruncated; RDR::twentyFullPagesFollowedByEmptyProbeIsNotTruncated |
| Invalid documents | BLD::catalogueIsSortedByIdAndSkipsInvalidDocuments |
| Repeated manifest requests | CAC::reusesWithinTimeToLiveAndRebuildsAfterIt (one build inside the time to live) |
| Concurrent first requests | CAC::concurrentCallersShareOneBuild |
| Cache store limit | CAC::evictsTheOldestStoreAtTheLimit |
| Index unreachable | RES::indexOutageAnswers503WithRetryAfterForManifestAndCatalogue; SVC::catalogueFailureDoesNotBlockLayoutAndBeacons; RDR::ioExceptionBecomesCatalogueUnavailable; CAC::failedBuildIsNotCached |
| Layout during index outage | RES::layoutAndBeaconsAreServedWhileTheCatalogueFails; SVC::catalogueFailureDoesNotBlockLayoutAndBeacons |
| Anonymous request | RES::anonymousRequestIsAllowed |
| Write method | RES::writeMethodsAre405 |
| Part changed between manifest and download | deferred: client behaviour, owned by `add-ios-offline-store-package-client` ("Data changed between manifest and part", "Permanent drift"); no Swift client exists yet |
| Download interrupted | deferred: same change ("Interrupted replacement") |

Open tagged tasks (not scenario gaps): 7.4 Mensch (design questions). The two deferred scenarios must be tracked in the
client change; they are not testable against the backend.

## EP-38 optimize-shopping-route-order

`RES` = resource/mobile/MobileRouteResourceTest, `RL` = resource/mobile/MobileRateLimitResourceTest, `PL` =
service/route/ShoppingRouteOrderPlannerTest, `SV` = ShoppingRouteOrderServiceTest, `VEC` = RouteOrderVectorTest over
`spatial/vectors/route-order.json` (17 cases, one per id below), `PRP` = ShoppingRouteOrderPlannerPropertyTest, `PERF` =
ShoppingRouteOrderPerformanceTest, `RUL` = RouteOrderRuleTest.

| Scenario | Test |
|---|---|
| Products are ordered along the walkable graph | VEC route-open-room-order; RES::ordersTheStopsAlongTheWalkableGraph; PL::distanceInAnOpenRoomIsTheManhattanLength |
| Two items on the same shelf are one visit | VEC route-two-stops-one-shelf; PL::stopsOnTheSameCellAreOneVisit |
| Unknown store | RES::unknownAndInactiveStoresAre404 |
| Invalid request is rejected without echoing its content | RES::invalidRequestsAre400AndDoNotEchoSubmittedValues (61 stops, empty, duplicate id, blank id, non-finite start, bad mode); SV::invalidRequestsAreRejectedWithGermanMessagesThatDoNotEchoValues |
| Nothing is stored | RES::aSuccessfulRequestWithAStartPointLeavesNoRowBehind (no error-log or audit repository call); no logger exists in the planner, service or resource classes (checked by reading, not by a test) |
| 2-opt shortens a nearest-neighbour tour | VEC route-two-opt-crossing; PL::twoOptRemovesTheCrossingOfNearestNeighbour |
| Equal distances keep list order | VEC route-tie-keeps-request-order; PL::equalDistancesKeepTheLowerRequestIndex |
| Repeated request gives the same body | RES::repeatedRequestsGiveByteIdenticalBodies; PL::theSameInputGivesTheSameOutput |
| Tour ends at the nearest sensible checkout | VEC route-two-checkouts-near-one; PL::theNearerSensibleCheckoutWinsAndTiesKeepTheLowerIndex; RES::theCheckoutLegIsPartOfTheTotal |
| The end influences the order | VEC route-checkout-end-aware; PL::theFixedEndChangesTheOrder |
| Start inside a shelf | VEC route-start-inside-shelf; SV::aStartPointInTheFreeAreaIsUsedAndAStartOutsideTheGridFallsBackToTheEntrance |
| No start and no entrance | VEC route-no-entrance-no-start, route-no-entrance-with-start; SV::withoutStartAndEntranceTheListOrderIsAnsweredWithNoStart; PL::withoutAStartTheListOrderIsReturned |
| Unknown checkout id | VEC route-unknown-checkout-id, route-named-checkout; SV::checkoutSelectionAndIgnoredCheckoutIds |
| Layout without checkout | VEC route-layout-without-checkout; PL::noStopsStillRoutesStartToCheckout |
| Shelf behind a wall | VEC route-unreachable-pocket; PL::aDisconnectedPocketIsReportedNotConnectedAndDoesNotChangeTheRest; SV::shelfWithoutAccessCellAndShelfBehindAWallAreReported |
| Unknown layout code | VEC route-unknown-layout-code; SV::theFirstShelfInElementOrderWinsAndAShorterBaseNeverMatchesALongerOne |
| Every stop is accounted for | PRP::randomLayoutsKeepTheInvariants (every stop exactly once in order or unreachable); SV::everyRepositoryLayoutAnswersTwentyStopsWithoutException |
| Budget exhausted | VEC route-budget-exhausted; PL::anExhaustedBudgetReturnsAValidOrderAndSaysSo |
| Grid too large | VEC route-grid-too-large; SV::aGrid600By500AnswersTheListOrderWithGridTooLarge; PL::aGridAboveTheLimitGivesTheRequestOrderWithoutDistances |
| List order requested | VEC route-list-order-mode; PL::listOrderKeepsTheRequestOrderAndStillReportsTheCheckoutLeg |
| Realistic list stays fast | PERF::sixtyStopsOnTheDefaultLayoutStayWithinTheRecordedBudget (60 stops, 2 s budget, determinism) |
| Limit reached | RL::routeOrderOverTheLimitGets429WithRetryAfterAndTheLayoutReadStays200; MobileRateLimitFilterTest::mapsLimitedRoutesToRuleGroups |
| Other mobile routes are unaffected | RL::routeOrderOverTheLimitGets429... (layout read stays 200, other client has its own budget) |
| All vector cases pass | VEC::everyCaseMatchesItsExpectedValues |
| Rule drift is caught | VEC::ruleBlockEqualsResource (one assertion per key, message names the key; also fails on a key-count mismatch); RUL::resourceHasTheDocumentedValues |

Open tagged tasks: 5.3 Lokal (compare with the Swift `TourPlanner`, optional), 5.4 Mensch.

## EP-42 improve-product-search-relevance

Backend service tests: `SQT` = SearchQualityTest (real OpenSearch, skipped locally without it, fails in CI), `SQD` =
SearchQualityDataTest, `SQM` = SearchQualityMetricsTest, `SQB` = SearchQualityBaselineTest (**NEW**), `QRY` =
OpenSearchSearchQueryTest, `HNT` = SearchCategoryHintsTest, `IDX` = ProductIndexDefinitionTest, `PCT` =
resource/ProductSearchResponseContractTest (**NEW**).

| Scenario | Test |
|---|---|
| A change makes a kind worse | **NEW** SQB::aKindThatLosesARelevantProductIsNamedWithItsMetric, ::aDropJustBeyondTheToleranceFails, ::aDropWithinTheToleranceAndAnImprovementPass, ::aKindMissingFromTheBaselineIsReportedInsteadOfIgnored, ::theGlobalFloorIsCheckedToo; the failing query list is built in SQT::measureSearchQuality (OpenSearch-gated). Before this audit `SearchQualityBaseline.violations` had no test although its header comment says "unit tested". |
| Baseline is raised deliberately | partial (process): the comparison reads `baseline.json`, so a raised file is the new floor (SQB::anEmptySkeletonHasNoValuesAndTheCommittedBaselineHas, ::aKindMissingFromTheBaselineIsReportedInsteadOfIgnored); "in the same commit with a message" is a review rule, not testable |
| Ranking position is pinned | SQM::top1HitAndMiss, ::top1MissInSecondPlaceLowersTheQueryMrrToOneHalf; SQB::aPinnedTop1MissLowersTheTop1RateBelowTheFloor (**NEW**) |
| Query data is consistent | SQD::everyRelevantAndTop1IdExistsInACatalogueFile, ::everyKindHasAtLeastFiveQueries, ::threeAndFourColumnRowsBothParse, ::extraProductIdsAreUniqueAndStartAt9001 |
| OpenSearch is not reachable | partial: skip locally / fail in CI is `SQT.requireOpenSearch` plus `isCi()`; no test drives the two branches (they depend on the environment) |
| CI port is used | SQD::portFallsBackToStoreIsolationVariable, ::qualityPortWinsOverFallback, ::defaultPortIs9201AndBlankValuesAreIgnored |
| Compound query finds separate words | SQT::measureSearchQuality (query "Vollmilchschokolade", kind compound-query, relevant 9001, gated by the per-kind baseline; OpenSearch-gated); IDX::decompoundFilterIsADictionaryDecompounderWithInjectedWordList, ::nameCompoundSubfieldUsesTheCompoundAnalyzers |
| Part query finds a compound | partial: "wasser" is a baseline query (kind compound) and the product is found; the clause "ranks above a product that matches only through name.parts" is not asserted by any test |
| Old index without the subfield | QRY::mappingWithPrefixAndPartsButWithoutCompoundOmitsOnlyTheCompoundClause, ::legacyMappingWithoutSubfieldsDropsOnlyPrefixAndPartsClauses |
| Word list entry is not normalised | IDX::compoundWordFileParsesWithoutCommentsOrBlankLinesAndFoldsUmlauts, ::compoundWordFileInTheRepositoryIsNormalizedAndUnique, ::injectedCompoundWordsReplaceEmptyWordList |
| Shelf-mates of the category rank higher | SQT::shelfMatesOfTheCategoryRankHigher (OpenSearch-gated); QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly |
| Category alone does not add results | SQT::categoryAloneDoesNotAddResults (OpenSearch-gated); QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly (hint is outside the required text clause) |
| Category index fails | HNT::ioExceptionGivesEmptyListAndIsNotRetriedWithinTheTtl, ::runtimeExceptionFromTheRepositoryNeverReachesTheSearch; QRY::failingHintSourceGivesTheSameQueryAsWithoutHint |
| No matching category | HNT::queryWithoutCategoryWordMatchesNothing; QRY::withoutHintThereIsNoCategoryClause |
| Store scope is unchanged | QRY::categoryHintAddsPrefixAndTermShouldsOnTheOuterBoolOnly (storeCode filter stays in the filter clauses); QRY::storeFilterStaysInFilterClausesAndQueryKeepsShouldPart |
| Response fields | **NEW** PCT::everyElementHasExactlyTheDocumentedFields, ::aProductKeyIsTheOnlyPossibleAdditionAndOnlyWhenSet (`productKey` is the EP-21 field, serialised only when set) |

Open tagged tasks: 7.2 Mensch (design questions), 7.3 Mensch (reindex on the pilot system).

## EP-20 add-layout-save-concurrency-and-history

`LC` = admin/service/StoreLayoutDraftLifecycleTest, `ROLE` = resource/admin/StoreLayoutAdminResourceRoleTest, `SCOPE` =
admin/service/StoreLayoutAdminServiceScopeTest, `VD` = `admin-ui/src/editor/versionDiff.test.ts`, `PW` =
`admin-ui/tests/browser/editor-route.spec.ts` (Playwright, mocked API).

| Scenario | Test |
|---|---|
| Summary carries author and note | LC::versionListCarriesAuthorNoteAndElementCount; PW "history lists author, date, note and size and passes an accessibility check" |
| Version without note | LC::versionListCarriesAuthorNoteAndElementCount (second entry: changeNote null, elementCount 0) |
| Restore an archived version | LC::restoreOfArchivedVersionCreatesNewDraftAndLeavesActiveUntouched (version 6, note, ACTIVE unchanged, `lockStore`, audit), ::restoreAcceptsActiveAndDraftSources, ::restoreCopiesTheDocumentInsteadOfSharingIt |
| Restore with a note | LC::restoreWithNoteAppendsIt, ::restoreIgnoresABlankNote, ::restoreRejectsANoteOfMoreThan1500Characters |
| Version of another store | partial: LC::restoreOfUnknownOrForeignVersionIsNotFound only uses an unknown id; store scoping is the query `store.id = ?1 and id = ?2` in `LayoutVersionRepository.findByStoreAndId`, which the test mock answers by id alone, so a test with a foreign version through the mock would be tautological. Needs a database test. |
| Caller without access | SCOPE::restoreLayoutVersionIsDeniedWithoutRestoring; ROLE::storeManagerIsForbiddenOnForeignStoreLayout, ::roleWithoutAdminAccessIsForbiddenOnEveryStoreLayoutEndpoint |
| Stored document fails validation | LC::restoreOfInvalidStoredDocumentIsRejectedWithoutWriting (400, no persist, count unchanged) |
| Audit entry | LC::restoreOfArchivedVersionCreatesNewDraftAndLeavesActiveUntouched (`log("LAYOUT", id, "RESTORE", ...)`) |
| Restore from the history panel | PW "restore as draft asks for confirmation and opens the new draft" |
| Restore declined | PW same test (first dialog dismissed, `restoreCalls` is 0) |
| Restore fails | PW "a failing restore shows an alert and keeps the list" |
| Compare with active version | VD "added, removed and changed elements are matched by id" (1 added "11", 1 removed "1", 1 changed "4"); PW "compare shows added, removed and changed elements against the active version" |

HTTP details (201 with `Location`, 404/403 mapping) are in ROLE::restoreAnswers201WithLocationOfTheNewVersionAndBody.
Observation: the change is named "concurrency" but its delta spec contains no concurrency scenario; "serialised with other
saves" is only checked as `verify(storeAdminService).lockStore(storeId)` on a mock, no test runs two saves against each
other (needs a database).
Open tagged tasks: 6.5 Mensch.

## EP-64 harden-field-scripts

All in `scripts/field/`: `VR` = test_validate_recording.py (classes `TimelineRules`, `CommandLine`, `Conformance`), `IMP` =
test_import_recordings.py, `AW` = test_analyze_walk.py, `EFD` = test_evaluate_field_day.py.

| Scenario | Test |
|---|---|
| Clock set back during the walk | VR.TimelineRules::test_clock_back_is_error (line 62, message names 990.0 and 1060.0) |
| Clock set forward | VR.TimelineRules::test_clock_forward_is_error, ::test_forward_exactly_at_limit_is_not_error |
| Pedometer steps stamped by interval end | VR.TimelineRules::test_steps_are_excluded_from_ordering, ::test_session_is_excluded_from_ordering |
| Empty file | VR.TimelineRules::test_empty_file; VR.CommandLine::test_empty_file_exit_1; checker unchanged: test_check_recording_anonymized.py |
| Garbage input | VR.TimelineRules::test_garbage_lines_do_not_raise, ::test_non_string_input_does_not_raise |
| Hole in the measurement stream | VR.TimelineRules::test_measurement_gap, ::test_gap_of_three_second_synthetic_example, ::test_no_gap_at_exactly_ten_seconds; VR.CommandLine::test_warning_only_and_strict (still valid) |
| Same marker pressed twice at one place | VR.TimelineRules::test_marker_pressed_twice_at_one_place |
| Marker pressed at two places | VR.TimelineRules::test_marker_at_two_places (names M3 and "Zeile 42") |
| Continuous simulated truth | VR.TimelineRules::test_continuous_truth_does_not_silence_no_truth_or_move |
| Calibration run without markers | VR.TimelineRules::test_no_truth_not_for_calibration, ::test_no_truth_for_role_evaluation |
| Warnings are capped | VR.TimelineRules::test_warning_cap_lists_five_and_counts_all (5 listed, total 40) |
| Clean recording | VR.CommandLine::test_clean_recording_exit_0, ::test_committed_fixture_exit_0 |
| Warning only, strict mode | VR.CommandLine::test_warning_only_and_strict (0, then 1) |
| Unreadable file | VR.CommandLine::test_directory_exit_2_single_line, ::test_missing_and_binary_exit_2 |
| Deterministic JSON | VR.CommandLine::test_json_is_deterministic_and_sorted; VR.TimelineRules::test_deterministic |
| Import rejects a clock jump | IMP::test_import_rejects_a_clock_jump, ::test_import_rejects_a_clock_set_back, ::test_two_good_and_one_bad_writes_two_and_rejects_one |
| Import accepts with a note | IMP::test_import_accepts_with_a_note, ::test_clean_file_has_no_note |
| Analysis stops before Swift | AW::test_analysis_stops_before_swift_on_a_timeline_error; EFD::test_a_time_jump_is_listed_like_an_anonymity_violation |
| Report shows the warnings | AW::test_report_shows_the_warnings, ::test_clean_recording_report_has_no_quality_section; EFD::test_a_measurement_gap_is_noted_per_recording |
| Field day with a missing folder | EFD::test_missing_folder_is_reported_before_swift_is_looked_for, ::test_file_instead_of_folder_is_reported_before_swift_is_looked_for |
| Generators stay valid | VR.Conformance::test_rehearsal_recordings, ::test_synthetic_walk_generator, ::test_committed_navigation_fixtures (expected warning-code set is `EXPECTED = {}` in the test) |
| A fixture with a clock jump is added | VR.Conformance::test_fixture_with_clock_jump_would_fail (checks the rule on a synthetic two-hour jump; the subTest message carries the file name) |

Requirement text without a scenario, found untested: `--allow-uuid` and `--allow-free-text` of the validator are "only
passed through" to `check_lines`, and `import_recordings.py` and `analyze_walk.py` "SHALL NOT offer them". **NEW** in
`test_validate_recording.py` (class `CommandLine`): `test_allow_uuid_is_passed_through_to_the_anonymity_check` (rejected
without, exit 0 with, malformed value is usage error 2), `test_allow_free_text_is_passed_through_to_the_anonymity_check`,
`test_import_and_analysis_do_not_offer_the_allow_options` (argparse rejects the options in both tools, 4 sub-cases).
Open tagged tasks: 5.3 Lokal (run `analyze_walk.sh` on macOS; the cloud-side half is AW::test_clean_recording_report_has_no_quality_section), 5.4 Mensch.

## Tests added by this audit

| Test | File | Scenario / requirement |
|---|---|---|
| 7 tests of `SearchQualityBaseline.violations` and `hasValues` | `backend/indooro_server/src/test/java/at/htl/service/SearchQualityBaselineTest.java` | EP-42 "A change makes a kind worse", "Ranking position is pinned" (gate side) |
| 2 tests of the search response fields | `backend/indooro_server/src/test/java/at/htl/resource/ProductSearchResponseContractTest.java` | EP-42 "Response fields" |
| 3 tests of the validator options | `scripts/field/test_validate_recording.py` | EP-64 requirement "The command line has defined exit codes and output" (`--allow-*` clause) |

Verification: `/tmp/claude-0/heavy.sh mvn -q -o test -Dtest='SearchQualityBaselineTest,ProductSearchResponseContractTest,SearchQualityMetricsTest,SearchQualityDataTest' -Dquarkus.http.test-port=0`
ran 30 tests, 0 failures. A second run of the existing suites named in the tables (offline package, route order, rate limit,
layout lifecycle and role/scope, search query/hints/index definition) ran 227 report-level tests with 0 failures and 0 skipped (surefire
report count of the whole `target/`, includes the first run). `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'`: 490 tests OK.

## Defects found

None in product code. All new tests passed against unchanged product code. Findings that are not defects:

- `SearchQualityBaseline` claimed to be unit tested but had no test; fixed by `SearchQualityBaselineTest`.
- Three behaviours rest on a repository query that the backend suite cannot test without a database: the store scoping of
  `listActiveByStoreId` (EP-41) and `findByStoreAndId` (EP-20), and the real save serialisation. A single `@QuarkusTest` with
  `@TestTransaction` against the dev-service PostgreSQL would close all three; no such test exists in the repository today.
- EP-41's two client scenarios have no test until `add-ios-offline-store-package-client` is implemented.
