## Context

Verified on this branch:

- `docker-compose.yml`: services `keycloak` (image `quay.io/keycloak/keycloak:26.2`, ports `127.0.0.1:8180:8080`, realm import from `./keycloak/realm`), `opensearch` (`opensearchproject/opensearch:2.9.0`, `127.0.0.1:9200` and `9600`, security plugin disabled, volume `opensearch_data`), `dashboards` (`127.0.0.1:5601`). Required variables use `${NAME:?Siehe .env.example}`: `KC_BOOTSTRAP_ADMIN_PASSWORD`, `KC_ADMIN_WEB_CLIENT_SECRET`, `KC_DEMO_ADMIN_PASSWORD`, `KC_DEMO_REGION_PASSWORD`, `KC_DEMO_STORE_PASSWORD`. No PostgreSQL.
- `.env.example` lists those plus `DB_PASSWORD` and `OIDC_CLIENT_SECRET`; `.gitignore` ignores `.env` and `.env.*` except `.env.example`.
- Backend (`application.properties`): `quarkus.datasource.jdbc.url=jdbc:postgresql://${DB_HOST:localhost}:${DB_PORT:5432}/${DB_NAME:indooro}`, user `${DB_USERNAME:indooro}`, password `${DB_PASSWORD}` with `%dev` default `change-me-db-password`; OIDC `http://localhost:8180/realms/indooro`, client `indooro-admin-web`, secret `${OIDC_CLIENT_SECRET}` with `%dev` default `change-me-admin-web-client-secret`; OpenSearch `localhost:9200`; Flyway migrates at start; start-up prepares the indices (`indooro.opensearch.startup-prepare.enabled=true`). Dev mode: `cd backend/indooro_server && ./mvnw quarkus:dev` (HTTP 8080).
- `scripts/dev/seed_readiness_demo.py`: stdlib only, refuses non-local hosts (`LOCAL_HOSTS`), reads `INDOORO_KEYCLOAK_URL`, `INDOORO_BACKEND_URL`, `INDOORO_OPENSEARCH_URL`, `INDOORO_ADMIN_PASSWORD`, `INDOORO_CLIENT_SECRET`, otherwise resolves `${KC_...}` placeholders of the realm file from the environment and raises `SeedError` when they are missing. It is idempotent by design (docstring: region and stores reused by code, products upserted by id, active layout not saved twice) and prints no tokens.
- `scripts/ops/tests/` and `scripts/pilot-data/test_csv_to_ndjson.py` show the convention for Python tests next to scripts (unittest, run with `python3 -m unittest`).

## Goals / Non-Goals

Goals:
- `scripts/dev/stack.sh up` then `backend` then `seed` gives a working admin login and demo data on a clean machine with Docker, JDK 21 and Python 3.
- No secret in the repository: values are generated into the ignored `.env` on the developer's machine.
- Nothing destructive happens implicitly.
- The root `docker-compose.yml` is not edited.

Non-goals: see proposal "NOT in this change". Also not: production parity (Keycloak is 26.2 here, 26.0.8 in `k8s/keycloak.yaml`; aligning is a deployment topic), a Makefile, a devcontainer, TLS.

## Decisions

### 1. Override file, not an edit of `docker-compose.yml`

`docker compose -p indooro-dev -f docker-compose.yml -f docker-compose.dev.yml up -d` merges both. Alternatives: (a) add `postgres` to `docker-compose.yml` (simplest, but EP-51 and `release-pilot-backend` explicitly keep that file out of their diffs and `DEPLOYMENT.md` points at it for the Keycloak start); (b) a fully separate compose file with copies of the three services (duplicated image tags, drifts). Chosen: override; the base file remains valid on its own (`docker compose up keycloak` as in `DEPLOYMENT.md` still works).

### 2. Generate `.env` instead of editing placeholders by hand

`stack.sh init` writes `.env` only when it does not exist: every variable of `.env.example` gets `openssl rand -hex 16`-style values (fallback `python3 -c "import secrets"`), `OIDC_CLIENT_SECRET` is set to the value of `KC_ADMIN_WEB_CLIENT_SECRET`, `KC_BOOTSTRAP_ADMIN_USERNAME` keeps `admin`. File mode 600. The script never prints a value, only the variable names it created. An existing `.env` is never modified; `up` only checks that all names of `.env.example` are present and names the missing ones. `.env.example` is not edited by this change (its text "Platzhalter muessen vor dem Start ersetzt werden" stays true for people who prefer to fill it by hand; `init` is the shortcut). Alternative: let compose default to the `change-me-*` values: rejected, it would put well-known passwords into a Keycloak with seeded admin users.

### 3. PostgreSQL 16 on 127.0.0.1:5432, named volume

Same major version as `k8s/postgres.yaml`. Port `${STACK_PG_PORT:-5432}` so the backend default (`DB_PORT` 5432) works unchanged; a developer with a local PostgreSQL sets `STACK_PG_PORT` and `stack.sh backend` exports `DB_PORT` from it. Credentials: user `indooro`, database `indooro` (the backend defaults), password `${DB_PASSWORD:?...}`. Volume `indooro_dev_pg` persists across `down`; only `reset --yes` removes volumes, and only with the project name `indooro-dev` (`docker compose -p indooro-dev down -v`). Alternatives: tmpfs as in `restore-compose.yml` (loses seed data at every stop, wrong for daily work); PostgreSQL 17 as in `LIVE_STACK.md` (differs from production).

### 4. Readiness by polling the host side

Keycloak images have no `curl`; a compose health check would need a TCP trick. `stack.sh` therefore polls from the host: `pg_isready` through `docker compose exec -T postgres`, `GET http://127.0.0.1:8180/realms/indooro/.well-known/openid-configuration` (200), `GET http://127.0.0.1:9200/_cluster/health` (status not red). Total deadline 180 s (`STACK_WAIT_SECONDS`), one line per service when ready, German message naming the service and the command `docker compose -p indooro-dev logs <service>` on timeout, exit code 1. `curl` is required and checked first. The override adds the compose health checks only for `postgres` (`pg_isready`).

### 5. Seed through the existing script

`stack.sh seed` sets `INDOORO_KEYCLOAK_URL=http://127.0.0.1:8180`, `INDOORO_BACKEND_URL=http://127.0.0.1:8080`, `INDOORO_OPENSEARCH_URL=http://127.0.0.1:9200`, maps `KC_DEMO_ADMIN_PASSWORD` to `INDOORO_ADMIN_PASSWORD` and `KC_ADMIN_WEB_CLIENT_SECRET` to `INDOORO_CLIENT_SECRET` inside the process environment (sourced from `.env`, never echoed, no `set -x`), and runs `${STACK_SEED_SCRIPT:-scripts/dev/seed_readiness_demo.py}`. It first checks that the backend answers `GET http://127.0.0.1:8080/q/health/live` and tells the developer to run `stack.sh backend` otherwise. The seed content (one store with 12 products, one empty store) is what exists; a richer synthetic store is EP-72, which only has to change `STACK_SEED_SCRIPT`'s default or add a second script. Alternative: a new seed written here: rejected, duplicates EP-72 and the existing script.

### 6. Test without Docker

`scripts/dev/test_stack_files.py` is plain `unittest`. Checks: (1) in `docker-compose.dev.yml` and `scripts/dev/stack.sh` every line that mentions `PASSWORD`, `SECRET` or `TOKEN` as a key assigns a `${...}` reference or an empty value (regex), and no line contains a 20+ character string of hex digits or base64 alphabet that is not part of an image tag or digest; (2) every `ports:` entry of the override starts with `127.0.0.1:` (line-based parse, no YAML dependency); (3) `git check-ignore .env` succeeds and `.env.example` contains only `change-me-` values for password and secret keys; (4) `bash -n scripts/dev/stack.sh`; `stack.sh` with no argument or an unknown one prints usage and exits 2 without starting anything; `stack.sh init` in a temporary copy of the repository root files writes a `.env` whose two client secrets are equal, whose mode is 600, whose values do not occur in the captured output, and does not touch an existing `.env`. When `docker` is available, the test additionally runs `docker compose -f docker-compose.yml -f docker-compose.dev.yml config -q` with dummy environment values.

## Data shapes

`.env` (generated, ignored): the variable names of `.env.example`, one `NAME=value` per line, no quotes. Sub-commands and exit codes of `stack.sh`: 0 success; 1 failure (timeout, missing tool, missing variable); 2 usage error. Environment switches: `STACK_PG_PORT` (default 5432), `STACK_WAIT_SECONDS` (default 180), `STACK_SEED_SCRIPT`.

## Error cases

- Docker missing or daemon down: message with the failing command, exit 1, nothing created.
- Host port already in use: compose error is passed through, plus a hint naming the port variable (only PostgreSQL has one; the other ports are fixed by the base file and the realm/backend defaults).
- OpenSearch refuses to start (`vm.max_map_count` on Linux hosts, memory lock): troubleshooting entry in the doc; no sysctl is changed by the script.
- `.env` incomplete: names the missing variables, exit 1.
- Seed against a backend that is not up or a Keycloak without the realm: the script's own `SeedError` text is shown; exit 1.

## Risks / Trade-offs

- Overlay merging behaviour: a `ports:` list in the override is appended to, not replaced, for services that already have ports; the override therefore does not redefine ports of base services (only the new `postgres`). Verified by the `config -q` check and by task 3.4.
- `down` keeps the PostgreSQL volume, so an old schema from a branch with a different migration can fail Flyway validation; the doc says to run `reset --yes`.
- The compose project name `indooro-dev` differs from `LIVE_STACK.md`'s `indooro-admin-rebuild`; both can exist side by side only if the fixed host ports are free (they are not: 8180, 9200). The doc says to stop one before starting the other.
- Generated secrets live only in the developer's `.env`; losing the file means `reset --yes` (new Keycloak realm import with new demo passwords).

## Migration

None. Existing documents stay valid; the pointer line only adds a shortcut.

## Open questions for the team

1. Should the stack also run the backend and admin UI in containers (needs an image build and a Dockerfile for `admin-ui`), or stay "dependencies in Docker, apps on the host" as proposed?
2. Run `python3 -m unittest scripts.dev.test_stack_files` in CI (lane `ci`, one line in `ci.yaml`), or keep it a local check?
3. Align the local Keycloak to the cluster version (26.0.8) or keep 26.2? Not decided here (deployment-related).
4. Resolved in planning: `scripts/dev/**` is part of the `docs` lane definition in `backlog.yaml`; the scripts stay in `scripts/dev/`. A later change touching `seed_readiness_demo.py` (EP-72) takes the `docs` lane for that file or waits.
