# deployment-operations Specification

## Purpose
Defines local development and LeoCloud deployment operations for Indooro, including runtime components, namespace/host, Kubernetes manifests, backend image rollout, externalized secrets, and verification expectations.
## Requirements
### Requirement: Local development stack is reproducible
The project SHALL provide a reproducible local development path for Quarkus, PostgreSQL, OpenSearch, OpenSearch Dashboards, and Keycloak. The path is `scripts/dev/stack.sh` (compose project `indooro-dev`, `docker-compose.yml` plus `docker-compose.dev.yml`), defined by `local-dev-stack`; PostgreSQL exists only in the dev override, so `docker-compose.yml` alone starts no database.

#### Scenario: Developer starts local services
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a developer follows the documented local setup
- **THEN** the required backing services are available with the configured hostnames, ports, indexes, realm, and credentials needed by the backend

#### Scenario: Developer runs Quarkus locally
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** the backend runs locally without deployment overrides
- **THEN** it uses local defaults for datasource, OpenSearch, and OIDC where documented

### Requirement: LeoCloud deployment target is explicit
The project SHALL document LeoCloud as the current deployment target with namespace `student-it220209` and public host `it220209.cloud.htl-leonding.ac.at`.

#### Scenario: Operator deploys to LeoCloud
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** an operator applies Kubernetes manifests for Indooro
- **THEN** they use the documented namespace and host unless a future deployment change updates them

#### Scenario: Public URL is tested
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a deployed route is verified
- **THEN** the verification uses the public host `https://it220209.cloud.htl-leonding.ac.at` where applicable

### Requirement: Kubernetes manifests define runtime components
The deployment SHALL define Kubernetes resources for PostgreSQL, OpenSearch, OpenSearch Dashboards, Keycloak, and the Indooro backend where those services are part of the LeoCloud runtime.

> **Status 2026-12-12 — PARTLY MET:** the manifests exist for all five components, but the live Keycloak does not come from `k8s/keycloak.yaml` (live: Keycloak 24.0.5, `start-dev`, file database without volume, according to `docs/engineering/ABSCHLUSS.md`; manifest: 26.0.8, `start`, PostgreSQL). Whether the live ConfigMap `indooro-keycloak-realm` equals `k8s/keycloak-realm-prod.json` and whether `k8s/network-policy.yaml` was applied are UNVERIFIED (no cluster access in this review). Tracked: none.

#### Scenario: Cluster resources are inspected
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** an operator checks the Indooro namespace
- **THEN** the expected deployments, services, routes/ingress resources, config maps, and secrets can be traced back to files under `k8s/`

#### Scenario: Component fails readiness
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a runtime component fails readiness or startup checks
- **THEN** the operator can inspect the corresponding Kubernetes deployment, pod logs, and service configuration

### Requirement: Backend image rollout is traceable
The project SHALL deploy backend changes through a traceable container image and Kubernetes rollout process.

The rollout is manual: CI (`build-and-push` in `.github/workflows/ci.yaml`) pushes `ghcr.io/<repo>-backend-v2:<sha7>` and `:latest`, and an operator runs `kubectl set image` with the SHA tag; there is no automatic deployment and no branch protection on `main`.

#### Scenario: Backend image is updated
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a backend runtime change is built and pushed
- **THEN** the image tag or digest and the rollout command are documented or visible in the deployment workflow

#### Scenario: Rollout is restarted
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** the backend deployment is restarted after a new image push
- **THEN** the operator can verify the new pod is running and serving expected endpoints

### Requirement: Secrets and environment overrides are externalized
The deployment SHALL externalize database, OpenSearch, Keycloak, OIDC client, and other sensitive runtime settings through Kubernetes secrets, config maps, or environment variables rather than hardcoding production secrets in source code.

#### Scenario: Backend starts in LeoCloud
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** the backend pod starts in LeoCloud
- **THEN** it receives datasource, OpenSearch, and OIDC settings from deployment configuration

#### Scenario: Secret changes
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a secret such as the OIDC client secret changes
- **THEN** the backend can be redeployed or restarted with the new secret without changing Java source code

### Requirement: Deployment verification covers public and protected behavior
Every deployment-affecting change SHALL verify representative public routes, protected admin routes, authentication behavior, and key backing-service connectivity.

#### Scenario: Public mobile route is tested
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** deployment verification runs
- **THEN** at least one public mobile route is checked without Admin Platform login

#### Scenario: Protected admin route is tested
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** deployment verification runs
- **THEN** at least one protected admin route or page is checked for login/authorization behavior

### Requirement: Operational commands are concrete
Deployment documentation SHALL provide concrete commands or command patterns for applying manifests, restarting deployments, checking rollout status, reading logs, and testing URLs.

#### Scenario: Operator follows docs
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** an operator follows the deployment documentation
- **THEN** they can run the commands without needing to infer namespace, deployment names, or public host from unrelated files

#### Scenario: Verification fails
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a verification command fails
- **THEN** the documented operational workflow gives the operator enough context to inspect pods, logs, and service configuration

### Requirement: Runtime documentation separates local and cloud behavior
The project SHALL clearly distinguish local development URLs and credentials from LeoCloud URLs, Kubernetes secrets, and production-like deployment settings.

> **Status 2026-12-12 — PARTLY MET:** `docs/guides/LOCAL_STACK.md` and `docs/pilot-readiness/operations/` are current, but `DEPLOYMENT.md` is dated 2026-04-08, names `a47c5e6` as the live image (live and `k8s/backend.yaml`: `340d234`, see `docs/pilot-readiness/operations/RELEASES.md`), presents Keycloak 26.0.8 as the running version, does not mention `scripts/dev/stack.sh`, and still starts local Keycloak from the base compose file only. Tracked: none.

#### Scenario: Local Keycloak URL is used
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** a developer runs the backend locally
- **THEN** local OIDC configuration points to the local Keycloak realm, not the LeoCloud public realm

#### Scenario: LeoCloud Keycloak URL is used
- **GIVEN** the documented local or LeoCloud deployment context is being operated
- **WHEN** the backend runs in LeoCloud
- **THEN** OIDC configuration points to the LeoCloud Keycloak realm under the public host and `/keycloak` path

### Requirement: Hosted web surfaces are explicit
The LeoCloud deployment SHALL serve the landing page, Admin Platform, layout editor, server-log page, and customer web page through the backend public host. The admin pages are the React application of `admin-ui/` under `/admin/next/`; the legacy paths (`/admin/`, `/admin/editor/` and so on) redirect there in the browser through `META-INF/resources/admin/route-cutover.js`, and `?legacy=1` shows the old static page.

#### Scenario: Public host is used
- **GIVEN** the LeoCloud ingress routes to the backend
- **WHEN** a user opens the documented hosted paths
- **THEN** `/`, `/admin/`, `/admin/editor/`, `/admin/server-logs/`, and `/customer/` resolve according to their auth boundaries

#### Scenario: Admin page is requested
- **GIVEN** Keycloak auth is active
- **WHEN** an anonymous user opens an admin hosted path
- **THEN** the request follows the Admin Platform login boundary

### Requirement: Mobile app API base URL is environment-specific
The iOS app SHALL use the LeoCloud API base URL for deployed/demo backend access and local `localhost` API base URLs only for local development.

#### Scenario: App targets LeoCloud
- **GIVEN** the app is configured for the deployed backend
- **WHEN** it calls Indooro APIs
- **THEN** its base URL points to `https://it220209.cloud.htl-leonding.ac.at/api`

#### Scenario: App targets local development
- **GIVEN** a developer runs the backend locally
- **WHEN** the app is configured for local testing
- **THEN** it uses the local backend URL intentionally rather than accidentally shipping it as the demo target

### Requirement: Java 24 build flag is documented
The project SHALL keep the Byte Buddy experimental flag in `backend/indooro_server/.mvn/jvm.config` and in the surefire and failsafe configuration of `pom.xml` so that local builds on JDK 24 work, and SHALL NOT require it for the CI and container baseline of JDK 21.

#### Scenario: Developer builds with Java 24
- **GIVEN** a developer uses Java 24 with the current Quarkus stack (the supported baseline is JDK 21 in CI and in `src/main/docker/Dockerfile`; `maven.compiler.release` is 17)
- **WHEN** they run Maven package or tests
- **THEN** the build path includes `-Dnet.bytebuddy.experimental=true` through `.mvn/jvm.config` or explicit command flags

#### Scenario: CI/runtime Java changes
- **GIVEN** a future change updates Java or Quarkus versions
- **WHEN** the flag is no longer needed or changes behavior
- **THEN** the change updates deployment/build documentation and OpenSpec context

### Requirement: Product data import is part of deployment verification
Deployment verification SHALL distinguish backend health from catalog readiness by checking whether product data has been imported when product search is part of the demo.

#### Scenario: Backend is healthy but catalog is empty
- **GIVEN** the backend health check succeeds
- **WHEN** no product bulk import has populated OpenSearch
- **THEN** the deployment is not considered catalog-demo-ready

#### Scenario: Demo catalog is imported
- **GIVEN** a demo product JSON file is available
- **WHEN** the operator posts it to `/api/products/bulk`
- **THEN** product list/search verification can confirm usable catalog data

### Requirement: Deployment leftovers are tracked as open points
The project SHALL keep known deployment inconsistencies visible until fixed, including old image names, obsolete volume manifests, and `latest` image rollout behavior.

#### Scenario: Backend image is rebuilt with `latest`
- **GIVEN** the backend image is pushed using the `latest` tag
- **WHEN** the cluster does not pull a new pod automatically
- **THEN** the operator uses a documented rollout restart or future digest/tag strategy

#### Scenario: Old manifest is reviewed
- **GIVEN** a manifest such as an obsolete volume claim appears unused
- **WHEN** a cleanup change is proposed
- **THEN** it verifies current cluster/resource usage before removal

### Requirement: Backend coverage reports can be generated during verification
The project SHALL allow backend Java coverage reports to be generated as part of local or CI verification without changing deployed runtime behavior.

#### Scenario: Local verification includes coverage
- **WHEN** a developer runs the documented backend coverage command locally
- **THEN** the command verifies backend Java tests and produces coverage artifacts without requiring a LeoCloud deployment

#### Scenario: CI verification includes coverage artifacts
- **WHEN** a future CI workflow runs backend Java tests with coverage enabled
- **THEN** CI can publish or retain the generated JaCoCo HTML or XML artifacts without changing Kubernetes manifests, runtime images, public routes, Keycloak configuration, or database schema

#### Scenario: Coverage generation is not a deployment gate initially
- **WHEN** the first backend coverage reporting change is implemented
- **THEN** CI or local verification does not fail solely because coverage percentages are below a threshold

### Requirement: Admin frontend deployment remains traceable
The redesigned Admin Platform and layout editor SHALL be built and deployed through a traceable process that serves the resulting assets from the existing backend public host and keeps `/admin/`, `/admin/editor/`, and `/admin/server-logs/` under the configured authentication boundary.

#### Scenario: Redesigned admin assets are deployed
- **WHEN** the backend image or static asset bundle containing the redesigned Admin Platform is deployed
- **THEN** `/admin/`, `/admin/regions/`, `/admin/stores/`, `/admin/stores/detail/`, `/admin/beacons/`, `/admin/products/`, `/admin/recipes/`, `/admin/editor/`, and `/admin/server-logs/` resolve through the backend host according to the existing protected route policy

#### Scenario: Frontend build dependency is introduced
- **WHEN** the implementation introduces a frontend build tool or package dependency
- **THEN** the repository documents local build commands, CI/build integration, asset output location, and rollback behavior for the Quarkus-served Admin Platform

### Requirement: Admin redesign verification covers UX-critical routes
Deployment verification SHALL include representative checks for redesigned admin shell rendering, protected-route behavior, role-aware navigation, core list pages, store detail, layout editor canvas, save/publish affordances, and public mobile/customer route preservation.

#### Scenario: Protected admin route is verified
- **WHEN** deployment verification runs after the redesign
- **THEN** at least one protected Admin Platform route confirms login/authorization behavior and at least one authenticated smoke path verifies page rendering

#### Scenario: Public route is verified
- **WHEN** deployment verification runs after the redesign
- **THEN** representative public mobile/customer routes remain accessible without Admin Platform login

### Requirement: Release smoke check fails on empty stores
When `scripts/ops/smoke_check.sh` runs with an explicit store code, it SHALL require that `GET /api/products?size=5&storeCode=<code>` and `GET /api/products/search?q=<query>&storeCode=<code>` each answer HTTP 200 with a JSON list of at least one item, and SHALL count an empty list, a non-JSON body or any other status as a failure that makes the script exit non-zero. Without a store code the script SHALL check every store of `GET /api/mobile/stores`, print the item count per store, and fail only when no store has at least one product; the search is then run against the first store that has products and must answer 200. The script SHALL remain read-only (GET only) and SHALL NOT send credentials.

#### Scenario: Store with an empty index
- **GIVEN** the store product list answers 200 with `[]`
- **WHEN** the smoke check runs
- **THEN** it prints `FAIL` for "Produkte je Markt" with the item count and exits with code 1

#### Scenario: First listed store is empty, another has products
- **GIVEN** no store code is given and the first store of the list has no products while another store has
- **WHEN** the smoke check runs
- **THEN** it prints the per-store counts as `INFO`, an `OK` line naming the store with products, and exits with code 0

#### Scenario: No store has products
- **GIVEN** no store code is given and every listed store returns `[]`
- **WHEN** the smoke check runs
- **THEN** it exits with code 1

#### Scenario: Store with products
- **GIVEN** both store endpoints answer 200 with at least one item
- **WHEN** the smoke check runs
- **THEN** both checks print `OK` with the item count

### Requirement: CI verifies the API contract before publishing images
The CI pipeline SHALL run a `contract` job on every pull request and on pushes to `main` that lints `openspec/specs/shared-api/openapi.yaml`, exports the generated OpenAPI document from the backend, checks parity and breaking changes, verifies that generated Swift and TypeScript files are up to date, and runs `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`. The image publishing job SHALL depend on the `contract` job and on the backend test job.

#### Scenario: A pull request breaks the contract
- **GIVEN** a pull request that removes a response field used by the iOS client
- **WHEN** CI runs
- **THEN** the `contract` job fails and no image is published

#### Scenario: A pull request only changes documentation
- **GIVEN** a pull request that edits `docs/`
- **WHEN** CI runs
- **THEN** the `contract` job still validates OpenSpec and passes

### Requirement: Search cluster is reachable only inside the namespace
OpenSearch and OpenSearch Dashboards SHALL be exposed only through `ClusterIP` services, a namespace `NetworkPolicy` SHALL allow OpenSearch ingress only from the backend pods, and Dashboards SHALL be scaled to zero unless an operator starts it temporarily.

#### Scenario: OpenSearch is probed from outside the namespace
- **GIVEN** the production deployment
- **WHEN** a client outside the namespace connects to any node port or service address of OpenSearch
- **THEN** the connection is refused or times out

#### Scenario: The backend queries OpenSearch
- **GIVEN** the NetworkPolicy is applied
- **WHEN** the backend searches products
- **THEN** the search succeeds

### Requirement: Backend workload is hardened
The backend deployment SHALL run a JRE-based image as a non-root user with a read-only root filesystem and a writable `/tmp` volume, SHALL reference an immutable image tag produced by CI, SHALL use HTTP liveness and readiness probes on `/q/health/live` and `/q/health/ready`, and SHALL read database credentials from the secret `indooro-postgres-secret`. The backend service SHALL be of type `ClusterIP`.

#### Scenario: The manifest is inspected
- **GIVEN** `k8s/backend.yaml`
- **WHEN** a reviewer checks the pod spec
- **THEN** it contains `runAsNonRoot: true`, `readOnlyRootFilesystem: true`, an image tag other than `latest`, both HTTP probes, and no plain-text database password

#### Scenario: The database is unreachable
- **GIVEN** PostgreSQL is down
- **WHEN** Kubernetes evaluates the readiness probe
- **THEN** the backend pod is marked not ready and receives no traffic

### Requirement: Production has no insecure authentication defaults
The `prod` profile SHALL require the OIDC client secret from the environment (`QUARKUS_OIDC_CREDENTIALS_SECRET` or `OIDC_CLIENT_SECRET`) without a default value, SHALL restrict CORS origins to an explicit list (default `https://it220209.cloud.htl-leonding.ac.at`, `https://www.indooro.at`, `https://indooro.at`, overridable through `CORS_ORIGINS`), and SHALL deny JAX-RS endpoints without an explicit security annotation.

#### Scenario: Secret is missing
- **GIVEN** the backend container starts with the `prod` profile and neither `QUARKUS_OIDC_CREDENTIALS_SECRET` nor `OIDC_CLIENT_SECRET`
- **WHEN** Quarkus boots
- **THEN** start-up fails with a configuration error instead of using a development secret

#### Scenario: Cross-origin request from another site
- **GIVEN** the backend runs with the `prod` profile
- **WHEN** a browser on `https://example.org` sends a preflight request to `/api/stores`
- **THEN** the response does not allow that origin

#### Scenario: Endpoint without annotation
- **GIVEN** a new JAX-RS method without `@PermitAll`, `@Authenticated`, or `@RolesAllowed`
- **WHEN** it is called in `prod`
- **THEN** the backend denies the request

### Requirement: Rebuilt admin assets deploy through Quarkus
The replacement frontend SHALL build reproducibly into static assets served by the existing Quarkus application under authenticated `/admin/*` routes. Direct links, refreshes, cache behavior, and logout SHALL work in both local and packaged runtime.

#### Scenario: Protected direct link is refreshed
- **WHEN** an authenticated staff user refreshes `/admin/stores/detail/?storeId=<id>` after that route is migrated
- **THEN** Quarkus serves the replacement entry, the page restores store context, and the backend applies the user's scope

#### Scenario: Anonymous user requests a migrated route
- **WHEN** an anonymous browser requests a migrated `/admin/*` URL
- **THEN** the existing OIDC login flow applies before protected assets or data are shown

### Requirement: Admin route cutover is reversible
Each route migration SHALL have a recorded parity check, package verification, and a documented way to restore the prior static route without database rollback or loss of previously saved data.

#### Scenario: New route fails release checks
- **WHEN** a migrated route fails its smoke, role/scope, accessibility, or compatibility check before deployment
- **THEN** the build remains on the previous route implementation and the failure is tracked for correction

### Requirement: Database backup and restore are scripted and rehearsed
The operations tooling SHALL provide cross-platform scripts that create a PostgreSQL custom-format dump of the LeoCloud database and an NDJSON export of all products, store them outside the repository, and restore a dump into a local PostgreSQL. A restore SHALL be rehearsed at least once before the first in-store pilot session, and a fresh backup SHALL be taken on the day of each pilot session and before every rollout. Backups SHALL NOT be committed to git.

> **Status 2026-12-12 — PARTLY MET:** the scripts exist (`scripts/ops/backup_postgres.py`, `export_products.py`, `restore_postgres.py`, flow in `docs/pilot-readiness/operations/BACKUP_RESTORE.md`) and are run by hand. No CronJob, workflow or other schedule creates backups; the dumps stay in the git-ignored `backups/` folder of one machine plus a manual copy (`docs/engineering/ABSCHLUSS.md`). A completed restore rehearsal is not recorded in `RELEASES.md` (UNVERIFIED whether one was done). Tracked: none.

#### Scenario: Rehearsed restore
- **GIVEN** a dump taken from LeoCloud
- **WHEN** it is restored into a local PostgreSQL and the backend runs against it
- **THEN** the pilot store, its active layout and its beacons are present

### Requirement: Search cluster is not exposed outside the namespace
OpenSearch and OpenSearch Dashboards services SHALL use service type `ClusterIP` in the LeoCloud manifests, and no manifest, compose file or deployment document SHALL contain a literal password or client secret; they SHALL reference Kubernetes secrets or environment files that are not committed.

#### Scenario: Manifest review
- **WHEN** `k8s/`, `docker-compose.yml` and `DEPLOYMENT.md` are searched for password and secret values
- **THEN** only secret references and placeholder names are found, and `k8s/opensearch.yaml` contains no `NodePort`

### Requirement: Pilot releases use immutable images and a rollback path
Every backend rollout for the pilot SHALL deploy an image tagged with the Git commit SHA built by CI after the backend tests passed, SHALL be preceded by a backup, SHALL be recorded in `docs/pilot-readiness/operations/RELEASES.md` with date, commit, image tag, manifests applied and smoke-check result, and SHALL have a documented rollback to the previous image tag.

#### Scenario: Rollout with failing smoke check
- **GIVEN** a new image tag was rolled out
- **WHEN** the smoke check fails
- **THEN** the previous image tag is restored with the documented rollback command and both events are recorded

### Requirement: Mobile pilot endpoints have a smoke check
The operations tooling SHALL provide a cross-platform smoke check that, for a given base URL and store id, verifies HTTP 200 and non-empty content for `GET /api/mobile/stores`, `GET /api/mobile/stores/{storeId}/layout/current` and `GET /api/products/search?q=<sample>`, reports the number of shelves, beacons and products, and exits non-zero on any failure.

#### Scenario: Smoke check before a session
- **WHEN** the smoke check runs against LeoCloud for the pilot store
- **THEN** it prints status, shelf count, beacon count and product count and exits with code 0

