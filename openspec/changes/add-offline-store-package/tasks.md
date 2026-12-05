## 0. Preconditions

- [ ] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='MobileLayoutEtagTest,LayoutEtagTest,ResourceAnnotationCoverageTest'` passes; at the repo root `npm ci --no-audit --no-fund && npm run contract:check` passes (contract job needs the backend openapi export; if `contract:parity` cannot run locally, record that and rely on CI).
- [ ] 0.2 Confirm the files named in `design.md` still exist with these members: `resource/mobile/MobileStoreResource.java`, `admin/service/MobileStoreService.java` (`getCurrentLayoutWithEtag`, `LayoutWithEtag`), `service/LayoutEtag.java` (`matches`), `admin/repository/BeaconAssignmentRepository.java` (`listActiveByStoreId`), `admin/util/BeaconIdentityUtil.java` (`normalizeUuid`), `admin/readiness/StoreProductSource.java` (paging constants). If EP-14 or EP-15 changed them, adapt names in this change's design, not in their code.
- [ ] 0.3 Confirm the lane: `docs/engineering/backlog.yaml` defines lane `backend-shopper` and lists `at/htl/service/offline/**` in its description; no other `backend-shopper` change is in progress; no contract change is in progress (`api/openapi` rule). Create branch `eng/add-offline-store-package` from `eng/integration`; commit small.

## 1. Tests and fixtures first

- [ ] 1.1 Create `backend/indooro_server/src/test/java/at/htl/service/offline/CanonicalJsonTest.java`: key order independence (two trees with permuted keys give equal bytes), nested objects and arrays (array order kept), unicode, numbers (integer, decimal, large), compact output, SHA-256 of a fixed small document equals a hand-computed hex constant written in the test.
- [ ] 1.2 Create `OfflinePackageBuilderTest.java` (pure, no Quarkus): manifest shape and part order, `packageVersion` formula from design decision 1 with a hand-computed constant, `count`/`truncated` mapping, beacons sorting (uuid, major null first, minor null first, beaconCode), UUID normalisation (hyphens, upper case), skipping of an invalid UUID, catalogue ordering by id, skipping of null id and blank name, `truncated` flag passthrough, layout part for `ACTIVE` and `DEFAULT` responses.
- [ ] 1.3 Create `StoreCatalogueExcerptReaderTest.java` with a mocked `OpenSearchClient` (pattern of `service/OpenSearchProductPagingTest`): single page, exact page boundary (500, 1000), 20 full pages followed by an empty probe give `truncated` false, 20 full pages followed by a non-empty probe give `truncated` true, both with 10 000 products, `search_after` forwarded, request carries a `term` on `storeCode` and sort on `id`, `IOException` propagates as `CatalogueUnavailableException`.
- [ ] 1.4 Create `CatalogueExcerptCacheTest.java` with an injectable clock and a counting loader: reuse within the time to live, rebuild after it, single build for concurrent callers (executor with 5 threads and a latch), eviction at the store limit, a failed build is not cached.
- [ ] 1.5 Create `backend/indooro_server/src/test/java/at/htl/resource/mobile/MobileOfflinePackageResourceTest.java` (`@QuarkusTest`, `@InjectMock` of `OfflinePackageService` pattern of `MobileLayoutEtagTest`): manifest 200 with ETag and `Cache-Control: no-cache`, 304 for quoted/weak/list/`*`, part 200 and 304, hash of the response body equals the part version, 404 unknown store, 404 unknown part, 503 with `Retry-After: 30` for manifest and catalogue, 200 for layout and beacons while the catalogue fails, anonymous access, 405 for POST.
- [ ] 1.6 Create `OfflinePackageServiceTest.java` (`@QuarkusTest` with `@InjectMock` of `MobileStoreService`, `BeaconAssignmentRepository`, `StoreRepository`, `StoreCatalogueExcerptReader`): the layout part equals the layout route body content for an ACTIVE and a DEFAULT store, same `layoutId` with changed layout JSON gives a new layout version, beacon assignment change changes only the beacons version and `packageVersion`, inactive store gives `NotFoundException`.

## 2. Domain code

- [ ] 2.1 Create package `backend/indooro_server/src/main/java/at/htl/service/offline/` with `CanonicalJson` (tree copy with sorted keys, compact bytes, `sha256Hex(byte[])`); make 1.1 green.
- [ ] 2.2 Add records `OfflinePackageDtos` (`Manifest`, `ManifestPart`, `BeaconsPart`, `BeaconEntry`, `CataloguePart`, `CatalogueProduct`) and `OfflinePackageBuilder` (pure functions from loaded data to `BuiltPart(name, bytes, version, count, truncated)` and to `Manifest`); make 1.2 green.
- [ ] 2.3 Implement `StoreCatalogueExcerptReader` (`@ApplicationScoped`, injects `OpenSearchClient` and `@ConfigProperty(name = "opensearch.index")`, constants `PAGE_SIZE` 500 and `MAX_PAGES` 20, term filter on `storeCode`, sort `id` asc, `search_after`), and `CatalogueUnavailableException`; make 1.3 green.
- [ ] 2.4 Implement `CatalogueExcerptCache` (time to live, max stores, single flight, injectable `java.time.Clock` or `LongSupplier`) with config `indooro.offline-package.catalogue-cache-seconds` (30) and `indooro.offline-package.cache-max-stores` (20) in `backend/indooro_server/src/main/resources/application.properties`; set the time to live to 0 in the `%test` profile so tests never see stale data; make 1.4 green.
- [ ] 2.5 Implement `OfflinePackageService` (`manifest(UUID)`, `part(UUID, String)`): store check through `MobileStoreService.getCurrentLayoutWithEtag` (404 semantics), beacon read through `BeaconAssignmentRepository.listActiveByStoreId` filtered to ACTIVE beacons, store code from `StoreRepository`; log skipped entries (store id and counts only); make 1.6 green.

## 3. Resource

- [ ] 3.1 Create `backend/indooro_server/src/main/java/at/htl/resource/mobile/MobileOfflinePackageResource.java` (`@PermitAll`, `@Path("/api/mobile/stores/{storeId}/offline-package")`, `@Produces(APPLICATION_JSON)`), routes `GET /manifest` and `GET /parts/{part}` per design decision 8, operation ids `getOfflinePackageManifest` and `getOfflinePackagePart`, `@APIResponse` documentation, `If-None-Match` through `LayoutEtag.matches`, `Cache-Control: no-cache`; map `CatalogueUnavailableException` to 503 with `Retry-After: 30` and a German message through the existing exception mappers; make 1.5 green.
- [ ] 3.2 Run `cd backend/indooro_server && ./mvnw -B test -Dtest='ResourceAnnotationCoverageTest,MobileOfflinePackageResourceTest,MobileLayoutEtagTest,MobileRateLimitResourceTest'`; the existing layout route tests must stay unchanged and green.

## 4. Contract

- [ ] 4.1 Add both routes to `openspec/specs/shared-api/openapi.yaml` next to `/api/mobile/stores/{storeId}/layout/current`: tags `mobile-stores`, `x-indooro-access: public`, `x-indooro-consumers: [none]`, `If-None-Match` parameter, `ETag` and `Cache-Control` headers, 200/304/404/503 responses, schemas `OfflinePackageManifest`, `OfflinePackageManifestPart`, `OfflineBeaconsPart`, `OfflineCataloguePart` (the layout part reuses `MobileLayoutResponse`), part name enum.
- [ ] 4.2 Run at the repo root `npm run contract:types`, then `npm run contract:check` and `npm run contract:test`; commit the regenerated files. Because the consumer is `none`, `npm run contract:mobile:check` must report no change to the Swift `openapi.yaml`; if it does, fix the consumer list instead of editing generated files.

## 5. Integration test and measurements

- [ ] 5.1 Create `backend/indooro_server/src/test/java/at/htl/service/offline/OfflinePackageOpenSearchIntegrationTest.java` in the pattern of `service/StoreIsolationOpenSearchIntegrationTest` (skips locally when OpenSearch is unreachable, fails when `CI=true`): index 205 products for store A, 40 for store B and 5 global ones; the catalogue part holds exactly the 205 sorted by id; index 10 001 synthetic documents for another store and assert `truncated` and 10 000 products; with exactly 10 000 assert `truncated` false; a changed price changes only the catalogue version after the cache time to live.
- [ ] 5.2 Add the test to the existing backend CI job only if its OpenSearch service container is already present (`grep -n opensearch .github/workflows/ci.yaml`); do not edit `.github/workflows/**` otherwise (lane `ci`); note the decision in the PR.
- [ ] 5.3 Measure and write into the PR description (not into the specs): body size of each part for the synthetic store of `scripts/ops/full_run` or the 205-product test data and for 10 000 synthetic products, time of the first build, time of a cached manifest. Use these numbers to confirm or change the cache default; label them "measured on the CI runner, synthetic data".

## 6. Documentation

- [ ] 6.1 Add `docs/pilot-readiness/operations/OFFLINE_STORE_PACKAGE.md` (German, short): what the package contains, how a client checks for updates, limits (10 000 products, 30 s cache), what "truncated" means, how to see the version of a store (`curl .../manifest`). Keep it free of invented numbers.

## 7. Verification and hand-over

- [ ] 7.1 Run `cd backend/indooro_server && ./mvnw -B verify` (OpenSearch reachable as in CI).
- [ ] 7.2 Run at the repo root `npm run contract:check` and `npx -y @fission-ai/openspec@1.3.1 validate add-offline-store-package --strict`.
- [ ] 7.3 Check that no file outside the paths of the Impact section changed: `git diff --stat origin/eng/integration...HEAD`.
- [ ] 7.4 (Mensch: Team) Answer the open questions in `design.md` (released rule, offline store detection directory, cache time to live, GET rate limit, 10 000 product limit against the pilot store) before the Swift client change starts.
