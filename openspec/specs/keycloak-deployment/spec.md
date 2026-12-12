# keycloak-deployment Specification

## Purpose
Defines the Keycloak realm/client, modern container import behavior, Quarkus OIDC configuration, local development setup, LeoCloud URL strategy, and authentication verification expectations for Indooro.
## Requirements
### Requirement: Local Keycloak dev setup is reproducible
The system SHALL provide a local Keycloak dev/demo setup with an `indooro` realm, an `indooro-admin-web` OIDC client, the five realm roles `admin`, `region-manager`, `store-manager`, `store-editor` and `store-viewer`, and demo users for `admin`, `region-manager` and `store-manager` suitable for local role/scope verification (the realm file `keycloak/realm/indooro-realm.json` has no demo user for `store-editor` or `store-viewer`).

#### Scenario: Developer starts local Keycloak
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** a developer starts the documented local Keycloak setup
- **THEN** Keycloak imports the Indooro realm and exposes it without using legacy `/auth/realms/...` URLs

#### Scenario: Demo user logs in locally
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** a demo admin user logs in through local Keycloak
- **THEN** Quarkus accepts the authorization code flow for the `indooro-admin-web` client

#### Scenario: Role-specific demo user logs in locally
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** a local demo user with `region-manager` or `store-manager` logs in
- **THEN** the backend can evaluate the user's Keycloak role together with the seeded Indooro access assignment

### Requirement: Realm import uses modern Keycloak container behavior
The system SHALL use a modern Keycloak container image and startup import from `/opt/keycloak/data/import` with the Keycloak `--import-realm` behavior.

#### Scenario: Realm JSON mounted for startup
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** the Keycloak container starts with the realm JSON mounted in the import directory
- **THEN** the container imports regular `.json` realm files from that directory at startup

#### Scenario: Classroom example uses old image
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** a reference example uses `jboss/keycloak:15.0.2` or legacy `/auth/realms/...` URLs
- **THEN** the Indooro implementation treats it as conceptual guidance only and uses modern Keycloak server behavior

### Requirement: Quarkus OIDC configuration is deployable
The system SHALL configure OIDC through environment-overridable properties for auth server URL, client id, client secret, application URL behavior, logout path, token/session behavior, and public/protected path policies.

#### Scenario: LeoCloud sets OIDC environment
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** the backend runs in LeoCloud with OIDC environment variables set
- **THEN** Quarkus uses the LeoCloud Keycloak endpoint and client secret without code changes

#### Scenario: Local developer uses defaults
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** the backend runs locally with no deployment overrides
- **THEN** Quarkus uses the documented local Keycloak realm and client defaults

#### Scenario: Public routes are configured
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** OIDC path permissions are evaluated
- **THEN** public mobile/customer routes remain anonymous while protected admin routes require authentication

### Requirement: Deployment documentation describes auth setup
The system SHALL document the Keycloak realm/client settings, redirect URIs, logout URIs, secrets, Kubernetes resources, and verification steps needed for LeoCloud.

#### Scenario: Operator follows deployment docs
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** an operator follows the updated deployment instructions
- **THEN** they can configure Keycloak and backend OIDC settings consistently for the Admin Platform

#### Scenario: Keycloak is hosted behind relative path
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** Keycloak is deployed under `/keycloak` on the LeoCloud public host
- **THEN** the realm and redirect URLs use that path consistently and do not produce malformed duplicate schemes such as `https://https://...`

### Requirement: Verification covers protected and public paths
The system SHALL include verification steps that demonstrate login, logout, role-based access, scope filtering, unauthorized failures, and unchanged public route accessibility.

> **Status 2026-12-12 — PARTLY MET:** no automated test and no CI job runs the backend against a real Keycloak. Backend tests use `@TestSecurity` with OIDC disabled and the admin route policy set to `permit` in the test profile, so the route permissions in `application.properties` are not exercised end to end; the admin E2E workflow starts only PostgreSQL and OpenSearch. Login, logout and role verification are manual. Tracked: none.

#### Scenario: Verification checks admin protection
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** verification is run before archive
- **THEN** it includes evidence that protected admin pages and APIs require login and roles

#### Scenario: Verification checks public routes
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** verification is run before archive
- **THEN** it includes evidence that selected mobile/customer routes remain public

#### Scenario: Verification checks logout
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** verification is run after auth changes
- **THEN** it includes a logout/re-login check that confirms the Admin UI does not reuse stale user state

### Requirement: LeoCloud Keycloak URL is canonical
The system SHALL use `https://it220209.cloud.htl-leonding.ac.at/keycloak/realms/indooro` as the LeoCloud auth-server URL unless a future deployment change explicitly updates the host or Keycloak relative path.

#### Scenario: Backend runs in LeoCloud
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** the backend reads OIDC auth-server URL configuration in LeoCloud
- **THEN** the URL points to the public host, `/keycloak`, and the `indooro` realm exactly once

#### Scenario: URL is assembled from variables
- **GIVEN** the documented Keycloak and Quarkus OIDC setup is in scope
- **WHEN** deployment variables are combined into an OIDC URL
- **THEN** the result must not contain duplicated schemes, duplicated hosts, or legacy `/auth` path segments

### Requirement: Production realm contains no preset credentials
The LeoCloud realm import SHALL NOT contain users, passwords, or client secrets. Demo users with fixed passwords SHALL exist only in the development realm `keycloak/realm/indooro-realm.json`. Indooro access assignments for the demo subjects `11111111-1111-1111-1111-111111111111`, `22222222-2222-2222-2222-222222222222`, and `33333333-3333-3333-3333-333333333333` SHALL be disabled outside the development and test profiles.

> **Status 2026-12-12 — PARTLY MET:** `k8s/keycloak-realm-prod.json` has no users and uses `${KC_ADMIN_WEB_CLIENT_SECRET}`, and the Flyway placeholder `demoAccess` defaults to `false` (V17 disables the three demo assignments). `docs/engineering/ABSCHLUSS.md` (open item 8) states that the three admin UI logins, the client secret and the Keycloak bootstrap admin of the live deployment are the old values from the Git history and were not rotated, so live demo logins may still work (live state UNVERIFIED here). Tracked: none.

#### Scenario: Demo login is attempted on LeoCloud
- **GIVEN** the production deployment
- **WHEN** someone tries to log in as `indooro-admin` with password `admin`
- **THEN** Keycloak rejects the login

#### Scenario: The production backend starts
- **GIVEN** the `prod` profile with Flyway placeholder `demoAccess=false`
- **WHEN** migrations run
- **THEN** the three demo access assignments have status `DISABLED`

### Requirement: Production Keycloak runs in production mode with persistent storage
The LeoCloud Keycloak SHALL run the latest supported 26.x release with `start` (not `start-dev`), SHALL store its data in PostgreSQL, SHALL read the bootstrap administrator from a secret that is not tracked in Git, and SHALL survive pod restarts without losing users, sessions, or realm settings.

> **Status 2026-12-12 — NOT MET:** the manifest `k8s/keycloak.yaml` meets the requirement (Keycloak 26.0.8, `start`, PostgreSQL, secret references), but according to `docs/engineering/ABSCHLUSS.md` (section 0) the live LeoCloud Keycloak is not that manifest: it runs 24.0.5 with `start-dev` and the built-in file database without a volume, and rebuilds users and realm from the ConfigMap `indooro-keycloak-realm` and the secret on every restart. This review could not check the cluster; the live facts are UNVERIFIED here. Tracked: none (`docs/engineering/ABSCHLUSS.md` lists the migration as open work).

#### Scenario: The Keycloak pod restarts
- **GIVEN** an admin user created after deployment
- **WHEN** the Keycloak pod is deleted and recreated
- **THEN** the admin user still exists and can log in

#### Scenario: The manifests are reviewed
- **GIVEN** `k8s/keycloak.yaml`
- **WHEN** it is searched for passwords and client secrets
- **THEN** it contains only secret references

### Requirement: Production client and realm resist credential attacks
The production realm SHALL enable brute-force detection, SHALL enforce a password policy of at least 12 characters that differs from the username, SHALL require SSL for external requests, and SHALL configure the client `indooro-admin-web` without the resource owner password grant and with redirect URIs and web origins restricted to the public host.

#### Scenario: A password grant is attempted
- **GIVEN** the production client
- **WHEN** a client posts `grant_type=password` to the token endpoint
- **THEN** Keycloak rejects the request

#### Scenario: Repeated wrong passwords are submitted
- **GIVEN** a production user
- **WHEN** ten wrong passwords are submitted in a row
- **THEN** the account is temporarily locked

### Requirement: Keycloak administration is not publicly routed
The LeoCloud ingress SHALL route only the realm and resource paths of Keycloak (`/keycloak/realms/` and `/keycloak/resources/`) and SHALL NOT route the administration console; operators SHALL reach the console through `kubectl port-forward`.

#### Scenario: The admin console is requested publicly
- **GIVEN** the public host
- **WHEN** a browser requests `/keycloak/admin/`
- **THEN** the request is not forwarded to Keycloak

#### Scenario: An operator administers the realm
- **GIVEN** cluster credentials for the namespace
- **WHEN** the operator runs `kubectl -n student-it220209 port-forward deployment/indooro-keycloak 8180:8080`
- **THEN** the console is reachable at `http://localhost:8180/keycloak/admin/`

