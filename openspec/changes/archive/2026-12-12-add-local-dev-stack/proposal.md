## Why

A new developer (or a Claude run) cannot start the local stack with one command. Checked state (2026-12-05):

- `docker-compose.yml` (root) starts only `keycloak` (26.2, `start-dev --import-realm`), `opensearch` (2.9.0) and `dashboards`. There is no PostgreSQL service and no backend, although the backend needs PostgreSQL (`quarkus.datasource.*` in `backend/indooro_server/src/main/resources/application.properties`, Flyway migrate-at-start). `.env.example` even documents `DB_PASSWORD` "fuer den lokalen PostgreSQL-Container", but no such container is defined.
- The missing piece is described only as prose and as commands that differ per document: `docs/admin-rebuild/LIVE_STACK.md` section "Start" runs `docker run ... postgres:17` on port 55433 plus `docker compose -p indooro-admin-rebuild up -d keycloak opensearch`; `scripts/ops/full_run/run_full_local.sh` starts throw-away `postgres:16` and `opensearch` containers on 55432/59200; `scripts/ops/restore-compose.yml` is a restore-test database only; `DEPLOYMENT.md` line 300 says `docker compose up keycloak`. Four recipes, three PostgreSQL versions and port sets (production uses `postgres:16-alpine`, `k8s/postgres.yaml`).
- `.env.example` asks the developer to replace seven `change-me-*` placeholders by hand, and `docker-compose.yml` refuses to start (`${VAR:?Siehe .env.example}`) until they are set. The two secrets `KC_ADMIN_WEB_CLIENT_SECRET` and `OIDC_CLIENT_SECRET` must be identical; nothing checks that.
- The existing demo data script `scripts/dev/seed_readiness_demo.py` (region `DEMO-REGION`, stores `DEMO-MITTE`/`DEMO-LEER`) defaults to ports 18180/18080/19200, which match none of the recipes above; it reads the Keycloak demo password and client secret from environment variables the developer has to map by hand.
- Already covered and not repeated: Keycloak realm import (`keycloak/realm/indooro-realm.json`, spec `keycloak-deployment`), the admin acceptance recipe (`LIVE_STACK.md`, kept as the long evidence log), the restore probe (`scripts/ops/restore_postgres.py`), the one-shot onboarding run (`scripts/ops/full_run/`, throw-away containers, stays as is), the mock mobile API (`scripts/dev/mock_mobile_api.py`, for iOS UI tests without any backend).

## What Changes

- New `docker-compose.dev.yml` (root), used as an override together with the unchanged `docker-compose.yml`: adds a `postgres` service (`postgres:16-alpine`, as `k8s/postgres.yaml`; bound to `127.0.0.1`, named volume, health check `pg_isready`, password from `${DB_PASSWORD}`) and health checks for `opensearch`. No service is removed or changed in `docker-compose.yml`.
- New `scripts/dev/stack.sh` (bash, no new dependency) with sub-commands: `init` (create `.env` from `.env.example` with random values, mode 600, never overwrite, never print values; sets the two client secrets equal), `up` (init if needed, start project `indooro-dev`, wait until PostgreSQL, Keycloak discovery document and OpenSearch answer, non-zero exit with a German message on timeout), `status`, `backend` (start `./mvnw quarkus:dev` with the values of `.env` exported), `seed` (run the existing `scripts/dev/seed_readiness_demo.py` with `INDOORO_*` pointing to the compose ports and the demo password/secret mapped from `.env` inside the process), `down` (stop, keep volumes) and `reset --yes` (remove the volumes of project `indooro-dev` only).
- New `scripts/dev/test_stack_files.py` (unittest, no Docker): checks that no compose file or script contains a literal password or secret (only `${VAR}` references), that the override binds every published port to `127.0.0.1`, that `.env` stays ignored and `.env.example` still only has placeholders, and that `stack.sh` passes `bash -n` and prints usage for an unknown command.
- New `docs/dev/LOCAL_STACK.md` (German, like the neighbouring operations docs): prerequisites, the three commands, ports and URLs, demo account names (no passwords), what the seed creates and what it does not, reset, troubleshooting (port in use, memory lock, Keycloak slow start), and the boundary to `full_run`, `LIVE_STACK.md` and the mock API. One pointer line is added at the top of the "Start" section of `docs/admin-rebuild/LIVE_STACK.md`.

## Capabilities

### New Capabilities

- `local-dev-stack`: one-command local stack (PostgreSQL, Keycloak, OpenSearch), secret-free configuration, seeding through the existing demo script, safe stop and reset.

### Modified Capabilities

- None. `keycloak-deployment` and `deployment-operations` describe the cluster; nothing in them is edited.

## Impact

- Files (all new unless noted): `docker-compose.dev.yml`, `scripts/dev/stack.sh`, `scripts/dev/test_stack_files.py`, `docs/dev/LOCAL_STACK.md`; one added line in `docs/admin-rebuild/LIVE_STACK.md`. No change to `docker-compose.yml`, `.env.example` (see design decision 2), `application.properties`, `k8s/**`, `DEPLOYMENT.md`, `.github/**`, `keycloak/**`.
- API, database, Flyway, contract, admin UI, iOS: none.
- Dependencies by EP id: none hard. Overlap and boundary: EP-72 `add-demo-store-seed` (idea, not yet specified) owns the content of a richer synthetic demo store; this change only wires `stack.sh seed` to the one existing script through the variable `STACK_SEED_SCRIPT`, so EP-72 can repoint it (soft). EP-56 `add-admin-ui-e2e-suite` starts its own stack in CI (build artefact, stub IdP) and is untouched; its manual local runs can use this stack (soft). EP-51 `add-backend-observability` forbids edits of `docker-compose.yml`, which this change respects through the override file; its local check (task 7.4) can use `stack.sh up` (soft).
- Shared files that can conflict: `docs/admin-rebuild/LIVE_STACK.md` (one inserted line). Nothing else is shared.
- Lane: `docs` (documentation plus its checker). The scripts live in `scripts/dev/`, which the `docs` lane definition in `backlog.yaml` now names (`scripts/dev/**`, added once with this change); only new files are added there, plus the root `docker-compose.dev.yml`. Cloud class 1: the file checks and `bash -n` run on Linux without Docker; the real `up`, `seed` and `reset` run is tagged `(Lokal: Docker)`.
- NOT in this change: any deployment, Kubernetes or LeoCloud change; starting the backend or the admin UI inside compose (no image is built); a CI job for the new test (lane `ci`, see design open question 2); real or production-like data; the richer demo store (EP-72); changing realm users or roles; Windows support beyond WSL; paid services or accounts.
