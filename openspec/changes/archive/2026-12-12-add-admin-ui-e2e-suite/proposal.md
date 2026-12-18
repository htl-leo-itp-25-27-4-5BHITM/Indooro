## Why

Every automated browser test of the admin UI today runs against a fake server. Verified in this worktree:

- `admin-ui/tests/browser/*.spec.ts` (about 35 specs, projects `functional`, `a11y`, `visual` in `admin-ui/playwright.config.ts`) serve the packaged bundle with `admin-ui/scripts/serve-candidate.mjs` (a static file server, no API) and answer every `/api/...` call with `page.route(...)` mocks (see `store-setup.spec.ts` `mockStore`, `editor.spec.ts`, helper `tests/browser/support/created.ts`). A backend change that breaks the contract between UI and API (renamed field, changed status code, missing `Location` header, a role rule) stays green.
- The root smoke suite (`playwright.config.mjs`, `backend/indooro_server/src/test/playwright/*.spec.mjs`, 7 specs, server `scripts/serve-admin-smoke.mjs`) also uses canned answers (`scripts/admin-smoke-mocks.mjs`) and tests the legacy admin under `/admin/`, not `/admin/next/`. EP-28 (`extend-ci-test-coverage`) only puts that suite into CI; it adds no real backend.
- The only tests that talk to a real backend are the `test:live*` scripts in `admin-ui/package.json` (`scripts/live-admin-smoke.mjs`, `live-*-parity.mjs`, `live-editor-*.mjs`). They need the local stack (Keycloak on 8180, PostgreSQL, OpenSearch, backend on 8080, demo passwords from the realm file), are plain Node scripts without a test runner, and run in no workflow (`grep -n "test:live" .github/workflows/*` is empty).
- Backend tests (`@QuarkusTest`, `%test.quarkus.oidc.enabled=false`) test the API without a browser.

So no automated check exists that walks the real admin flows (set up a store, edit and publish a layout, import products, release the store) through the real UI against the real API and database.

## What Changes

- New Playwright config `admin-ui/playwright.e2e.config.ts` and test directory `admin-ui/tests/e2e/`, separate from `tests/browser`, so the existing three projects and their mocks stay untouched.
- Test infrastructure, no Keycloak and no Docker needed by the tests themselves: a tiny mock OpenID provider (`tests/e2e/support/mock-idp.mjs`, Node built-ins only) serves discovery and JWKS and mints RS256 access tokens for the three demo identities that migration V4/V5 already seeds (subjects `1111...`, `2222...`, `3333...`). The real backend runs unchanged (uber-jar `opensearch-api-1.0.0-SNAPSHOT-runner.jar`, profile prod, settings only through environment variables and `-D` flags) and validates those tokens like Keycloak tokens. Pages receive `Authorization: Bearer` through the browser context.
- Four flows, each against the real backend and a fresh PostgreSQL database, with unique data per test: (1) store setup (create store, setup checklist, role scope), (2) layout edit (open editor, change, save draft, publish, reload, version listed), (3) catalogue CSV import into a store, (4) release (admin releases the store, anonymous `GET /api/mobile/stores` lists it, withdrawal removes it, store manager may not release).
- New workflow `.github/workflows/admin-e2e.yaml` with PostgreSQL and OpenSearch service containers, building the admin bundle into the backend resources and the backend jar, running `npm run test:e2e`, uploading the report on failure.
- New npm scripts `test:e2e` in `admin-ui/package.json`; short run guide in `admin-ui/README.md`.

## Capabilities

### New Capabilities

- `admin-ui-e2e`: which admin flows are verified end to end against a real backend, how identity is provided in that environment, isolation and honesty rules for the suite.

### Modified Capabilities

- None. The existing `admin-platform-management`, `store-layout-management` and `ui-quality` requirements are exercised, not changed.

## Impact

- Files (new): `admin-ui/playwright.e2e.config.ts`, `admin-ui/tests/e2e/**` (support, 4 specs, 1 unit test for the mock provider), `.github/workflows/admin-e2e.yaml`. Edited: `admin-ui/package.json` (two scripts), `admin-ui/README.md`, `admin-ui/eslint.config.mjs` only if the new folder needs a rule.
- API, database, Flyway, contract, product code: none. No change to `application.properties`; the e2e environment sets properties by environment variable (`OIDC_AUTH_SERVER_URL`, `DB_HOST`, `OPENSEARCH_PORT`, ... plus `-D%prod.opensearch.host`) and `-Dquarkus.flyway.placeholders.demoAccess=true`.
- Dependencies by EP id: none hard. Soft EP-28: if it is merged first, its inventory `.github/test-inventory.json` must list the new suite (task 0.3). Soft EP-55 (accessibility) and EP-49/EP-50 (roles, error model): they change the same pages; the e2e specs use role and label locators like the existing specs and are adjusted by whichever change lands later.
- Shared files that can conflict: `admin-ui/package.json` (EP-55, EP-28), `admin-ui/README.md`, `.github/test-inventory.json` (EP-28). The workflow is a new file, so `ci.yaml` is not edited; the `ci` lane rule "one writing session at a time" is still honoured by running this change when no ci-lane change is in progress.
- Dependencies (new): none in the repository. `@playwright/test` 1.60.0 is already a devDependency; token signing uses `node:crypto`.
- Cloud class: 3. Harness, mock provider unit test, typecheck and lint run on Linux without a database. The real runs need PostgreSQL 16 (and OpenSearch 2.9 for flow 3); the first run happens in GitHub Actions or locally with Docker and is tagged `(Lokal: Docker oder PostgreSQL 16)` / `(Mensch: ...)`.
- Not in the change: replacing or editing any existing mocked spec; visual or a11y tests (EP-55); running against Keycloak (the live scripts remain the Keycloak check); the legacy `/admin/` UI; the customer web app; iOS and Android; load or performance tests; production or hosted environments.
