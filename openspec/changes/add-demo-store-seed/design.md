## Context

Existing material (see proposal): kit `docs/pilot-readiness/kit/demo/*`, `StoreOnboardingFullRunIT` (REST sequence: region, store, beacons + assign, layout save + activate, readiness, bulk products, release), services `RegionAdminService.createRegion`, `StoreAdminService.createStore/releaseStore`, `BeaconAdminService.createBeacon/assignBeacon`, `StoreLayoutAdminService.saveLayoutVersion/activateLayoutVersion/getEditorContext`, `ProductBulkService.write(List<Product>, ResolvedStore)`. Start-up hook pattern: `OpenSearchStartup.onStart(@Observes StartupEvent)`.

## Goals / Non-Goals

Goals: one reproducible, labelled synthetic store available on demand in dev and e2e stacks; same rules as real onboarding (no shortcut through SQL); idempotent; safe by default.
Non-goals: production seeding, Flyway data, new users or roles, realistic retail data, simulator layouts (EP-58).

## Decisions

1. Seeder in code, not Flyway and not SQL. Flyway runs in prod (V17 exists only to undo the demo access of V4/V5). A bean calling the same services as the REST resources keeps validation (`LayoutDocumentValidator`, reachability, store-scoped catalogue rules). Alternative: Node script against REST (needs a token, Keycloak or mock IdP; rejected). Alternative: `import.sql` (Hibernate only, `database.generation=validate`; rejected).
2. Opt-in flag `indooro.demo-seed.enabled` default false everywhere, including `%dev`; e2e and demo set `INDOORO_DEMO_SEED_ENABLED=true`. `%prod` additionally needs `indooro.demo-seed.allow-prod=true`, otherwise the seeder logs one line and does nothing. Alternative: auto on in `%dev` (rejected: surprises developers, pollutes the store list).
3. Data lives in `src/main/resources/demo/` (classpath), because `docs/` is not packaged. A test compares them with the kit (normalised JSON/CSV after the documented label substitutions) so there is one logical dataset. Alternative: build step copying docs files (rejected: Maven/CI path-filter changes outside the lane).
4. Idempotency key: store code `SYNTH-DEMO-001`. Present and name starts with `SYNTHETISCH`: skip silently. Present and not synthetic: warn, skip. Absent: run the sequence in one transaction per step in the order beacons before layout activation (backend rule noted in `scripts/ops/full_run/README.md`). A failed step logs the step and leaves the partial store, which the next start completes (each step checks for its own result: region by code, beacons by code, active layout, product count).
5. Beacon identity in layout: the seeder takes `getEditorContext(storeId).assignedBeacons` and copies `uuid/major/minor/identityKey/beaconDbId` into the layout beacon elements, exactly as `StoreOnboardingFullRunIT` does. Field names verified in task 0.2.
6. Products carry `storeId`/`storeCode` (fields of `at.htl.model.Product`) and go through `ProductBulkService.write` so layout codes are checked against the active layout.
7. Audit: the seeder writes audit rows through the services with actor `system:demo-seed` (verify how `AuditLogService` takes an actor without a request; open question 2).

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
2. Actor name and audit handling for system-initiated writes.
3. Should the three V4/V5 demo assignments be re-scoped to the demo store for e2e (EP-56 currently scopes them itself)?
4. Fate of `demoproducts.ndjson` (delete or keep as legacy bulk sample).
