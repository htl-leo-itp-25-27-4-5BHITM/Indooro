# Scenario-to-test audit: EP-03, EP-05, EP-13, EP-21, EP-47 (2026-12-06, second pass)

Scope: every `#### Scenario:` of `extend-recording-format-provenance`, `add-positioning-strategy-interface`,
`add-floorplan-vector-import`, `add-catalog-stable-product-key` and `add-privacy-and-retention-controls` (state of
`eng/integration` at f2fc77be). Method: read spec scenarios, grep the suites, read the matching test bodies. Tests added by
this audit are marked **NEW**. "Tagged" means an open `(Lokal/Geraet/Mensch)` task owns it.

## Summary

| Change | Scenarios | Covered before | Tagged task | Gap before | Tests added | Defects |
|---|---|---|---|---|---|---|
| EP-03 extend-recording-format-provenance | 32 | 32 | 0 | 0 | 0 | 0 |
| EP-05 add-positioning-strategy-interface | 27 | 21 | 2 (Geraet 6.5, Lokal 6.2) | 4 | 4 (CLI) | 0 |
| EP-13 add-floorplan-vector-import | 22 | 21 | 1 (PDF stage 7.x, gated by Mensch 0.5) | 0 | 0 | 0 |
| EP-21 add-catalog-stable-product-key | 20 | 20 | 0 | 0 | 0 | 0 |
| EP-47 add-privacy-and-retention-controls | 20 | 18 | 0 | 2 | 4 | 0 |
| Total | 121 | 112 | 3 | 6 | 8 | 0 |

(EP-05 gap rows: "Wrong call", "Missing truth" (exit code 3), "One strategy on Linux" (files, exit 0) and the exit code of
"Unknown id on the command line" were only exercised by the library or by a CI smoke step, never as a test.)

## EP-03 extend-recording-format-provenance

Shared samples: `recording/schema/samples/{valid,invalid}/` with `expectations.json`; runners: Python `RC` =
`recording/conformance/test_conformance.py`, `CK` = `scripts/field/test_check_recording_anonymized.py`, `AG` =
`scripts/field/test_recording_schema_agreement.py`, Swift `RCT` = `RecordingConformanceTests`, `RPT` =
`RecordingProvenanceTests` (IndooroNavigationTests), Lab `LAB` = `tools/beacon-lab/src/data/recordingConformance.test.ts`.
Sample-driven tests run once per file (`every_valid_sample_passes...`, `every_invalid_sample_fails_with_the_expected_rule_and_line`).

| Scenario | Test |
|---|---|
| Minimal valid file | RC::test_every_valid_sample_passes_and_matches_its_summary (valid/v3-measured-minimal) |
| Session is not the first line | RC::test_every_invalid_sample... (invalid/v3-session-not-first); CK::test_session_must_be_first_and_unique_in_v3 |
| Two session lines | RC (invalid/v3-two-sessions); CK::test_session_must_be_first_and_unique_in_v3 |
| Missing origin | RC (invalid/v3-missing-origin); CK::test_origin_is_required_and_must_be_known |
| Unknown origin | RC (invalid/v3-unknown-origin); LAB "an unrecognized declared origin is an error and never guessed as real"; RPT::testUnrecognizedOriginRawValueThrows |
| Simulated recording | RC (valid/v3-simulated); CK::test_session_per_origin_passes; RPT::testSimulatedSessionDecodesSourceEnvironmentAndBeacons |
| Simulated recording without source | RC (invalid/v3-simulated-without-source); CK::test_provenance_block_rules |
| External recording without licence | RC (invalid/v3-external-without-licence); CK::test_provenance_block_rules |
| Measured recording carrying a source | RC (invalid/v3-measured-with-source); CK::test_provenance_block_rules |
| Bad parameter hash | RC (invalid/v3-bad-parameter-hash); CK::test_provenance_block_rules; AG::test_origin_blocks_agree_on_generated_variants |
| Environment with free text | RC (invalid/v3-environment-extra-key); CK::test_receiver_environment_and_beacons |
| Beacon item without position | RC (invalid/v3-beacons-item-without-x); CK::test_receiver_environment_and_beacons |
| Replay ignores the declaration | RPT::testReplayIgnoresDeclaredBeaconsThatDifferFromTheLayout |
| Continuous truth with marker | RC (invalid/v3-truth-continuous-with-marker); CK::test_truth_kind |
| Marker count | LAB "scenario Marker count..."; RC::test_simulated_sample_counts_markers_not_continuous_truth; RPT::testContinuousTruthLinesDoNotFeedMarkerBasedMetrics |
| Device name in a measured recording | RC (invalid/v3-denied-key-device-name); CK::test_denied_keys_are_named_in_every_provenance_object; AG::test_denied_keys_are_rejected_by_both |
| E-mail address in a citation | RC (invalid/v3-citation-with-email); CK::test_citation_is_the_only_free_text_and_is_guarded |
| Renaming a legacy recording | RC::test_file_name_never_changes_the_origin; LAB origin-resolution table; RPT::testOriginResolutionTable; ReplayOutputTests::testIdenticalBytesUnderTwoNamesResolveTheSame |
| Nameless streamed input | origin-resolution.json case `v3-measured-nameless-stream` (RC::test_shared_origin_table_passes, LAB, RPT::testOriginResolutionTable); scripts/field/test_analyze_walk.py (UNBEKANNT in report) |
| File name does not override version 3 | RC::test_file_name_never_changes_the_origin; table case `v3-measured-with-synthetic-prefix` |
| Unknown schema version | LAB "an unknown schema version keeps the warning and is read like version 3"; RC (invalid/v3-schema-version-4) |
| All runners agree | RC::test_every_valid_sample_passes_and_matches_its_summary; RCT::testValidSamplesParseAndMatchTheSummary; LAB valid sample tests |
| A new rule without a sample | RC::test_every_rule_has_an_invalid_sample |
| Reader tolerates what the schema rejects | RCT::testInvalidSamplesFollowTheSwiftReaderExpectation (invalid/v3-unknown-line-type); AG::test_unknown_line_type_is_rejected_by_both |
| Rehearsal generator | scripts/field/test_make_synthetic_recordings.py::test_session_declares_the_simulated_origin_and_a_complete_source, ::test_rerun_is_byte_identical_including_the_hash, ::test_every_file_passes_the_anonymization_check |
| Anonymizing keeps origin | scripts/field/test_anonymize_recording.py::test_v3_sessions_keep_origin_and_source_unchanged |
| Import of an external recording | LAB "the source of a /3 file is shown in the summary and kept in the provenance"; valid/v3-external |
| Shadow lines | LAB "shadow lines are counted, produce an info issue and no unknown-type warning" |
| (mobile) Recording with scenario, marker and sync mark | RecordingMetadataTests::testSessionSyncAndMarkerRoundTrip, ::testMetadataHelpersProduceFormatConformValues |
| (mobile) Old recording without session line | RPT::testV2SessionStillDecodesWithoutProvenance; valid/v2-no-session in all runners |
| (mobile) Anonymization check of the new lines | CK::test_session_sync_and_marker_lines_are_accepted, ::test_every_valid_sample_passes |
| (mobile) Provenance does not change the replay | RPT::testReplayEqualForV2AndV3SessionVariants; RecordingMetadataTests::testReplayIgnoresSessionAndSyncLines |

Open tagged tasks (not scenario gaps): 7.1 Lokal (switch the app recorder to `/3`), 7.2 Geraet, 7.3 Mensch, 3.6b/4.3b/4.5 Lokal.

## EP-05 add-positioning-strategy-interface

Swift (Packages/IndooroKit/Tests): `TS` = IndooroNavigationTests/TrilaterationStrategyTests, `PE` = PositionEstimatingTests,
`GT` = GoldenTraceTests, `WC` = WeightedCentroidTests, `RO` = IndooroReplayTests/ReplayOutputTests, `SR` = StrategyRunTests,
`CLI` = IndooroReplayTests/ReplayCLIExitCodeTests (**NEW**). Python: `PV` = scripts/field/test_positioning_verdict.py, `CP` = test_compare_positioning.py.

| Scenario | Test |
|---|---|
| Estimate without observations | TS::testEstimateWithoutObservations; PE::testEstimateWithoutObservationsIsEmptyForEveryStrategy |
| Optional uncertainty fields stay empty | TS::testOptionalFieldsStayEmpty |
| Interface builds on Linux | swift-linux.yaml job (build + 200+ tests); all of the above run in it |
| Golden trace of the synthetic test room | GT::testSyntheticTestraumFixture (+ 11 further traces) |
| Golden traces on Linux | GT (tolerance policy of TESTING.md), run in swift-linux.yaml |
| Layout rebuild keeps measurements | TS::testReconfigureKeepsMeasurementsAndRestartsFilter |
| Calibration | TS::testCalibrateEqualsPipelineCalibrate |
| No configuration | PE::testResolveDefault, ::testResolvePrecedence |
| Unknown id in the app | PE::testAppFallsBackForUnknownAndReferenceOnly |
| Unknown id on the command line | RO::testUnknownStrategyErrorListsKnownIDs (library); exit code 2: swift-linux.yaml smoke step; **NEW** CLI::testUnknownStrategyExitsWith2AndNamesTheKnownIDs |
| Device walk with the default strategy | tagged: task 6.5 (Geraet: iPhone + Beacons), 6.6 (Mensch) |
| Debug beacon list | tagged: task 6.2 (Lokal: macOS/Xcode, app wiring); PE::testBeaconObservationFromMeasurementRecord covers the observation type only |
| One strategy on Linux | swift-linux.yaml smoke + determinism step; **NEW** CLI::testOneStrategyWritesTheFourFileKindsAndExitsWith0 |
| Two strategies on the same epochs | SR::testTwoStrategiesSeeTheSameObservations; RO::testTwoStrategiesGiveTwoEstimatesPerEpoch; PE::testTestRegistryInstanceHoldsASecondStrategyWithoutTouchingProduction |
| Existing field script invocation | CP::test_command_runs_indooro_replay_from_the_indoorokit_package, ::test_subprocess_receives_the_command_and_its_exit_code (stub Swift) |
| Wrong call | **NEW** CLI::testWithoutLayoutTheUsageIsPrintedAndTheExitCodeIs2 |
| Example epoch | RO::testEpochShapeOfTheSpecExample |
| Origin of a renamed legacy recording | RO::testIdenticalBytesUnderTwoNamesResolveTheSame, ::testLegacyAndNamelessRecordingsAreUnknown |
| Hold between equal markers | IndooroReplayTests/TruthTrackTests::testIdenticalConsecutiveMarkersFormAHold |
| Missing truth | RO::testRecordingWithoutTruthHasNoFiguresAndNoEvaluableEpochs (library); **NEW** CLI::testRecordingWithoutTruthWritesFilesAndExitsWith3 (exit code 3) |
| Same input twice | RO::testSameInputGivesByteIdenticalOutput; swift-linux.yaml `diff -r` |
| Synthetic label | RO::testSimulatedOriginIsLabelledInEveryOutput |
| SHA-256 without CryptoKit | SHA256Tests::testAbc (+ NIST vectors) |
| Fewer than three evaluation runs | PV::test_fewer_than_three_runs_is_exploratory_even_if_the_engine_is_better |
| Single strategy in the output | PV::test_single_strategy_prints_figures_and_no_decision_line_and_exits_zero |
| Centroid of two equal beacons | WC::testCentroidOfTwoEqualBeaconsIsTheNearestWalkableCellToTheMidpoint |
| Not selectable in the app | WC::testAppRejectsWeightedCentroid; PE::testAppFallsBackForUnknownAndReferenceOnly |

Note: the four CLI tests skip (XCTSkip) when `indooro-replay` is not built next to the test bundle, as in a plain
`swift test`. `swift-linux.yaml` therefore runs them in a new step after the smoke step builds the product, and fails
if any of them was skipped.

## EP-13 add-floorplan-vector-import

Vitest (`admin-ui/src/editor/`): `X` = floorplanXml.test.ts, `S` = floorplanSvg.test.ts, `I` = floorplanImport.test.ts,
`C` = floorplanClassify.test.ts, `SC` = floorplanScale.test.ts, `R` = floorplanRepeat.test.ts, `A` = floorplanApply.test.ts,
`H` = floorplanHostile.test.ts, `RT` = floorplanRoundTrip.test.ts. `E2E` = `admin-ui/tests/browser/editor-floorplan-import.spec.ts`.
`G` = backend `at.htl.admin.service.StoreLayoutImportGuardTest`-style class (see `StoreLayoutImportGuardTest.java`).

| Scenario | Test |
|---|---|
| Import of a generated plan | RT "round trip <plan>: every element is reproduced within one snap step"; E2E "a generated plan is imported..." (one undo) |
| Unsupported file | A "only svg files are accepted; other formats name SVG as the supported one"; E2E "a DXF file is refused..." |
| Entity expansion attack | H "each hostile fixture is rejected with its specific error in under 1 s and without network"; X "rejects DOCTYPE and ENTITY declarations"; E2E hostile |
| Oversized or deeply nested file | H "60 nested groups hit the depth limit", "a 6 MiB file hits the size limit" |
| Curves | S "unsupported elements, path commands and transforms are listed with counts" (UNSUPPORTED_PATH_COMMAND C and Q) |
| Declared millimetres | SC "declared millimetres give metres per user unit" (32 x 25 m); E2E confirm-scale step |
| Unitless plan | SC "two-point calibration: distance divided by drawn length"; E2E "a unitless plan needs two calibration points" |
| Identical calibration points | SC "calibration rejects identical points and distances outside 0.5 to 500 m"; E2E same test |
| Layer decides | C "the layer decides over the size (cooler of 6 x 0.9 m in layer Kuehlung)" |
| Room outline | C "a room outline without layer is ignored as SIZE_OUT_OF_RANGE" |
| Shelf of 0.6 m depth | I "a shelf of 0.6 m depth gets 1 m at step 1 and is flagged..." |
| Snapping off | I "snapping off leaves the scaled coordinates untouched" |
| Reject a layer | E2E "reject a layer" (126 -> 125 accepted, 125 elements added) |
| Element limit | A "the element limit is named and nothing is applied" (4900 + 200) |
| Publish after import | E2E (publish disabled, hint "Import zuerst als Entwurf speichern") |
| Save draft | E2E (save with `activate=false` and `importSource`); backend G::draftWithImportSourceKeepsTheActiveVersionAndAuditsTheSource |
| Row of 5 modules | R "12 m line with 2.4 m modules gives 5 proposals of width 2.4" |
| Too many modules | R "201 modules are refused with the limit named, 200 are fine" |
| PDF with curves | not implemented: section 7 (7.1 to 7.4) is gated by task 0.5 `(Mensch: Team-Entscheid)`; no code exists to test |
| Activation attempt with import source | G::activationAttemptWithImportSourceIsRejectedWhenActivateIsOmitted, ::...WhenActivateIsTrue |
| Draft with import source | G::draftWithImportSourceKeepsTheActiveVersionAndAuditsTheSource |
| Legacy client | G::legacyClientWithoutImportSourceStillActivatesTheFirstSave |

## EP-21 add-catalog-stable-product-key

Backend, package `at.htl.admin.catalogimport` unless noted: `PK` = CatalogImportPlannerKeyTest, `KA` = CatalogImportKeyApplyTest,
`KOS` = ProductKeyOpenSearchTest; `at.htl.service`: `PKT` = ProductKeysTest (vectors in `product-key-vectors.json`),
`PBS` = ProductBulkServiceTest; `at.htl.resource.admin`: `ABT` = AdminProductBulkTest, `ARC` = AdminProductResourceTest.

| Scenario | Test |
|---|---|
| Re-import with unchanged file | PK (UNCHANGED by key, by id and by single row, lines 52, 55, 142) |
| Product moved to another shelf | KOS::keyedReImportKeepsIdsMovesTheShelfAndTheIdReferenceStillResolves; KA::rollbackRestoresThePreviousKeyOfAMovedProduct |
| Key adopted by an existing product | PK::noOwnerNoIdAdoptsUniqueKeylessProductByNameAndCode; KA::applyAdoptsKeyKeepsIdAndRollbackRestoresTheKeylessDocument |
| Ambiguous adoption | PK::noOwnerNoIdWithTwoCandidatesIsAmbiguousAndNotMissing (ID_AMBIGUOUS) |
| Id and key disagree | PK::ownerWithOtherIdIsKeyIdMismatchAndOwnerIsNotMissing, ::keyIdMismatchAlsoProtectsTheProductNamedByTheRowId |
| Same key twice in the file | PK::keyTwiceInFileRejectsEveryOccurrence |
| Row without key keeps the stored key | PK::absentKeyKeepsStoredKeyAndKeyedProductIsNotMissing |
| Keyed product is not removed as missing | PK::absentKeyKeepsStoredKeyAndKeyedProductIsNotMissing, ::ownerWithOtherIdIs... |
| Bulk with one conflicting row | ABT::keyOwnedByOtherProductFailsRowAndOthersAreSaved |
| Invalid key in single upsert | ARC::upsertWithInvalidOrWrongCheckDigitKeyAnswers400 |
| Existing index without the field | OpenSearchProductKeyMappingTest::absentFieldIsAddedAsKeyword; KOS::mappingUpdateAddsKeywordFieldToAnIndexCreatedWithoutIt |
| Mapping clash | OpenSearchStartupTest::productKeyMappingIsEnsuredAndAClashKeepsReadinessDown |
| GTIN is canonicalised | PKT (vector `4006381333931` -> `04006381333931`); ARC::upsertWithOwnKeyOverwritesAndStoresCanonicalKey |
| UPC-A and EAN-13 spellings are the same key | PKT (vectors); PBS::normalizeKeyInPlaceCanonicalisesOrReturnsMessage |
| Wrong check digit | PKT::checkDigitFailureNamesTheKey; ABT::invalidKeyAndWrongCheckDigitFailOnlyTheirRows |
| Retailer article number keeps leading zeros | PKT (vector `001234`) |
| Products without key keep working | ProductTest::oldJsonWithoutKeyDeserialises; PBS::productWithoutKeyIsWrittenAsBeforeWithoutLookup; ARC::upsertWithoutKeyIsUnchangedAndSkipsTheKeyIndex |
| Same key in two stores | PBS::sameKeyInTwoStoresIsAllowed; KOS::ownersAreLookedUpPerStoreAndTheSameKeyMayExistInTwoStores |
| Second product with the same key in one store | ARC::upsertWithKeyOwnedByOtherProductAnswers409NamingTheOwner; ABT::keyOwnedByOtherProductFailsRowAndOthersAreSaved |
| Key attribute is searchable only by exact match | ProductIndexDefinitionTest::productKeyIsAKeywordField |

Open tagged task: 8.2 `(Mensch: Team-Entscheid)` (open design questions), not a scenario.

## EP-47 add-privacy-and-retention-controls

Backend `at.htl.admin.service`: `RP` = RetentionPolicyTest, `RL` = RetentionRunLogTest, `DJ` = DataRetentionJobTest,
`PG` = RetentionAnonymisationPostgresIT, `DI` = DataInventoryCoverageTest, `RVT` = RetentionStartupValidatorTest (**NEW**),
`AAS` = AccessAssignmentServiceTest; `RR` = at.htl.resource.admin.RetentionResourceTest.

| Scenario | Test |
|---|---|
| Zero days would delete everything | RP::zeroDaysOfUpsellEventsIsRejectedWithThePropertyName (validate); **NEW** RVT::startFailsAndNamesTheProperty_whenUpsellEventsDaysIsZero (start-up hook) |
| Defaults are valid | RP::defaultsRegisterEightStepsInOrderWithEffectiveValues; **NEW** RVT::startSucceedsWithTheDefaults |
| Negative opt-in value | RP::negativeOptInValuesAreRejectedZeroIsAllowed; **NEW** RVT::startFailsAndNamesTheProperty_whenAuditActorDaysIsNegative |
| All steps are registered | RP::defaultsRegisterEightStepsInOrderWithEffectiveValues; RR::adminSeesEightStepsWithDefaults |
| Failing step is visible | DJ::failingStepIsRecordedFailedAndOthersOk; ErrorLogRetentionJobTest::failureIsRecordedAndNotThrown |
| No run yet | RL::noRunGivesNull; RR::lastRunIsNullUntilRecordedThenFilled |
| Admin reads the policy | RR::adminSeesEightStepsWithDefaults, ::responseContainsOnlyTheSpecifiedKeys |
| Non-admin is refused | RR::storeManagerIsForbidden, ::regionManagerIsForbidden |
| Anonymous is refused | RR::anonymousIsUnauthorized |
| Old human audit entry is anonymised | PG::oldHumanAuditEntryIsAnonymisedAndStructureKept; DataRetentionServiceTest::anonymiseAuditActorsIssuesTwoStatementsAndSumsCounts |
| User access entry loses personal content | PG::userAccessEntryLosesPersonalContent |
| System and recent rows stay | PG::systemAndRecentRowsStay |
| Step is off by default | DJ::optInStepsAreSkippedAtZero |
| Idempotent | PG::auditStepIsIdempotent, ::disabledAccessStepIsIdempotent |
| Disabled assignment is anonymised | PG::disabledAssignmentIsAnonymisedWithoutChangingScopeOrStatus |
| Active assignment is never touched | PG::activeAndRecentlyDisabledAssignmentsAreNeverTouched |
| Listing shows anonymised rows | **NEW** AAS::anonymisedAssignmentIsListedWithItsPlaceholderNameAndNoEmailWhileOtherRowsStayUnchanged |
| New table without inventory entry | DI::newTableWithoutInventoryEntryIsReported, ::everyFlywayTableIsInTheInventory |
| Registry step without inventory entry | DI::registryStepWithoutInventoryEntryIsDetectable, ::everyRegistryPropertyIsInTheInventory |
| Legal columns are marked | DI::legalColumnsAreMarkedAndNoComplianceIsClaimed |

Open tagged tasks: 5.4 and 6.4 `(Mensch: Team)`.

## Defects found

None. All new tests passed against unchanged product code.
