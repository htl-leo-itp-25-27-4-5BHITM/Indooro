## Context

Existing material (see proposal): kit `docs/pilot-readiness/kit/demo/*`, `StoreOnboardingFullRunIT` (REST sequence: region, store, beacons + assign, layout save + activate, readiness, bulk products, release), services `RegionAdminService.createRegion`, `StoreAdminService.createStore/releaseStore`, `BeaconAdminService.createBeacon/assignBeacon`, `StoreLayoutAdminService.saveLayoutVersion/activateLayoutVersion/getEditorContext`, `ProductBulkService.write(List<Product>, ResolvedStore)`. Start-up hook pattern: `OpenSearchStartup.onStart(@Observes StartupEvent)`.

## Goals / Non-Goals

Goals: one reproducible, labelled synthetic store available on demand in dev and e2e stacks; same rules as real onboarding (no shortcut through SQL); idempotent; safe by default.
Non-goals: production seeding, Flyway data, new users or roles, realistic retail data, simulator layouts (EP-58).

## Decisions

1. Seeder in code, not Flyway and not SQL. Flyway runs in prod (V17 exists only to undo the demo access of V4/V5). A bean calling the same services as the REST resources (package `at.htl.admin.service`) keeps validation (`LayoutDocumentValidator`, reachability, store-scoped catalogue rules). Verified problem: these services call `AdminAccessService.requireAdmin()/requireStoreAccess()`, and `currentUser()` throws `NotAuthorizedException` for an anonymous identity, so a plain start-up call would fail. Chosen: the seeder runs inside `@ActivateRequestContext`, sets a non-anonymous `SecurityIdentity` (principal `system:demo-seed`, role `admin`) through `CurrentIdentityAssociation` and primes `RequestCurrentAdminUser.remember(new CurrentAdminUser("system:demo-seed", "demo-seed", null, AdminRole.ADMIN, null))`; no change to `AdminAccessService` (admin lane). Task 0.3 verifies that the ADMIN branches never dereference `assignment()`; if they do, fall back to repositories plus `LayoutDocumentValidator` for that step and record it here. Alternative: Node script against REST (needs a token, Keycloak or mock IdP; rejected). Alternative: `import.sql` (Hibernate only, `database.generation=validate`; rejected).
2. Opt-in flag `indooro.demo-seed.enabled` default false everywhere, including `%dev`; e2e and demo set `INDOORO_DEMO_SEED_ENABLED=true`. `%prod` additionally needs `indooro.demo-seed.allow-prod=true`, otherwise the seeder logs one line and does nothing. Alternative: auto on in `%dev` (rejected: surprises developers, pollutes the store list).
3. Data lives in `src/main/resources/demo/` (classpath), because `docs/` is not packaged. A test compares them with the kit (normalised JSON/CSV after the documented label substitutions) so there is one logical dataset. Alternative: build step copying docs files (rejected: Maven/CI path-filter changes outside the lane).
4. Idempotency key: store code `SYNTH-DEMO-001`. Present and name starts with `SYNTHETISCH`: skip silently. Present and not synthetic: warn, skip. Absent: run the sequence in one transaction per step in the order beacons before layout activation (backend rule noted in `scripts/ops/full_run/README.md`). A failed step logs the step and leaves the partial store, which the next start completes (each step checks for its own result: region by code, beacons by code, active layout, product count).
5. Beacon identity in layout: the seeder takes `getEditorContext(storeId).assignedBeacons` and copies `uuid/major/minor/identityKey/beaconDbId` into the layout beacon elements, exactly as `StoreOnboardingFullRunIT` does. Field names verified in task 0.2.
6. Products carry `storeId`/`storeCode` (fields of `at.htl.model.Product`) and go through `ProductBulkService.write` so layout codes are checked against the active layout.
7. Audit: `AuditLogService.log` takes the actor from the identity of decision 1 (role `admin`, subject `system:demo-seed`); the fallback `Actor.SYSTEM` exists for anonymous callers but is not reached.

## Implementation notes (task 0.2, 0.3)

Task 0.2: names verified; `StoreUpsertRequest` has two more fields than the design lists (`notes`, `readinessProfile`, passed as given/null); `EditorBeaconResponse` fields are `beaconId, beaconCode, identityKey, uuid, major, minor` and the layout beacon keys are `beaconDbId, identityKey, uuid, major, minor`. `ProductBulkService.writeChecked` (layout code check against the active layout) is used instead of `write`. Task 0.3: all ADMIN branches of `AdminAccessService` (`requireAdmin`, `requireStoreAccess`, `requireStoreCreateAccess`, `effectiveRegionFilter`) return before touching `assignment()`; `AuditLogService.currentActor` resolves the synthetic user (role `admin`, label `demo-seed`, subject `system:demo-seed`), so no fallback to repositories was needed. Reads in the seeder that must see the committed `released` flag run in their own transaction, because a request-scoped Hibernate session caches entities read outside a transaction.

## Data shape

`demo/store-seed.json`: `{ "schema": "indooro-demo-seed/1", "origin": "synthetic", "region": {code,name,description}, "store": {storeCode,name,street,zipCode,city,country,notes}, "beacons": [{code,uuid,major,minor}], "layoutFile": "layout.json", "productsFile": "products.csv" }`. Address: fictitious (`Beispielgasse 1`, `0000`, city `Beispielstadt`), no coordinates. `origin: synthetic` is checked by the loader; any other value aborts.

## Error cases

Flag off: bean does nothing, no log above DEBUG. Seed file missing or `origin` not `synthetic`: start-up continues, one ERROR line (a demo seed must never block the server). OpenSearch not ready: seeder runs after `OpenSearchStartup` ready flag (observer priority) or skips with a WARN and retries on the next start. Service rejects the layout (validation or readiness): ERROR with the finding codes; the test pins the shipped layout to GREEN so this cannot ship.

## Risks

Seed data goes stale when readiness rules change: the GREEN test fails first. A real operator enabling the flag in prod: double flag plus synthetic labels make it visible and removable (`archiveStore`). Drift between kit and resources: drift test.

## Migration

None. Existing databases are untouched; flag defaults off.

## Open questions for the team

1. Should the flag be on by default in `%dev`? (proposed: no)
2. Is the synthetic admin identity of decision 1 acceptable, or should `AdminAccessService` get an explicit system path (admin-lane change)?
3. Should the V4/V5 demo `store-manager` assignment (bound to `SPAR-Leonding-001`) be re-scoped to the demo store for the dev stack (EP-71)? This change leaves V4/V5 untouched.
4. Fate of `demoproducts.ndjson` (delete or keep as legacy bulk sample).
