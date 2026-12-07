## 0. Preconditions

- [x] 0.1 Confirm `add-catalog-stable-product-key` (EP-21) is merged: `grep -n "productKey" backend/indooro_server/src/main/java/at/htl/model/Product.java` finds the field and `ls backend/indooro_server/src/main/java/at/htl/service/ProductKeyIndex.java` exists. If not, stop; do not add keys here.
- [x] 0.2 Record the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreReadinessResourceTest,MobileLayoutEtagTest'` and `cd admin-ui && npm ci --no-audit --no-fund && npm test` pass; put the result in the PR description.
- [x] 0.3 Find the next free Flyway number: `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` (latest at planning time `V20__store_released.sql`; take the next number at merge time, TD-7).
- [x] 0.4 Check that no other open change edits the same files in parallel (`OpenSearchService.java`, `openapi.yaml`, `main.tsx`, `routes.ts`); one contract change at a time (`lane_notes` in `docs/engineering/backlog.yaml`).
- [x] 0.5 Create branch `eng/add-offers-and-promotion-placements` from `eng/integration`; commit small, push often.

## 1. Pure rules and fixtures first

- [x] 1.1 Write `admin-ui/src/fixtures/offers-cases.json`: at least 25 cases for form validation (label length 0, 1, 80, 81, control character; price 0, 0.01, 1.499, 99999.99, 100000, text; period `validTo < validFrom`, 366 and 367 days, `validTo` before today; clock value fixed in the file). Each case: input, `today`, expected `ok` or reason code.
- [x] 1.2 Test `backend/indooro_server/src/test/java/at/htl/admin/service/OfferRulesTest.java` reading `../../admin-ui/src/fixtures/offers-cases.json` (override with system property `offers.cases`), plus state derivation cases at the Vienna day boundary (22:30 UTC and 23:30 UTC on 2026-12-13, and a summer-time date). Expected to fail.
- [x] 1.3 Create `at/htl/admin/service/OfferRules.java` (pure: `validate`, `stateOn(Offer, LocalDate)`, `today(Clock)`, `STORE_ZONE = Europe/Vienna`, reason codes as constants). Run `OfferRulesTest` green.
- [x] 1.4 Test `OfferPlacementResolverTest` with layouts built as `JsonNode` in the test: scenarios "Placement on an end cap", "Base is compared exactly" (`31` vs `310`), "Two shelves match", no layout, beacon and entrance elements ignored, product code fallback, layout without `elements`.
- [x] 1.5 Create `at/htl/admin/service/OfferPlacementResolver.java` (pure, uses `at.htl.admin.readiness.ShelfMatching`). Run green.
- [x] 1.6 Test `OfferShelfPredicatePinTest`: build one layout with shelf, beacon, entrance and category-less elements; assert the resolver's shelf set equals the set for which `StoreReadinessEvaluator` reports `SHELF_WITHOUT_PRODUCTS` or matches (use `StoreReadinessEvaluator.evaluate` on the same layout). Guards the duplicated predicate of design decision 6.
- [x] 1.7 Verify: `cd backend/indooro_server && ./mvnw -B test -Dtest='OfferRulesTest,OfferPlacementResolverTest,OfferShelfPredicatePinTest'`.

## 2. Persistence

- [x] 2.1 Test `at/htl/db/StoreOffersMigrationTest.java` in the style of `PersistenceIndexMigrationTest` (Flyway is off in tests, so check the migration text): table, FK to `stores`, `CHECK (offer_price > 0)`, `CHECK (valid_to >= valid_from)`, both indexes, no `btree_gist`.
- [x] 2.2 Add `backend/indooro_server/src/main/resources/db/migration/V<next>__store_offers.sql` per design decision 1; entity `admin/entity/StoreOfferEntity.java` (extends `AuditableEntity`, enum `OfferStatus`), repository `admin/repository/StoreOfferRepository.java` (list by store with state filter and paging, `findOverlapping(storeId, productId, from, to, excludeId)` with `PESSIMISTIC_WRITE`).
- [x] 2.3 Repository test `StoreOfferRepositoryTest` (pattern of `UpsellDismissalRepositoryTest` in `src/test/java/at/htl/admin/repository`): overlap query incl. adjacent days, withdrawn ignored, paging order.
- [x] 2.4 Verify: `./mvnw -B test -Dtest='StoreOffersMigrationTest,StoreOfferRepositoryTest'`.

## 3. Catalogue lookup

- [x] 3.1 (nicht umgesetzt wie beschrieben, siehe PR Deviations: bestehendes `getStoreProductsByIds` genutzt, Store-Scope durch `StoreOffersOpenSearchIntegrationTest` abgedeckt) Test `OpenSearchProductsByStoreAndIdsTest` (pattern of `OpenSearchProductsByNumericIdsTest`; skips locally without OpenSearch, fails when `CI=true`): `getProductsByStoreAndIds` returns only products of the given store for ids that exist in two stores, empty input does no request, more than 500 ids are chunked. — entfällt beim Abschluss: nicht umgesetzt, bestehende Methode genutzt (siehe PR Deviations)
- [x] 3.2 (nicht umgesetzt, siehe 3.1) Add `OpenSearchService.getProductsByStoreAndIds(Collection<Integer> ids, String storeId, String storeCode)` next to `getProductsByNumericIds` (new method only; apply the fail-closed read scope `applyReadScope` as `findProductById` does). Do not edit existing methods. — entfällt beim Abschluss: nicht umgesetzt, bestehende Methode genutzt (siehe PR Deviations)

## 4. Service and admin API

- [x] 4.1 Tests `StoreOfferServiceTest` (CDI-free with fakes for catalogue lookup, layout source, audit, clock): every scenario of requirements "Staff can manage offers per store", "Offers of one product do not overlap", "Offer state follows the store-local day", "An offer may have a second place" and "Offers carry honest warnings"; the audit call is verified; withdraw twice writes one entry; `isOfferable` returns true.
- [x] 4.2 Create `OfferDtos.java` (records `OfferRequest`, `OfferResponse`, `OfferPage`), `StoreOfferService.java` per design decisions 2 to 8, with a small `OfferCatalog` interface wrapping the OpenSearch calls so tests need no OpenSearch.
- [x] 4.3 Resource test `StoreOfferAdminResourceTest` (`@QuarkusTest`, role pattern of `StoreLayoutAdminResourceRoleTest`): 401 without login, 403 outside scope, 404 for an offer of another store, 201/200/409/400 with reason codes, German messages.
- [x] 4.4 Create `resource/admin/StoreOfferAdminResource.java` (`@Path("/api/stores/{storeId}/offers")`, `@RolesAllowed({"admin","region-manager","store-manager"})`, `@Tag(name = "store-offers")`, operation ids `listStoreOffers`, `createStoreOffer`, `updateStoreOffer`, `withdrawStoreOffer`). `ResourceAnnotationCoverageTest` must stay green.
- [x] 4.5 Verify: `./mvnw -B test -Dtest='StoreOfferServiceTest,StoreOfferAdminResourceTest,ResourceAnnotationCoverageTest'`.

## 5. Mobile API

- [x] 5.1 Test `MobileOfferResourceTest` (pattern of `MobileLayoutEtagTest`): scenarios of requirement "Customer apps read the offers valid today", including 404 for unreleased store, 503 for catalogue I/O error, `Cache-Control: no-cache`, limit 200, key mismatch, removed product.
- [x] 5.2 Create `resource/mobile/MobileOfferResource.java` (`@PermitAll`, `@Path("/api/mobile/stores/{storeId}/offers")`, operation id `listMobileStoreOffers`, tag `mobile-offers`) answering 404 for an unknown or non-`ACTIVE` store (as `MobileStoreService.getCurrentLayoutWithEtag`) and additionally for `released = false` (as the store list query there; `getCurrentLayoutWithEtag` itself does not check `released`); no change to `MobileStoreResource`.
- [x] 5.3 Verify: `./mvnw -B test -Dtest='MobileOfferResourceTest'`, then the whole backend: `./mvnw -B test`. _CI on f44ea487 (PR #448): backend-test full mvn verify green, admin-ui-browser functional+a11y 456 passed (visual: only the 11 pre-existing failures, store-detail unchanged); status set at merge._
- [x] 5.4 One OpenSearch-backed integration test `StoreOffersOpenSearchIntegrationTest` (pattern of `StoreIsolationOpenSearchIntegrationTest`, CI container): create product, offer, re-import keeps id and moves the layout code, mobile list shows the new regular place. Verify as the CI backend job does (`./mvnw -B verify`).

## 6. Contract

- [x] 6.1 Add paths and schemas (`OfferRequest`, `OfferResponse`, `OfferPage`, `MobileOffer`, `MobileOffersResponse`, reason codes in the descriptions) to `openspec/specs/shared-api/openapi.yaml`; run `npm run contract:types` at the repository root.
- [x] 6.2 Verify: `npm run contract:check` (repository root) and `cd backend/indooro_server && ./mvnw -B test -Dtest=OpenApiExportTest` (parity with the generated backend document).

## 7. Admin UI

- [x] 7.1 Tests first: `admin-ui/src/offers.test.ts` (fixture cases from 1.1, `deriveState`, warnings, German message mapping of reason codes, 409 message with the other period) and `admin-ui/src/api/offers.test.ts` (request shapes, error mapping with a fake fetch as in `client.test.ts`).
- [x] 7.2 Create `admin-ui/src/offers.ts`, `admin-ui/src/api/offers.ts`; make the tests green.
- [x] 7.3 Create `admin-ui/src/OffersPage.tsx` (table, state filter, form dialog with product search, withdraw confirmation; patterns of `ReadinessPage.tsx` and `ProductsPage.tsx`); route `/stores/offers` in `main.tsx` next to `ReadinessPage`; link from `StoreDetailPage.tsx`; entry in `routes.ts` only if the store page link is not enough (decide by reading `candidateNavigationPath`).
- [x] 7.4 Playwright `admin-ui/tests/browser/offers.spec.ts` with mocked API (pattern of `readiness.spec.ts`): list, create with 409 message, withdraw confirm and decline, axe check (`a11y` project).
- [ ] 7.6 `(Mensch: Baselines prüfen)` Die Schaltfläche "Angebote" im Kopf von `StoreDetailPage` ändert die visuellen Baselines `store-detail-{390x844,768x1024,1440x900}`; Baselines werden nicht regeneriert (D-10), Team prüft und aktualisiert sie.
- [x] 7.5 Verify: `cd admin-ui && npm test && npm run typecheck && npm run lint && npm run build && npm run test:browser`. _CI on f44ea487 (PR #448): backend-test full mvn verify green, admin-ui-browser functional+a11y 456 passed (visual: only the 11 pre-existing failures, store-detail unchanged); status set at merge._

## 8. Docs and hand-off

- [x] 8.1 Add a short section "Angebote" to `docs/RUNBOOK.md` (read it first, keep its style): how to create an offer, what the warnings mean, that the offer price is not verified. Docs lane: only this section, no other doc edits.
- [ ] 8.2 `(Mensch: Team-Entscheid)` Answer the open questions in `design.md` (time zone, roles, retention, price display rules) before the first real offer is shown to shoppers.
- [ ] 8.2b `(Mensch: Contract-Ledger-Freigabe)` Team approves the block `@accepted 2026-12-06 PR #448` in `api/openapi/oasdiff-accepted-breaking.txt` (seven new `ApiErrorResponse.code` values count as response-enum additions for oasdiff against `eng/integration`; EP-97 procedure).
- [ ] 8.3 `(Lokal: macOS/Xcode)` Hand-off for the split-off app change: decode `MobileOffersResponse`, show offers, optional stop. Not part of this change; do not edit `swift/**` here.

## 9. Final verification

- [x] 9.1 `cd backend/indooro_server && ./mvnw -B verify`, `cd admin-ui && npm test && npm run typecheck && npm run lint`, and `npm run contract:check` at the repository root, all green. _CI on f44ea487 (PR #448): backend-test full mvn verify green, admin-ui-browser functional+a11y 456 passed (visual: only the 11 pre-existing failures, store-detail unchanged); status set at merge._
- [x] 9.2 `npx -y @fission-ai/openspec@1.3.1 validate add-offers-and-promotion-placements --strict` green.
- [x] 9.3 Update `docs/engineering/backlog.yaml` status of EP-45 and the queue row in the PR that merges this change. _CI on f44ea487 (PR #448): backend-test full mvn verify green, admin-ui-browser functional+a11y 456 passed (visual: only the 11 pre-existing failures, store-detail unchanged); status set at merge._
