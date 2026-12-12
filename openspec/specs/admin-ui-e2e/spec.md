# admin-ui-e2e Specification

## Purpose
Defines the browser end-to-end suite of the React admin (`admin-ui/tests/e2e/`) that runs the packaged `/admin/next/` bundle against the real Quarkus backend, PostgreSQL and OpenSearch with a mock OpenID provider, and its CI workflow `.github/workflows/admin-e2e.yaml`. The mocked browser suite in `admin-ui/tests/browser/` is separate.
## Requirements
### Requirement: End-to-end suite against the real backend

The repository SHALL contain an automated browser suite for the admin UI under `admin-ui/tests/e2e/` that runs the packaged `/admin/next/` bundle served by the unmodified Quarkus backend with a real PostgreSQL database. The suite MUST NOT use `page.route` or any other mock for `/api/` requests of the application under test. Its npm entry point SHALL be `npm run test:e2e` in `admin-ui/`.

#### Scenario: A UI-to-API contract break is detected
- GIVEN the backend returns a store without the field the store detail page reads
- WHEN `npm run test:e2e` runs the store setup flow
- THEN the flow fails with an assertion on the page or on the API read-back, not with a timeout of an unrelated step

#### Scenario: Mocked suites are unchanged
- GIVEN the e2e suite is added
- WHEN `npm run test:browser` runs
- THEN it runs the same specs in `admin-ui/tests/browser/` as before and executes no spec from `admin-ui/tests/e2e/`

### Requirement: Identity in the end-to-end environment

The suite SHALL authenticate with access tokens signed by a mock OpenID provider that is part of the test support code, issued only for the three seeded demo identities (`admin`, `region-manager`, `store-manager`). The backend MUST validate these tokens through its normal OIDC configuration and role checks; no production or `application.properties` setting SHALL be weakened for the suite, and the mock provider SHALL listen on `127.0.0.1` only and keep its signing key in memory.

#### Scenario: Role check is real
- GIVEN a token for the `store-manager` identity
- WHEN the test calls `POST /api/stores` with it
- THEN the backend answers 403

#### Scenario: Missing demo access is reported
- GIVEN the backend was started without `quarkus.flyway.placeholders.demoAccess=true`
- WHEN the global setup calls `GET /api/admin/me` with an admin token
- THEN the run stops before any spec with the message "demoAccess placeholder not active"

### Requirement: Required admin flows

The suite SHALL cover at least these flows, each asserting both the visible UI result and the stored result read back through the API: store setup with the setup checklist and role restriction; layout edit with draft save, publish and reload; catalogue CSV import into a store; store release and withdrawal including the anonymous mobile store list and the store-manager restriction.

#### Scenario: Release reaches customers
- GIVEN an unreleased active store and an admin session
- WHEN the admin releases the store in the UI
- THEN an anonymous `GET /api/mobile/stores` lists the store, and after withdrawal it does not

#### Scenario: Layout publish survives reload
- GIVEN a store with a layout and an admin session in the editor
- WHEN the admin changes the layout, saves the draft, publishes and reloads the page
- THEN the editor shows the change and `GET /api/stores/{storeId}/layout/versions` lists a published version containing it

#### Scenario: Catalogue import
- GIVEN a store and a CSV with 3 valid product rows
- WHEN the admin uploads it, reviews the preview ("Mit Markt abgleichen") and applies it ("Änderungen anwenden")
- THEN the result reports 3 new products and `GET /api/admin/products?storeId=...` lists 3 products for the store

### Requirement: Isolation and honesty of the suite

Every test SHALL create its own data with a run-unique code and MUST NOT depend on tables being empty or on another test's data. The suite SHALL refuse to start against a database host that is not `127.0.0.1`, `localhost` or explicitly allowed by `E2E_ALLOWED_DB_HOSTS`. A test MUST NOT skip itself silently; flows that need OpenSearch SHALL be in a separate Playwright project that CI runs with the service present.

#### Scenario: Foreign database is refused
- GIVEN `E2E_DB_HOST` names a host that is not allowed
- WHEN `npm run test:e2e` starts
- THEN it exits non-zero before starting the backend and names the host and the allow variable

#### Scenario: Two runs on one database
- GIVEN two runs with different `E2E_RUN_ID` use the same database
- WHEN both finish
- THEN both pass

### Requirement: Continuous integration of the suite

A workflow `.github/workflows/admin-e2e.yaml` SHALL run the suite on pull requests that change `admin-ui/**` or `backend/**`, with PostgreSQL and OpenSearch service containers, without secrets and without `continue-on-error`. On failure it MUST upload the Playwright report and traces.

#### Scenario: Failure leaves evidence
- GIVEN a flow fails in the workflow
- WHEN the job ends
- THEN the artefact `admin-e2e-report` contains the HTML report and the trace of the failed test

