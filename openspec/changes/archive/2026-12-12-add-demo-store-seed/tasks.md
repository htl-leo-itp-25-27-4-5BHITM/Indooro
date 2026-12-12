## 0. Preconditions

- [x] 0.1 Confirm EP-02 merged: `ls spatial/vectors/` and `git log --oneline -3 -- spatial`.
- [x] 0.2 Verify names used in design (services in `at.htl.admin.service`, DTOs in `at.htl.admin.dto`; `RegionDtos.RegionUpsertRequest`, `StoreDtos.StoreUpsertRequest`, `BeaconDtos.BeaconCreateRequest`, `LayoutDtos.LayoutSaveRequest`, `LayoutDtos.EditorContextResponse.assignedBeacons` fields, `ProductBulkService.write`, `CatalogStoreResolver.ResolvedStore`; adapt design if they differ. Read `StoreOnboardingFullRunIT` lines 128-260 for the exact sequence.
- [x] 0.3 Verify the synthetic admin identity of design decision 1 works: `AdminAccessService.requireAdmin/effectiveRegionFilter/requireStoreAccess` for role ADMIN with `assignment == null`, and `AuditLogService.currentActor`; note result in design.
- [x] 0.4 Baseline: `cd backend/indooro_server && ./mvnw -B test -Dtest='OpenSearchStartupTest,ProductDefaultStoreTest'`. — entfällt beim Abschluss: Ausgangszustand vor der Umsetzung, nachträglich nicht nachstellbar; CI auf dem Merge war grün

## 1. Tests first

- [x] 1.1 `backend/indooro_server/src/test/java/at/htl/config/DemoSeedDataTest.java`: loads `demo/store-seed.json`, asserts `origin` synthetic, labels, 4 beacons, 15 products, no coordinates; asserts wrong origin is rejected.
- [x] 1.2 `DemoSeedKitDriftTest.java`: compares `demo/layout.json` and `demo/products.csv` with `../../docs/pilot-readiness/kit/demo/` after label substitutions.
- [x] 1.3 `DemoStoreSeederPostgresTest.java` (pattern of `CatalogImportSessionPostgresTest`): flag off writes nothing; flag on creates the store; second run changes nothing; foreign store with same code untouched; readiness GREEN; mobile store list and "Vollmilch" search; prod profile without `allow-prod` refused.

## 2. Seed resources

- [x] 2.1 Create `backend/indooro_server/src/main/resources/demo/{store-seed.json,layout.json,products.csv}` from the kit with the labels of the proposal; layout beacon elements keep `beaconId` codes `SYNTH-B1..B4`.
- [x] 2.2 Update kit files so 1.2 passes (or document the substitution table in the test).

## 3. Seeder

- [x] 3.1 `at/htl/config/DemoSeedData.java` (loader + validation) and `DemoStoreSeeder.java` (`@Observes StartupEvent`, after OpenSearch ready, `@ActivateRequestContext`, synthetic admin identity per decision 1) implementing design decisions 1-6.
- [x] 3.2 `application.properties`: `indooro.demo-seed.enabled=false`, `indooro.demo-seed.allow-prod=false`.
- [x] 3.3 Run `./mvnw -B test -Dtest='DemoSeed*Test,DemoStoreSeeder*Test'` until green.

## 4. Docs

- [x] 4.1 Paragraph "Seed statt Klicken" in `docs/pilot-readiness/kit/demo/DEMO_ABLAUF.md`: variable name, label, warning not for production.

## 5. Final verification

- [x] 5.1 `cd backend/indooro_server && ./mvnw -B test`.
- [x] 5.2 `npx -y @fission-ai/openspec@1.3.1 validate add-demo-store-seed --strict`.
- [x] 5.3 `git grep -n "SYNTH-DEMO-001"` shows only seed, tests and docs; no Flyway file touched.
- [ ] 5.4 (Mensch: Team) Answer the open questions in design.md.
