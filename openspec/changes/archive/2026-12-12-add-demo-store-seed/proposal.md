## Why

Demos and the local dev stack (EP-71 `add-local-dev-stack`, which names EP-72 as the owner of a richer demo store) need a store that exists in a running backend without a person clicking it together. EP-56 `add-admin-ui-e2e-suite` does not use this seed: it creates its own data per test (`E2E-<runid>-<n>`) through the API, starts the backend without this flag and changes no `application.properties`; both changes are independent, and a later e2e flow may opt in with the environment variable. Narrowed after checking what exists (verified in the repository):

- `demoproducts.ndjson` (306 lines = 153 products, OpenSearch `_bulk` format, no store, layout codes of the old test room). `scripts/pilot-data/README.md` marks it outdated. Not a store seed.
- Flyway `V4__user_access_assignments.sql` / `V5__seed_demo_user_access_assignments.sql` seed only three demo access assignments (no store data except the `store-manager` link to `SPAR-Leonding-001` when that store exists); `V17__disable_demo_access_outside_dev.sql` disables them outside `%dev`/`%test` (placeholder `demoAccess`). There is no `import.sql` in the backend (`src/main/resources` holds `application.properties`, `default-layout.json`, `db/`, `opensearch/`, `readiness/`). Flyway is the wrong place for demo data: it runs in production.
- `swift/.../Fixtures/Layouts/layout-demosupermarkt.json` (and copies) are iOS fixtures, not backend data.
- `docs/pilot-readiness/kit/demo/` already holds a complete, consistent dataset: `dataset.json` (region, store `DEMO-FULLRUN-001`, 4 beacons `DEMO-B1..B4`, second market), `demo-layout.json` (6 x 10 m, 1 entrance, 6 shelves, 4 beacon places), `demo-markt.csv` (15 products matching the shelves), `demo-markt-fehler.csv`. `scripts/ops/full_run/` plus `StoreOnboardingFullRunIT` provision it, but only into throwaway containers through `@TestSecurity`, and only when `-Dfullrun.payload` is set. Nothing provisions it into a normal dev or e2e stack.

Gaps this change closes: (1) no way to load that dataset into a running dev/e2e backend idempotently; (2) the kit names are not clearly synthetic ("Demo-Markt Full-Run", layout `shopName` "Demo-Markt Sprint-Review", Leonding address `Teststrasse 1`); (3) the kit layout carries beacon codes without identity (`NO_BEACONS` / `BEACON_WITHOUT_IDENTITY` readiness findings, see `scripts/ops/full_run/README.md`, section "Befund"), so a freshly loaded store is not GREEN.

## What Changes

- New opt-in start-up seeder `at.htl.config.DemoStoreSeeder` in the backend: when `indooro.demo-seed.enabled=true` it creates, once, one region, one store, four beacons (assigned), the layout (with beacon identity filled in like the editor does) and the 15-product catalogue through the existing admin services (run under a synthetic system admin identity, see design decision 1), then releases the store. Default `false` in every profile, including `%dev` (switched on explicitly with the environment variable `INDOORO_DEMO_SEED_ENABLED=true`), and the seeder refuses to run when the active profile is `prod` unless `indooro.demo-seed.allow-prod=true` is also set (never set by this change).
- Seed data as classpath resources `backend/indooro_server/src/main/resources/demo/store-seed.json` (+ layout and products). A drift test asserts that these equal the kit files after the labelling edits, so the kit stays the single human-readable source.
- Labelling: region `SYNTHETISCH Demo-Region`, store name `SYNTHETISCH Demo-Markt (keine echte Filiale)`, store code `SYNTH-DEMO-001`, layout `shopName` starts with `SYNTHETISCH`, store `notes` says "Erfundene Daten fuer Demos und Tests. Keine Messung, kein realer Markt.", beacon codes `SYNTH-B1..B4` with the UUID already used by the kit. No real chain name, no real street address; the kit's `latitude`/`longitude` (Leonding) are dropped.
- Idempotent: keyed by store code; a second start changes nothing and writes no audit rows. A store that exists but is not synthetic (name without prefix) makes the seeder log a warning and stop, never overwrite.
- Result is readiness GREEN (reachability from EP-02 / `add-layout-reachability-validation` included) and visible in `/api/mobile/stores` after release; product search finds the three probe products at the kit's layout codes.
- Docs: `docs/pilot-readiness/kit/demo/DEMO_ABLAUF.md` gets a "Seed statt Klicken" paragraph (docs lane edit is one paragraph).

## Capabilities

### New Capabilities
- `demo-store-seed`: opt-in, idempotent, clearly labelled synthetic demo store (region, store, beacons, layout, catalogue) for demos and e2e tests.

### Modified Capabilities
- none. Layout, readiness, catalogue and beacon rules stay as in `store-layout-management`, `catalog-maintenance-operations`, `domain-model`.

## Impact

- New: `backend/indooro_server/src/main/java/at/htl/config/DemoStoreSeeder.java` (+ small `DemoSeedData` record loader), `backend/indooro_server/src/main/resources/demo/*.json`, tests under `backend/indooro_server/src/test/java/at/htl/config/`. Edited: `application.properties` (two lines: `indooro.demo-seed.enabled=false`, `indooro.demo-seed.allow-prod=false`), `docs/pilot-readiness/kit/demo/DEMO_ABLAUF.md` (one paragraph).
- Lane `backend-platform` (`at/htl/config/**`, `application.properties` one-line edits). Reads, never edits, layout-lane services (`StoreLayoutAdminService`, readiness) and catalogue-lane `ProductBulkService`.
- Dependencies: EP-02 (merged; reachability and spatial rules decide that the demo layout is valid). Soft EP-12 (merged; readiness GREEN includes its reachability findings), EP-71 (specified in parallel, independent: its `stack.sh seed` runs `scripts/dev/seed_readiness_demo.py` (codes `DEMO-REGION`, `DEMO-MITTE`, `DEMO-LEER`, no collision with `SYNTH-DEMO-001`) and exposes `STACK_SEED_SCRIPT` so a follow-up can repoint it or pass `INDOORO_DEMO_SEED_ENABLED=true` to `stack.sh backend`; neither file is edited here, any order works), EP-58 (generator for simulator layouts; no overlap, EP-58 explicitly leaves backend seeding to this change).
- Cloud class 1 (Quarkus test with the project's existing PostgreSQL/OpenSearch test setup on Linux). No Flyway migration, no OpenAPI change, no generated types.
- Not in the change: Flyway data, Keycloak users or realm edits, demo access assignments (V4/V5 untouched), real or scraped catalogues, 153-product `demoproducts.ndjson` (stays as is, deprecated), offers, recipes, layouts for the simulator (EP-58), iOS fixtures, any production seeding, Android.
