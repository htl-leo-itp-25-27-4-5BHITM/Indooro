## Context

CLOUD-ROUTINE section 3e: a `fehlt` row becomes a test task for the lane's next writer. That works for assertable scenarios. For scenarios about proposals, future changes, documentation sentences or one-time diffs it does not: no test can exist without faking the THEN. Evidence is the matrix text itself (each row says "no automatable THEN") plus the scenario text in the specs.

Inventory taken on `eng/integration` `5313b423`: `grep -c '\*\*fehlt\*\*' SCENARIO-MATRIX.md` = 18, equal to the sum of the `fehlt` column of the Summary table (18).

## Goals / Non-goals

Goals: every `fehlt` row that no test can assert disappears by rewriting the spec, with the rule kept as text; a check keeps them from coming back; each remaining `fehlt` is named with its lane.

Non-goals: writing tests for assertable rows; deciding whether a proximity fallback is built; touching `fix-ios-contract-and-spec-drift`; archiving anything.

## Classification

(a) unassertable process, future or documentation scenario: rewritten here. (b) assertable but untested: stays, test owed by the named lane. (c) behaviour that does not exist: decision for the team.

| # | Matrix row (line) | Scenario in spec (file:line) | Class | Reason / action |
|---|---|---|---|---|
| 1 | EP-04 Single-beacon proximity fallback is shown (220) | `openspec/specs/mobile-positioning-navigation/spec.md:45`; delta `changes/fix-positioning-pipeline-defects/specs/mobile-positioning-navigation/spec.md:16` | c | GIVEN "a proximity fallback is implemented"; none exists in `StoreMapPage.swift` or `BeaconManager.swift`. Scenario dropped, the constraint "an approximate state SHALL NOT claim an exact aisle-side position" stays as text. Building the fallback: TD-25. |
| 2 | EP-22 Future import implementation starts (619) | `openspec/specs/pdf-catalog-import/spec.md:14`; delta `changes/add-belegplan-pdf-catalog-import/specs/pdf-catalog-import/spec.md:16` | a | Proposal rule about a future change. Moves into requirement text. |
| 3 | EP-22 Current runtime is described (620) | same files, lines 19 and 21 | a | (a) for now: a doc check is possible but weak, see open question 2. Moves into requirement text. |
| 4 | EP-40 Turn-by-turn is requested (895) | `openspec/specs/mobile-positioning-navigation/spec.md:84`; delta `changes/add-guidance-instructions-model/specs/mobile-positioning-navigation/spec.md:11` | a | Proposal rule for a future change. |
| 5 | EP-40 Estimator and session code untouched (929) | `changes/add-guidance-instructions-model/specs/navigation-guidance/spec.md:184` | a | One-time `git diff` (tasks.md:25, task 3.2, ticked). Point-in-time, no lasting property to assert. |
| 6 | EP-40 Existing tests unchanged (930) | same file:189 | a | One-time implementation check. |
| 7-8 | EP-74 A new backend route is needed / Backend changes a consumed route (1938, 1939) | `changes/add-ios-offline-store-package-client/specs/ios-backend-integration/spec.md:6,11` | a | Review rule for proposals. |
| 9-10 | EP-79 same two (1787, 1788) | `changes/add-shopper-list-refresh-by-ids/specs/ios-backend-integration/spec.md:6,11` | a | same |
| 11-12 | EP-80 same two (1948, 1949) | `changes/add-ios-offer-stop-in-route/specs/ios-backend-integration/spec.md:6,11` | a | same |
| 13 | EP-68 Failure shrinks to a small layout (1391) | `changes/add-backend-property-tests/specs/backend-property-testing/spec.md:47` | b | Assertable with a failing fixture. Owned by EP-125 `prove-jqwik-shrinking-and-seed-replay` (ready, lane backend-platform). |
| 14 | EP-68 Replay of a failed property (1398) | same file:88 | b | EP-125. |
| 15 | EP-49 Role in token differs from assignment (1861) | `changes/add-store-staff-roles/specs/admin-role-access-control/spec.md:16` | b | Resource test with assignment `store-viewer` and token role `store-editor` expects 403. Lane backend-platform. No queue row yet. |
| 16 | EP-80 The item becomes a stop (1962) | `changes/add-ios-offer-stop-in-route/specs/ios-shopper-offers/spec.md:67` | b | Pure tour-planner test in `IndooroNavigationTests`. Lane swift. No queue row yet. |
| 17 | EP-104 Coordinates arrive as strings (2053) | `openspec/specs/ios-backend-integration/spec.md:35`; `changes/fix-layout-decoding-number-overflow/specs/ios-backend-integration/spec.md:6` | b | `decodeFlexibleDoubleIfPresent` is used (`MobileStoreModels.swift:77`), so the behaviour exists; one decoding test with `"latitude": "48.2680495"`. Lane swift. No queue row yet. |
| 18 | EP-110 Existing index keeps the old list (2082) | `changes/complete-compound-word-list-for-common-products/specs/product-catalog-search/spec.md:41` | b | Assertable by an index-creation test with a changed list file (not verified at planning time). Lane backend-shopper. No queue row yet. |

Counts at planning time: a = 11 (rows 2-12), b = 6 (rows 13-18), c = 1 (row 1). After this change the matrix has 6 `fehlt` rows, all class b. "0 `fehlt`" is therefore reached only when the six tests exist; this change does not claim it.

## Recount at implementation (task 0.2)

Merge-up to `eng/integration` `faa33b42` (planning: `5313b423`). `grep -c '\*\*fehlt\*\*'` gives 17, equal to the Summary `fehlt` column. One row turned out of `fehlt` since planning, by #479 (EP-40, EP-69, EP-102 rows): row 5, EP-40 `Estimator and session code untouched` (now matrix line 932) is `partial`, asserted by `scripts/ci/test_scenario_gaps.py::GuidanceModelStaysApartFromPositioning` (a name-based coupling check plus a failing fixture). It is no longer a standing red row, so it is reclassified from (a) to kept: its scenario stays in the spec and in the matrix, and it is not in `dropped`. EP-69 and EP-102 rows had no `fehlt` row before or after. No new `fehlt` row appeared: the 17 are the 11 dropped rows plus the six class b rows (EP-68 x2, EP-49, EP-80 `The item becomes a stop`, EP-104, EP-110), which are exactly `allowedFehlt`.

Consequences: 11 rows are dropped (not 12), the `fehlt` count goes 17 to 6. Decision 3 changes: because the EP-40 requirement `Guidance does not change positions, routes or thresholds` keeps the scenario `Estimator and session code untouched`, it is not merged into another requirement and not deleted. Only `Existing tests unchanged` is removed from it, and its rule moves into the requirement text as an implementation-time review rule. EP-40 Summary: 40 to 38 scenarios, `fehlt` 2 to 0, `partial` stays 2.

## Decisions

1. **Keep the rule, drop the scenario form.** A SHALL sentence in the requirement text, labelled as proposal, documentation or review rule, keeps the intent. Alternative: leave the scenario and mark the matrix row `n/a`. Rejected: the matrix legend has no such state, and a scenario that can never be green trains readers to ignore `fehlt`.
2. **Doc check instead of text for EP-22 "Current runtime is described"?** A grep for claims of "fully automated" in docs would be weak and false-positive prone. Rejected for now; open question 2.
3. **EP-40 "Guidance does not change positions, routes or thresholds"** (superseded by the recount above: only `Existing tests unchanged` is dropped, the requirement keeps `Estimator and session code untouched`). As planned it had only the two dropped scenarios, and OpenSpec requires one scenario per requirement. In the unarchived EP-40 delta the requirement is merged into `Instructions are generated from route geometry only` (which has scenarios): its text gains the sentence "The guidance model SHALL NOT read or write the position pipeline, `NavigationSessionCore` state, rerouting, arrival detection or any threshold of existing behaviour, and SHALL NOT complete, skip or select a stop." and the separate requirement is deleted. Task 3.2 of that change stays as its acceptance step.
4. **`ios-backend-integration` main requirement** has only the two dropped scenarios. This change adds `Store list request is built`, asserted today by `IndooroNetworkingTests/EndpointRequestTests::testListStores` (method, URL, `httpBody` nil, retry `.idempotentRead`). The in-place edits of EP-74, EP-79 and EP-80 keep their own request-built scenarios, so they need no addition.
5. **Delta against main, plus in-place edits.** Main specs hold the scenarios (EP-04, EP-22, EP-40, iOS routes) and six unarchived deltas repeat them. The MODIFIED deltas here fix the main specs; the in-place edits make the later archives agree. `CLOUD-ROUTINE.md` section 2b forbids editing only the listed changes of other people; the six edited changes are routine changes (EP-04, 22, 40, 74, 79, 80). Edits only delete scenario blocks and add the same sentences; no other text changes.
6. **Check script (ratchet).** `scripts/docs/check-scenario-matrix.mjs` (Node built-ins, like `check-technology-study.mjs`): reads `SCENARIO-MATRIX.md` and `scripts/docs/scenario-matrix-check.json` with `dropped` (list of `{change, scenario}`) and `allowedFehlt` (the class b rows, by change and scenario name). Fails when a dropped row exists, when a `fehlt` row is not in `allowedFehlt`, or when the Summary `fehlt` column differs from the body count. The list only goes down: a test removes its row from `allowedFehlt`; adding a `fehlt` row requires an explicit addition to `allowedFehlt` in review. Rows added by other sessions before implementation are handled by the recount in tasks 0.2 and 1.1.

## Risks

- Archive order: see proposal Impact. A wrong order loses route additions of other changes, not scenarios.
- `fix-ios-contract-and-spec-drift` reinstates two scenarios in `ios-backend-integration` when archived last; the checker only reads the matrix, so it does not see that.
- Another PR that edits `SCENARIO-MATRIX.md` (EP-125 touches lines 1391 and 1398) conflicts textually; resolve at merge, the rows differ.

## Open questions for the team

1. TD-25: build a proximity fallback for fewer than three usable beacons, or keep the Blue Dot untrusted without any substitute? The rewrite works under both answers.
2. Should the claim "PDF import is not fully automated production ingestion" get a doc check (grep of `docs/**` and README for forbidden phrases), or stay a review rule?
3. `fix-ios-contract-and-spec-drift` is another author's change: who applies the scenario removal there before it is archived?
4. The six class b tests have no queue row except EP-125. Should the planner add rows (EP-49 token role, EP-80 stop, EP-104 string coordinates, EP-110 index version)?
