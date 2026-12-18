## 0. Preconditions

- [x] 0.1 Confirm the gap is still open: `git grep -n "postgres" docker-compose.yml` is empty, `ls docker-compose.dev.yml scripts/dev/stack.sh docs/dev 2>&1` shows nothing, and `ls openspec/changes | grep -i "dev-stack\|demo-store"` shows only this change (and `add-demo-store-seed` if EP-72 was specified meanwhile: read it and adapt design decision 5).
- [x] 0.2 Read `docker-compose.yml`, `.env.example`, `scripts/dev/seed_readiness_demo.py` (docstring and `main`), `docs/admin-rebuild/LIVE_STACK.md` section "Start", `k8s/postgres.yaml` (image tag).
- [x] 0.3 Create branch `eng/add-local-dev-stack` from `eng/integration`. Do not touch `docker-compose.yml`, `.env.example`, `k8s/**`, `DEPLOYMENT.md`, `.github/**`, `keycloak/**`.

## 1. Tests first: static checks

- [x] 1.1 Create `scripts/dev/test_stack_files.py` (`unittest`, stdlib only, repository root found from `__file__`) with the checks of design decision 6: secret-value scan, loopback ports, `.env` ignored via `git check-ignore`, `.env.example` placeholders, `bash -n`, usage exit code 2, optional `docker compose config -q` (skipped when `docker` is missing). They fail at first because the files do not exist.
- [x] 1.2 Add the `init` tests: copy `.env.example` and `scripts/dev/stack.sh` into a temporary directory laid out like the repository (the script resolves the root relative to itself), run `init`, assert mode 600, equal client secrets, no generated value in captured output, existing `.env` untouched on a second run.
- [x] 1.3 Run `python3 -m unittest scripts.dev.test_stack_files -v` from the repository root: expected red (files missing).

## 2. Compose override

- [x] 2.1 Create `docker-compose.dev.yml`: service `postgres` (`postgres:16-alpine`, `POSTGRES_DB: indooro`, `POSTGRES_USER: indooro`, `POSTGRES_PASSWORD: ${DB_PASSWORD:?Siehe .env.example}`, port `127.0.0.1:${STACK_PG_PORT:-5432}:5432`, volume `indooro_dev_pg`, health check `pg_isready -U indooro -d indooro`), top-level `volumes: indooro_dev_pg`. Header comment (German) says dev only, no secrets, usage through `scripts/dev/stack.sh`.
- [x] 2.2 Verify with Docker available: `docker compose -p indooro-dev -f docker-compose.yml -f docker-compose.dev.yml config -q` using dummy values in the environment (not in a file); and `docker compose -f docker-compose.yml config -q` with dummy values still succeeds. `git diff --stat -- docker-compose.yml` is empty.

## 3. stack.sh

- [x] 3.1 Create `scripts/dev/stack.sh` (`#!/usr/bin/env bash`, `set -euo pipefail`, executable bit, no `set -x`, resolve repository root from `$0`, usage text in German, sub-commands `init up status backend seed down reset`). Helper `compose()` wraps `docker compose -p indooro-dev -f docker-compose.yml -f docker-compose.dev.yml --env-file .env`.
- [x] 3.2 `init`: create `.env` if missing from `.env.example`, replacing the value of every key containing `PASSWORD` or `SECRET` by 32 hex characters (`openssl rand -hex 16`, fallback `python3 -c 'import secrets;print(secrets.token_hex(16))'`), `OIDC_CLIENT_SECRET` := `KC_ADMIN_WEB_CLIENT_SECRET`, `umask 077`; print only the variable names created.
- [x] 3.3 `up` and `status`: `init` when needed, check required tools (`docker`, `curl`) and that all names of `.env.example` exist in `.env`, `compose up -d postgres keycloak opensearch`, poll PostgreSQL (`compose exec -T postgres pg_isready`), Keycloak discovery URL, OpenSearch `_cluster/health`; `STACK_WAIT_SECONDS`; one line per ready service; timeout message with log command, exit 1. `status` prints name, URL, up/down, exit 0/1.
- [x] 3.4 `backend` (export `.env`, `DB_PORT=${STACK_PG_PORT:-5432}`, `cd backend/indooro_server && exec ./mvnw quarkus:dev`) and `seed` (health check of port 8080, environment mapping of design decision 5, run `${STACK_SEED_SCRIPT}` with `python3`). Neither prints values.
- [x] 3.5 `down` (`compose down`, no volume option) and `reset` (exit 2 without `--yes`; with it `compose down -v --remove-orphans` for project `indooro-dev` only).
- [x] 3.6 `python3 -m unittest scripts.dev.test_stack_files -v` is green. Run the existing `python3 -m unittest discover -s scripts/ops/tests` to confirm nothing else moved.

## 4. Documentation

- [x] 4.1 Create `docs/dev/LOCAL_STACK.md` (German) with the content named in the last requirement of the spec; list ports 5432, 8180, 9200, 9600, 5601, 8080 and the demo account names from `keycloak/realm/indooro-realm.json` (names only); state that the seed data is synthetic demo data; state the boundary to EP-72 (richer demo store) as "folgt".
- [x] 4.2 Add one pointer line at the top of the "Start" section of `docs/admin-rebuild/LIVE_STACK.md`: the shorter path is `scripts/dev/stack.sh`; the rest of the section stays.
- [x] 4.3 Add a test `test_doc_paths_exist` to `scripts/dev/test_stack_files.py`: every backticked token in `docs/dev/LOCAL_STACK.md` that starts with `scripts/`, `docs/`, `keycloak/`, `backend/` or `docker-compose` exists; and none of the `.env.example` values other than `change-me-*`/`admin` appear.

## 5. Real run

- [ ] 5.1 `(Lokal: Docker)` On a machine with Docker, JDK 21 and Python 3: `scripts/dev/stack.sh up`, `scripts/dev/stack.sh backend` in a second terminal, `scripts/dev/stack.sh seed` twice, `scripts/dev/stack.sh status`, log in to the admin UI (URL as in `docs/admin-rebuild/LIVE_STACK.md`) as the demo admin with the generated password from `.env`, `scripts/dev/stack.sh down`, `up` again and check the seeded store is still there, `scripts/dev/stack.sh reset --yes`. Record the observed result in the PR; do not claim it from Linux CI.
- [ ] 5.2 `(Mensch: Team)` Decide the open questions 1 to 4 of the design.

## 6. Final verification

- [x] 6.1 `python3 -m unittest scripts.dev.test_stack_files -v` and `python3 -m unittest discover -s scripts/ops/tests` pass.
- [x] 6.2 (only `.github/test-inventory.json`: one exempt entry required by the EP-28 checker) `git diff --stat origin/eng/integration -- docker-compose.yml .env.example k8s DEPLOYMENT.md .github keycloak backend admin-ui api` is empty.
- [x] 6.3 `git grep -n -i -E "(password|secret)[\"']?\s*[:=]\s*[^\$\"' ]" -- docker-compose.dev.yml scripts/dev/stack.sh docs/dev/LOCAL_STACK.md` shows no literal value.
- [x] 6.4 `npx -y @fission-ai/openspec@1.3.1 validate add-local-dev-stack --strict` passes; tick finished tasks only; PR note says what ran on Linux and what only the Docker run (5.1) can show.
