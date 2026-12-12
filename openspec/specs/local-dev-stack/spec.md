# local-dev-stack Specification

## Purpose
Defines the local development stack started by `scripts/dev/stack.sh` (PostgreSQL, Keycloak, OpenSearch in the compose project `indooro-dev`), its secret handling, loopback ports and documentation `docs/guides/LOCAL_STACK.md`. Implemented in `scripts/dev`, `docker-compose.yml` and `docker-compose.dev.yml`.
## Requirements
### Requirement: One command starts the local dependencies
The repository SHALL provide `scripts/dev/stack.sh up`, which starts PostgreSQL, Keycloak and OpenSearch with the compose project name `indooro-dev` from `docker-compose.yml` plus the override `docker-compose.dev.yml`, and SHALL return exit code 0 only after PostgreSQL accepts connections, the Keycloak discovery document of realm `indooro` answers 200 and OpenSearch reports a cluster status other than red. When a service is not ready within `STACK_WAIT_SECONDS` (default 180), the script SHALL name that service, print the command to read its log and exit with code 1. The root `docker-compose.yml` SHALL NOT be modified by this capability.

#### Scenario: Clean machine
- **GIVEN** Docker is running and no `.env` exists
- **WHEN** a developer runs `scripts/dev/stack.sh up`
- **THEN** `.env` is created, the three services start, one line per ready service is printed, and the exit code is 0

#### Scenario: Service does not become ready
- **GIVEN** `STACK_WAIT_SECONDS=1` and Keycloak needs longer
- **WHEN** `scripts/dev/stack.sh up` runs
- **THEN** the output names Keycloak and the command `docker compose -p indooro-dev logs keycloak`, and the exit code is 1

#### Scenario: Base compose file still works alone
- **GIVEN** the change is applied
- **WHEN** `docker compose config -q` runs with only `docker-compose.yml`
- **THEN** it succeeds and `git diff --stat -- docker-compose.yml` is empty

### Requirement: No secret is stored in the repository
Compose files, scripts and documents added by this capability SHALL contain no literal password, client secret or token; values SHALL be `${NAME}` references or empty. `scripts/dev/stack.sh init` SHALL create `.env` only when it does not exist, with randomly generated values for every password and secret variable of `.env.example`, with `OIDC_CLIENT_SECRET` equal to `KC_ADMIN_WEB_CLIENT_SECRET`, with file mode 600, and SHALL never print a generated value or modify an existing `.env`. `.env` SHALL stay ignored by git.

> **Status 2026-12-12 — PARTLY MET:** the secret check in `scripts/dev/test_stack_files.py` exists, but CI does not run it: `.github/test-inventory.json` lists the file as exempt ("not run in CI yet"), so a literal secret in a compose file is not caught automatically. Tracked: none.

#### Scenario: Init does not overwrite
- **GIVEN** an existing `.env` with a custom `DB_PASSWORD`
- **WHEN** `scripts/dev/stack.sh init` runs
- **THEN** the file is byte-identical afterwards and the output says it was kept

#### Scenario: Init output is value-free
- **GIVEN** no `.env`
- **WHEN** `scripts/dev/stack.sh init` runs and its output is captured
- **THEN** no generated value occurs in the output, `.env` has mode 600, and the two client secrets are equal

#### Scenario: A literal secret is caught
- **GIVEN** a line `POSTGRES_PASSWORD: hunter2hunter2` is added to `docker-compose.dev.yml`
- **WHEN** `python3 -m unittest scripts.dev.test_stack_files` runs
- **THEN** the secret check fails and names the file and line

### Requirement: Published ports are bound to the loopback interface
Every published port of `docker-compose.dev.yml` SHALL start with `127.0.0.1:`. The PostgreSQL host port SHALL default to 5432 and be configurable through `STACK_PG_PORT`.

#### Scenario: Override ports
- **WHEN** the port entries of `docker-compose.dev.yml` are listed
- **THEN** each begins with `127.0.0.1:` and the PostgreSQL entry uses `${STACK_PG_PORT:-5432}`

### Requirement: Backend and seed use the stack without manual variable mapping
`scripts/dev/stack.sh backend` SHALL start `./mvnw quarkus:dev` in `backend/indooro_server` with the variables of `.env` exported (including `DB_PORT` from `STACK_PG_PORT`). `scripts/dev/stack.sh seed` SHALL first check `GET http://127.0.0.1:8080/q/health/live`, SHALL then run the script named by `STACK_SEED_SCRIPT` (default `scripts/dev/seed_readiness_demo.py`) with `INDOORO_KEYCLOAK_URL`, `INDOORO_BACKEND_URL` and `INDOORO_OPENSEARCH_URL` set to the local stack and with the demo admin password and client secret passed through the process environment only, and SHALL print no password, secret or token. Running `seed` twice SHALL leave the same data (the idempotence of the seed script).

#### Scenario: Backend not running
- **GIVEN** the stack is up and nothing listens on port 8080
- **WHEN** `scripts/dev/stack.sh seed` runs
- **THEN** it exits 1 with a message to run `scripts/dev/stack.sh backend` first and does not call the seed script

#### Scenario: Seed twice
- **GIVEN** the stack and the backend are running
- **WHEN** `scripts/dev/stack.sh seed` runs twice
- **THEN** both runs exit 0 and the store `DEMO-MITTE` exists once

### Requirement: Stopping keeps data and reset is explicit
`scripts/dev/stack.sh down` SHALL stop the project `indooro-dev` and keep its volumes. `scripts/dev/stack.sh reset` SHALL do nothing and exit 2 unless `--yes` is given; with `--yes` it SHALL remove only the containers and volumes of the compose project `indooro-dev`. `scripts/dev/stack.sh status` SHALL print one line per service (name, URL, up or down) and exit 0 when all are up, 1 otherwise. An unknown or missing sub-command SHALL print the usage and exit 2 without starting anything.

#### Scenario: Reset needs confirmation
- **WHEN** `scripts/dev/stack.sh reset` runs without arguments
- **THEN** no docker command is executed and the exit code is 2

#### Scenario: Down keeps the database
- **GIVEN** the seed was run
- **WHEN** `scripts/dev/stack.sh down` and then `up` and `backend` run
- **THEN** the store `DEMO-MITTE` is still present

#### Scenario: Unknown command
- **WHEN** `scripts/dev/stack.sh frobnicate` runs
- **THEN** the usage text is printed and the exit code is 2

### Requirement: The local stack is documented once
`docs/guides/LOCAL_STACK.md` SHALL describe prerequisites, the commands `init`, `up`, `backend`, `seed`, `status`, `down`, `reset`, every port and URL, the demo account names (never their passwords), what the seed creates and does not create, troubleshooting, and the boundary to `scripts/ops/full_run/`, `docs/admin-rebuild/LIVE_STACK.md` and `scripts/dev/mock_mobile_api.py`. Every file path and command named in it SHALL exist.

#### Scenario: Paths in the document exist
- **WHEN** every backticked repository path in `docs/guides/LOCAL_STACK.md` is checked
- **THEN** each exists

#### Scenario: No password in the document
- **WHEN** `docs/guides/LOCAL_STACK.md` is searched for the values of `.env.example`
- **THEN** only the `change-me-` placeholder names appear, if at all

