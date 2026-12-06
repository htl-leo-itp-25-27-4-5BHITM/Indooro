## Context

- `admin-ui/playwright.config.ts` has `testDir: "tests/browser"` and one `webServer` (static candidate server on `ADMIN_TEST_PORT`, default 4188). Not reusable for a real backend.
- The admin bundle is built into the backend resources by `npm run package:candidate` (`admin-ui/scripts/package-candidate.mjs`), served by Quarkus under `/admin/next/` (CI `backend-test` checks `backend/indooro_server/src/main/resources/META-INF/resources/admin/next/index.html`).
- Auth in the backend: `quarkus.oidc.application-type=hybrid`, `roles.source=accesstoken`; `/admin`, `/admin/*`, `/api/admin/*`, `/api/regions*`, `/api/stores*`, `/api/beacons*` need authentication (`application.properties`). `AdminAccessService.resolveUser` takes the subject from the JWT, requires an ACTIVE row in `user_access_assignments` for it and requires `identity.hasRole(<assigned role>)`. Migrations V4/V5 seed three assignments for subjects `11111111-...` (admin), `22222222-...` (region-manager), `33333333-...` (store-manager); V17 disables them unless the Flyway placeholder `demoAccess` is `true` (default `false`, `true` in `%dev` and `%test`).
- `keycloak/realm/indooro-realm.json` defines the same three users with ids `1111...`, `2222...`, `3333...` and realm roles.
- Release endpoints (`PATCH /api/stores/{id}/release|withdraw`) and the "Kundenansicht" section exist (`StoreDetailPage.tsx`); the editor has "Entwurf speichern" and "Veröffentlichen" (`tests/browser/editor.spec.ts`).
- Catalogue import UI: `ProductCsvImport.tsx` (file input id `product-csv-file`, button "Produkte importieren"); products live in OpenSearch.

## Goals / Non-Goals

Goals: real UI, real backend, real PostgreSQL; contract drift between UI and API fails a test; deterministic and parallel-safe; runs in GitHub Actions without paid services or secrets.

Non-goals: Keycloak itself (the login redirect, realm import), replacing mocked specs, visual or accessibility checks, performance, hosted environments, new product behaviour.

## Decisions

1. **Mock OpenID provider instead of Keycloak.** Alternative A: start Keycloak in Docker with the realm file (what `live-*.mjs` do): needs a Docker daemon, demo passwords, 30 to 60 s start, and the realm file uses secret placeholders. Alternative B: a Quarkus test profile that disables OIDC (like `%test`): needs product code and would not exercise role checks. Chosen: Node mock that serves `/.well-known/openid-configuration` and `/protocol/openid-connect/certs` and signs RS256 tokens (`node:crypto`, key generated per run, never written to disk). The backend code path for bearer tokens, role mapping and access assignment is real. The code-flow login redirect is not covered (stays with `test:live`).
2. **Bearer on the browser context, not cookies.** Hybrid OIDC treats a request with `Authorization: Bearer` as service flow. `browser.newContext({ extraHTTPHeaders })` sends it on page loads and `fetch` alike (all same origin). Risk: if the hybrid mechanism redirects the HTML navigation anyway, task 0.4 falls back to a Playwright `context.route` that adds the header to every request (the backend is still real). Decided by an actual run in task 0.4.
3. **Backend started as built artefact, config by environment.** `java -jar backend/indooro_server/target/opensearch-api-1.0.0-SNAPSHOT-runner.jar` with `OIDC_AUTH_SERVER_URL=http://127.0.0.1:<idp>/realms/indooro`, `OIDC_CLIENT_SECRET=e2e-only-not-a-secret`, `DB_HOST/DB_PORT/DB_NAME/DB_USERNAME/DB_PASSWORD`, `OPENSEARCH_PORT` and `-D%prod.opensearch.host=127.0.0.1` (application.properties sets `%prod.opensearch.host=opensearch`, which wins over a plain `OPENSEARCH_HOST` variable), `QUARKUS_HTTP_PORT`, and `-Dquarkus.flyway.placeholders.demoAccess=true`. No change to `application.properties`; default dev values are never used so the run cannot hit a real database by accident (the config refuses to start without `E2E_DB_HOST`, and refuses any host other than `127.0.0.1`, `localhost` or a name given in `E2E_ALLOWED_DB_HOSTS`).
4. **Isolation by unique data, not by cleanup.** Each test creates its own region/store with a code built from `E2E_RUN_ID` and the test index (`E2E-<runid>-<n>`), reads only its own data, never assumes empty tables. The database is fresh per CI run (service container) and per local run (`docker run --rm`).
5. **Setup through the API where the flow under test starts later.** Flow 2 creates its store by `POST /api/stores` with the admin token (helper `api.ts`), flow 4 does the same, so a failure in store creation is reported by flow 1 only. Assertions on the result of the flow always read back through the real API as well, not only through the DOM.
6. **Serial inside a flow, parallel across flows.** `fullyParallel: false`, `workers: 2` in CI (one PostgreSQL, one backend). Reason: the backend has per-client rate limits only on mobile routes; the admin routes are not limited, but a single JVM on a small runner is the bottleneck.
7. **OpenSearch flow is a separate project.** Project `e2e-catalog` (flow 3) needs OpenSearch; projects `e2e` (flows 1, 2, 4) do not and run with `indooro.opensearch.startup-prepare.enabled=false`. CI provides OpenSearch (as `ci.yaml` `backend-test` does), a local run without it uses `--project=e2e` explicitly. No test skips itself silently.
8. **Workflow separate from `ci.yaml`.** New `admin-e2e.yaml`, triggers like `ci.yaml` path filter for `admin-ui/**` and `backend/**`, pull requests to `main` and `eng/integration`, push to `main`. The backend jar is built with `mvn -B package -DskipTests` in this job because the backend tests already run in `ci.yaml` `backend-test`; the e2e job states this in a comment. Open question 2.

## Data shapes

- `E2eEnv` (`support/env.ts`): `{ backendUrl, idpUrl, runId }` read from `E2E_BACKEND_PORT` (default 8089), `E2E_IDP_PORT` (default 4191), `E2E_RUN_ID` (default `Date.now().toString(36)`).
- Token (RS256, `kid` `e2e-1`): `iss` `${idpUrl}/realms/indooro`, `sub`, `preferred_username`, `email`, `azp` `indooro-admin-web`, `iat`, `exp` (+300 s), `realm_access.roles: [role]`, `groups: [role]`.
- Mock provider endpoints: `GET /realms/indooro/.well-known/openid-configuration` (issuer, jwks_uri, authorization_endpoint, token_endpoint, response types, signing alg), `GET /realms/indooro/protocol/openid-connect/certs`, `POST /e2e/token?user=admin|region|store` (returns `{ accessToken }`; listens on 127.0.0.1 only; exists only in `tests/e2e/support`).
- Demo identities: `admin` = `1111...` role `admin`; `region` = `2222...` role `region-manager`; `store` = `3333...` role `store-manager` (values taken from `keycloak/realm/indooro-realm.json` and the seed migrations at implementation time, task 0.2).

## Flows (acceptance, all through the UI unless noted)

1. Store setup: admin opens `/admin/next/stores/new/`, fills the form (as `store-create.spec.ts`), submits; the detail page shows the new store and the "Einrichtung" checklist with the first step done and later steps open; `GET /api/stores/{id}` returns the stored values. Store manager token: `/admin/next/stores/new/` shows "Zugriff verweigert" and `POST /api/stores` answers 403.
2. Layout edit: store created by API; admin opens `/admin/next/editor/?storeId=...`, changes the layout (add or move one element, using the same controls as `editor.spec.ts`), "Entwurf speichern", "Veröffentlichen"; `GET /api/stores/{id}/layout/versions` lists a published version with the change; after reload the editor shows the change; anonymous `GET /api/mobile/stores/{id}/layout/current` returns it.
3. Catalogue import: store created by API; admin opens `/admin/next/products/`, selects the store, uploads a 3-row CSV in the existing format (`catalogCsv.ts` header), runs "Produkte importieren"; the result region reports 3 imported; `GET /api/admin/products?storeId=...` lists the 3 products.
4. Release: store created by API (new stores start unreleased); admin opens the store detail, "Für Kunden freigeben" (confirm dialog accepted); anonymous `GET /api/mobile/stores` contains the store; "Freigabe zurücknehmen" removes it; with the store-manager token the release button is absent and `PATCH .../release` answers 403.

## Error cases

- Backend not started or wrong port: `webServer` timeout 180 s with the log tail in the failure message. Mock provider not reachable by the backend: the backend fails at start, same message path.
- Token expired in a long test: tokens are minted per context with 300 s lifetime; a test above 60 s is a bug (Playwright timeout 60 s).
- Seeded demo access disabled (placeholder not set): `GET /api/admin/me` answers 403; the global check in `global-setup.ts` fails with the sentence "demoAccess placeholder not active".

## Risks

- Bearer on HTML navigation may behave differently from a cookie session (decision 2); decided by a run, task 0.4. If neither works, the change stops with an open question instead of weakening auth in product code.
- Flaky timing in the editor canvas: use the same locators as existing specs, wait on API responses (`page.waitForResponse`), no fixed sleeps.
- Runner time: backend start about 20 s, suite target under 8 minutes; the job has `timeout-minutes: 20`.
- A mock provider can hide Keycloak-only behaviour (mapper config, token size, split tokens). Documented; `test:live` stays the Keycloak check.

## Migration

None. Nothing is deployed, no database outside the throwaway one is touched.

## Open questions for the team

1. Should the e2e job be a required status check for pull requests (it needs PostgreSQL and OpenSearch containers, about 8 minutes)?
2. Is building the backend jar with `-DskipTests` inside the e2e job acceptable, or should it download the jar artefact of `backend-test` (needs a change to `ci.yaml`, lane `ci`)?
3. Should the `test:live*` Keycloak scripts be folded into the Playwright runner later (separate change), or stay manual?
