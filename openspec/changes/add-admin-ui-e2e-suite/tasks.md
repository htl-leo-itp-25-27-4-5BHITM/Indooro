## 0. Preconditions

- [x] 0.1 Merge `origin/eng/integration` into the branch. Confirm no change in `admin-ui/playwright.e2e.config.ts`, `admin-ui/tests/e2e/` or `.github/workflows/admin-e2e.yaml` exists; check whether EP-28 (`.github/test-inventory.json`) and EP-55 (`admin-ui/package.json` scripts) are merged and adapt tasks 4.2 and 5.2.
- [x] 0.2 Verify identities: `grep -n "11111111\|22222222\|33333333" backend/indooro_server/src/main/resources/db/migration/V*.sql keycloak/realm/indooro-realm.json` shows the three subjects with roles `admin`, `region-manager`, `store-manager`; confirm the role claim the backend reads (`quarkus.oidc.roles.role-claim-path`, default) so the mock token carries it.
- [ ] 0.3 `(Lokal: Docker oder PostgreSQL 16)` Start PostgreSQL 16 and OpenSearch 2.9 locally (`docker run --rm -p 127.0.0.1:5433:5432 -e POSTGRES_DB=indooro -e POSTGRES_USER=indooro -e POSTGRES_PASSWORD=e2e-only postgres:16`, OpenSearch as in `docker-compose.yml` service `opensearch`). Without Docker only groups 1, 2 and the typecheck/lint steps of group 6 can run; the real-backend tasks stay open.
- [ ] 0.4 `(Lokal: Docker oder PostgreSQL 16)` Spike: build the bundle and jar (`cd admin-ui && npm run package:candidate`, `cd backend/indooro_server && mvn -B package -DskipTests`), start the jar with the environment of design decision 3 and a manual mock provider (group 1 code), then `curl -H "Authorization: Bearer <token>" http://127.0.0.1:8089/api/admin/me` returns 200 with role `admin`, and `curl` of `/admin/next/` with the header returns 200 HTML. If the HTML answer is a redirect, use the `context.route` fallback of design decision 2 and write that into `support/auth.ts`. If bearer tokens are rejected for another reason, stop and record an open question (do not change `application.properties`).

## 1. Mock identity provider (tests first)

- [x] 1.1 Write `admin-ui/tests/e2e/support/mock-idp.test.ts` (run with `node --import tsx --test`): discovery document contains `issuer` equal to `${idp}/realms/indooro` and a `jwks_uri`; a minted token verifies with the published JWK (`node:crypto` `verify`), has `sub`, `realm_access.roles`, `groups`, `exp` 300 s ahead; unknown user answers 400; the server binds `127.0.0.1` only.
- [x] 1.2 Implement `admin-ui/tests/e2e/support/mock-idp.mjs`: in-memory RSA 2048 key, endpoints of "Data shapes", `E2E_IDP_PORT` default 4191, prints one line "mock idp listening". Verify: `cd admin-ui && node --import tsx --test tests/e2e/support/mock-idp.test.ts`.
- [x] 1.3 Add `admin-ui/tests/e2e/support/env.ts` (`E2eEnv`, run id, ports) and `auth.ts` (`tokenFor(user)`, `authedContext(browser, user)` using the result of task 0.4).

## 2. Environment guard and server start

- [x] 2.1 Write `admin-ui/tests/e2e/support/guard.test.ts`: host `127.0.0.1`, `localhost` accepted; `db.example.org` refused unless in `E2E_ALLOWED_DB_HOSTS`; missing `E2E_DB_HOST` refused with a message naming the variable.
- [x] 2.2 Implement `support/guard.ts` and `support/start-backend.mjs` (spawns `java -jar ../backend/indooro_server/target/opensearch-api-1.0.0-SNAPSHOT-runner.jar` (uber-jar, `quarkus.package.type=uber-jar`; overridable with `E2E_BACKEND_JAR`) with the environment and `-Dquarkus.flyway.placeholders.demoAccess=true`; for project `e2e` adds `-Dindooro.opensearch.startup-prepare.enabled=false`; forwards stdout, keeps the last 200 lines for failure messages; stops on SIGTERM). Verify: `node --import tsx --test tests/e2e/support/guard.test.ts`.
- [x] 2.3 Write `admin-ui/playwright.e2e.config.ts`: `testDir: "tests/e2e"`, projects `e2e` (flows 1, 2, 4) and `e2e-catalog` (flow 3), `workers: process.env.CI ? 2 : 1`, `timeout: 60_000`, `webServer` array in order (mock provider first, then backend, `timeout: 180_000`, url `${backend}/q/health` or `/api/mobile/stores`, whichever answers without auth: verify in 0.4), `globalSetup: "tests/e2e/support/global-setup.ts"`. Verify: `cd admin-ui && npx playwright test -c playwright.e2e.config.ts --list` lists the projects without starting servers.
- [x] 2.4 `support/global-setup.ts`: calls `GET /api/admin/me` with the admin token; asserts role `admin`; on 403 throws "demoAccess placeholder not active".
- [x] 2.5 `support/api.ts`: typed helpers `createStore(token, overrides)`, `getStore`, `listVersions`, `listMobileStores` (anonymous), `listProducts` (`GET /api/admin/products?storeId=...`), `createRegion` (admin, `POST /api/regions`, unique code; `createStore` needs a `regionId`), all using `fetch` against the backend and the unique code builder `E2E-<runid>-<n>`; no mocks.

## 3. Flows (each spec: write, run, fix)

- [x] 3.1 `tests/e2e/store-setup.spec.ts`: admin creates a store through `/admin/next/stores/new/` (locators as `tests/browser/store-create.spec.ts`), asserts the detail page and the "Einrichtung" checklist (`section` role region, step `store` done), read-back via `getStore`; store-manager context: "Zugriff verweigert" and `POST /api/stores` 403. `(Lokal: Docker oder PostgreSQL 16)` `cd admin-ui && npx playwright test -c playwright.e2e.config.ts --project=e2e store-setup`.
- [ ] 3.2 `tests/e2e/layout-edit.spec.ts`: store by API, editor via `/admin/next/editor/?storeId=<id>`, change as in `tests/browser/editor.spec.ts` (layers list, duplicate), "Entwurf speichern", wait for the `POST .../layout/versions` response, "Veröffentlichen", reload, assert the change, `listVersions` shows a published version, anonymous `GET /api/mobile/stores/<id>/layout/current` contains it. Same command with `layout-edit`.
- [x] 3.3 `tests/e2e/release.spec.ts`: store by API, release in the store detail ("Kundenansicht", accept the confirm dialog with `page.once("dialog", ...)`), `listMobileStores` contains the store, "Freigabe zurücknehmen" removes it; store-manager context: no release button and `PATCH /api/stores/<id>/release` 403. Same command with `release`.
- [ ] 3.4 `tests/e2e/catalog-import.spec.ts` (project `e2e-catalog`): store by API, `/admin/next/products/`, select the store, upload a generated CSV with 3 rows (header from `admin-ui/src/catalogCsv.ts`) via `setInputFiles` on `#product-csv-file`, click "Produkte importieren", assert the "Importergebnis" region reports 3, `listProducts` (`/api/admin/products`) returns 3. `(Lokal: Docker oder PostgreSQL 16)` `npx playwright test -c playwright.e2e.config.ts --project=e2e-catalog`.
- [ ] 3.5 Run all four twice on the same database with different `E2E_RUN_ID` (scenario "Two runs on one database"); fix any assumption on empty tables. `(Lokal: Docker oder PostgreSQL 16)`

## 4. Scripts and docs

- [ ] 4.1 `admin-ui/package.json`: add `"test:e2e": "playwright test -c playwright.e2e.config.ts"` and `"pretest:e2e": "npm run package:candidate"`; `"test:e2e:unit": "node --import tsx --test tests/e2e/support/*.test.ts"`. Do not touch existing scripts. Verify `cd admin-ui && npm run test:e2e:unit` and `npm run test:browser -- --list` still lists only `tests/browser` specs.
- [ ] 4.2 If EP-28's `.github/test-inventory.json` exists: add the suite `admin-ui/tests/e2e` with workflow `admin-e2e.yaml` and command `npm run test:e2e`; run its checker `python3 scripts/ci/check_test_inventory.py`.
- [ ] 4.3 `admin-ui/README.md`: section "End-to-end tests" (prerequisites, environment variables of "Data shapes", how to start PostgreSQL and OpenSearch, which flows, difference to `test:browser` and `test:live`).

## 5. Workflow

- [ ] 5.1 `.github/workflows/admin-e2e.yaml`: name `Admin E2E`, triggers like `spatial-model.yaml` (pull requests to `main` and `eng/integration`, push to `main`, path filter `admin-ui/**`, `backend/indooro_server/**`, `keycloak/realm/**`, the workflow file), `permissions: contents: read`, concurrency group per ref, job on `ubuntu-24.04` (Playwright 1.60 constraint as in `ci.yaml` `admin-ui-browser`), `timeout-minutes: 20`, services `postgres:16` and `opensearchproject/opensearch:2.9.0` (health checks copied from `ci.yaml` `backend-test`), steps: checkout, setup-java 21 temurin with maven cache, setup-node from `admin-ui/.nvmrc`, `npm ci --no-audit --no-fund`, `npx playwright install --with-deps chromium`, `npm run package:candidate`, `mvn -B package -DskipTests` (comment: backend tests run in `ci.yaml`), `npm run test:e2e:unit`, `npm run test:e2e -- --reporter=list,html --trace=retain-on-failure`, upload artefact `admin-e2e-report` with `if: always()` and `if-no-files-found: ignore`. No secrets, no `continue-on-error`.
- [ ] 5.2 `(Mensch: Team)` Push the branch and confirm the first workflow run is green in GitHub Actions; record the run time in the PR text and decide open questions 1 and 2 of design.md.

## 6. Final verification

- [ ] 6.1 `cd admin-ui && npm ci --no-audit --no-fund && npm run lint && npm run typecheck && npm test && npm run test:e2e:unit` green (Linux, no database).
- [ ] 6.2 `cd admin-ui && npm run test:browser` still green and unchanged in size (existing suites untouched).
- [ ] 6.3 `(Lokal: Docker oder PostgreSQL 16)` `cd admin-ui && npm run test:e2e` green with PostgreSQL and OpenSearch running; then `E2E_DB_HOST=db.example.org npm run test:e2e` exits non-zero before the backend starts.
- [ ] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate add-admin-ui-e2e-suite --strict` passes.
- [ ] 6.5 `git diff --stat origin/eng/integration -- backend swift api` is empty (no product code touched).
