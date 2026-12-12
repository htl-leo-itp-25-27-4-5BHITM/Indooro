## 0. Preconditions

- [x] 0.1 Confirm EP-41 and EP-44 are merged (`grep -n "add-offline-store-package\|add-product-availability-and-relocation" docs/engineering/backlog.yaml`) and `ProductAvailability.java` exists. Run `cd backend/indooro_server && ./mvnw -B test -Dtest='OfflinePackageBuilderTest,StoreCatalogueExcerptReaderTest,OfflinePackageServiceTest,ProductAvailabilityTest'`; it passes.
- [x] 0.2 Confirm the lane: no other `backend-shopper` change is in progress and no contract change is in progress. Branch `eng/hide-unavailable-products-in-offline-store-package` from `eng/integration`.
- [x] 0.3 Read `docs/engineering/backlog.yaml` `team_decisions` TD-26. This change builds the settled part only (relocated shelf). Do not build option B or C; they need a new change after the decision.

## 1. Tests first

- [x] 1.1 In `backend/indooro_server/src/test/java/at/htl/service/offline/OfflinePackageBuilderTest.java` add tests for the scenarios of the spec: relocated product gets the target as `layoutCode`; relocated without target keeps home; relocation adds or removes no entry and changes no count or order; serialised JSON contains none of `availabilityReason`, `relocatedLayoutCode`, `availabilityUpdatedAt`. Do not assert anything about `UNAVAILABLE` products (TD-26). Run them: they fail for the relocated case.
- [x] 1.2 Add a golden-bytes test in the same class: a fixture list without availability fields builds the same `bytes` and `version` as a literal expected JSON string and hex value. Produce the literals by running the unchanged builder first (before task 2.1) and paste them into the test; the existing tests contain no such golden value (checked 2026-12-07).
- [x] 1.3 In `OfflinePackageServiceTest.java` add a test with a stubbed reader and a `CatalogueExcerptCache` built with the package-private constructor `(ttlMillis, maxStores, clockMillis)` and a settable clock: a product relocated between two builds after the cache time to live changes the catalogue part version and `packageVersion` and leaves layout and beacons part versions equal.
- [x] 1.4 In `StoreCatalogueExcerptReaderTest.java` add a test that a hit with the four availability fields is returned with those fields set (the reader must not strip them).

## 2. Implementation

- [x] 2.1 In `backend/indooro_server/src/main/java/at/htl/service/offline/OfflinePackageBuilder.java` method `catalogue`: map each non-null product through `at.htl.service.ProductAvailability.shopperView` before the skip checks and the `CatalogueProduct` construction. Update the javadoc of the method and of `StoreCatalogueExcerptReader` (reader returns stored documents, the builder applies the shopper view). No other file changes.
- [x] 2.2 Run `cd backend/indooro_server && ./mvnw -B test -Dtest='OfflinePackageBuilderTest,StoreCatalogueExcerptReaderTest,OfflinePackageServiceTest,CatalogueExcerptCacheTest'`; all green, including 1.2.
- [x] 2.3 Extend `OfflinePackageOpenSearchIntegrationTest.java` with one case: index a relocated product through the existing test setup, fetch the catalogue part, assert the target shelf (skips when OpenSearch is unreachable, fails when `CI=true`).

## 3. Contract and documentation

- [x] 3.1 Confirm no contract change: `git diff --stat` shows no file under `openspec/specs/shared-api/` and `api/`; at the repo root `npm ci --no-audit --no-fund && npm run contract:check` passes.
- [x] 3.2 In the spec text of EP-74 (`openspec/changes/add-ios-offline-store-package-client/design.md` line 64) do not edit; add one line to this change's PR body that the sentence "availability is not in the package" stays true for `UNAVAILABLE` and is no longer true for the place of relocated products. The client text follows in EP-74's own change or the follow-up of TD-26.

## 4. Final verification

- [x] 4.1 `cd backend/indooro_server && ./mvnw -B verify` (OpenSearch reachable as in CI). CI: backend-test run 47764326912 (job 146446006967) 1950/0/0/1, OfflinePackageOpenSearchIntegrationTest 6/0/0/0.
- [x] 4.2 `npx -y @fission-ai/openspec@1.3.1 validate hide-unavailable-products-in-offline-store-package --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [x] 4.3 Tick the tasks with the CI run number; add the scenario rows to `docs/engineering/routine/SCENARIO-MATRIX.md` in the bookkeeping commit.
- [ ] 4.4 (Mensch: Team-Entscheid, does not block 0 to 4.3) TD-26: decide A, B or C for `UNAVAILABLE` products; a follow-up change is planned after the answer.
