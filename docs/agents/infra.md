# CI, local stack, deployment — agent guide

Verified against commit c1ccc1c3 (2026-12-16). If code moved, fix this page in the same PR.

## 1 What it is
- 18 GitHub Actions workflows in `.github/workflows/`, a Docker Compose dev stack, and hand-applied Kubernetes manifests (LeoCloud).
- Image build is automatic on push to main; rollout to the cluster is manual (`kubectl set image`, human only).
- Not: a managed pipeline. There is NO branch protection on main: nothing is technically required, a green PR check is a convention.

## 2 Layout
| Path | Role |
|---|---|
| `.github/workflows/` | all CI |
| `.github/test-inventory.json` | maps every test file prefix to the suite/workflow that runs it |
| `scripts/ci/` | CI helpers: `check_test_inventory.py`, `check_failsafe_reports.py`, `check_backend_test_ports.py`, `check_simulated_outputs.py` |
| `scripts/dev/` | `stack.sh`, `mock_mobile_api.py`, `seed_readiness_demo.py`, `test_stack_files.py` |
| `docker-compose.yml`, `docker-compose.dev.yml`, `.env.example` | local stack (Keycloak + OpenSearch, + Postgres in the dev override) |
| `k8s/` | `backend.yaml`, `backend-ingress.yaml`, `keycloak.yaml`, `keycloak-db-init-job.yaml`, `keycloak-realm-prod.json`, `network-policy.yaml`, `opensearch.yaml`, `postgres.yaml`, `secrets.example.yaml` |
| `backend/indooro_server/src/main/docker/Dockerfile` | backend image (JRE 21, non-root UID 10001) |
| `scripts/ops/` | `backup_postgres.py`, `restore_postgres.py`, `smoke_check.sh`, `pilot_smoke.py` |
| `docs/pilot-readiness/operations/` | release runbook and ops docs |

## 3 Entry points
- Add a workflow: new file in `.github/workflows/`; if it runs tests, register the suite in `.github/test-inventory.json` (the command must appear literally in the workflow file).
- Contract and openspec gates live in the `contract` job of `.github/workflows/ci.yaml`.
- Local stack: `scripts/dev/stack.sh` (`init`, `up`, `status`, `backend`, `seed`, `down`, `reset --yes`), doc `docs/guides/LOCAL_STACK.md`.

## 4 Workflow table
| Workflow file | Trigger | What it gates |
|---|---|---|
| `ci.yaml` | PR (main, master, eng/integration, sprint3/integration; `changes` job filters heavy jobs), push main (path list) | `contract` (redocly lint, types/mobile export up to date, Quarkus parity and resource access annotations, oasdiff breaking, `openspec validate --all --strict`), `backend-test` (Postgres 16 + OpenSearch 2.9, `mvn -B verify`, admin-ui and showcase unit/build, ops-script tests), `admin-ui-browser`, `pilot-showcase-browser`, `web-quality` (axe + visual), `build-and-push` (GHCR image tags `<sha7>` and `latest`, push event only) |
| `admin-e2e.yaml` | PR + push main; paths `admin-ui`, `backend/indooro_server`, `keycloak/realm` | Playwright against real Postgres, Keycloak, OpenSearch: admin-ui to backend to login |
| `extra-tests.yaml` | PR + push main (wide path list) | python scripts, legacy static admin (node tests + smoke), `test-inventory` checker |
| `docs-check.yaml` | PR + push main; docs, sources | `scripts/docs/check-doc-references.mjs`, `check-scenario-matrix.mjs`, `check-benchmark-claims.mjs` |
| `ios.yaml` | PR only (never push, never schedule) | mobile contract, `swift test`, simulator build, UI + unit tests against `scripts/dev/mock_mobile_api.py` |
| `swift-linux.yaml` | PR + push main; IndooroKit, recording/spatial vectors | portable IndooroKit core, at least 200 tests, `indooro-replay` smoke |
| `ios-a11y-audit.yaml` | nightly 02:30 UTC + manual | nothing; FAILING nightly since 2026-12-05 (contrast, clipped text on store-map zone labels) |
| `benchmark.yaml` | PR (positioning paths) + nightly + manual | positioning suites against committed baselines, anti-circularity audit |
| `plan-eval.yaml` | PR (plan_eval, beacon-planner) + nightly | beacon-planner quality |
| `simulated-outputs.yaml` | PR (paths) + nightly | committed generated simulated outputs are current |
| `sim-lab.yaml` | PR + push main; paths `tools/sim-lab/**`, `spatial/vectors/**`, `channel/**`, `recording/schema/**`, `LayoutDocumentValidator.java`, `LayoutDocumentParityTest.java`, the workflow file | `pytest tools/sim-lab/tests -q`; MODEL.md params table equals `simlab describe params --markdown` (command in `docs/agents/TESTING.md`). Bench tests and `scripts/ci/check_simulated_outputs.py` run in `benchmark.yaml` and `simulated-outputs.yaml`, not here |
| `beacon-lab.yaml` | PR + push main; `tools/beacon-lab`, recording, channel | vitest, typecheck, build, Playwright |
| `channel-model.yaml` | PR + push main; `channel/**` | python reference tests + vectors (main status UNVERIFIED) |
| `spatial-model.yaml` | PR + push main; `spatial/**` | python reference tests, vectors regenerated equal committed (UNVERIFIED) |
| `recording-format.yaml` | PR + push main; `recording/**` | conformance + field tests (UNVERIFIED) |
| `field-tools.yaml` | PR + push main; `scripts/field` | `unittest discover scripts/field` |
| `mcp.yaml` | PR (paths `mcp/**`, the workflow file; any base branch) + push main | `cd mcp/indooro-mcp && mvn -B verify` (JDK 21, fake backend; proof of concept, see `docs/agents/tools.md` section 10) |
| `visual-baselines.yaml` | manual only | nothing; regenerates Linux Playwright baselines |

CI blind spots (no workflow): `k8s/`, `scripts/dev/` (exempt in the inventory), `api-tests/httpyac/` live suite (`npm run api:test` needs a stack), `android/`, `app/`, `indooro-ad-v2/`, `indooro-motion/`. iOS UI tests do not run on a direct push to main.

## 5 How to ...
**Add a test file**: put it under an existing prefix from `.github/test-inventory.json`, or add a suite (`id`, `prefix`, `workflow`, `command`) or an `exempt` entry (reason at least 20 characters). Check: `python3 -I scripts/ci/check_test_inventory.py`.

**Start the local stack**: `scripts/dev/stack.sh init` (writes `.env` with random secrets, git-ignored), `scripts/dev/stack.sh up` (Postgres, Keycloak, OpenSearch), `scripts/dev/stack.sh backend` (Quarkus dev with `.env`), `scripts/dev/stack.sh seed`. `docker compose up` on `docker-compose.yml` alone gives no Postgres.

**Release the backend**: follow `docs/pilot-readiness/operations/RELEASE_RUNBOOK.md`; log in `docs/pilot-readiness/operations/RELEASES.md`. Image tag in `k8s/backend.yaml` is the live tag (`340d234` at this commit). Never roll back to `a47c5e6` (JDK 25 image, fails `runAsNonRoot`; comment in `k8s/backend.yaml`). Humans run the rollout.

**Reindex search / back up / rotate secrets**: `docs/pilot-readiness/operations/SEARCH_REINDEX.md`, `BACKUP_RESTORE.md`, `SECRET_ROTATION.md` in the same directory.

**Local demo accounts**: the dev realm imports `indooro-admin` (admin), `indooro-region` (region-manager), `indooro-store` (store-manager) and `indooro-viewer` (store-viewer, read only). Passwords are `KC_DEMO_*_PASSWORD` in the git-ignored `.env`, generated by `stack.sh init`; when an existing `.env` lacks a `*PASSWORD*` or `*SECRET*` name of `.env.example` (for example `KC_DEMO_VIEWER_PASSWORD`), `stack.sh init` (also run by `up`) appends a generated value and leaves all other values unchanged. The access row (`user_access_assignments`, role must equal the token role) for the viewer on `DEMO-MITTE` is created by `stack.sh seed` (`ensure_viewer_access` in `scripts/dev/seed_readiness_demo.py`). A realm that was imported before the viewer existed is not re-imported: create the user in the Keycloak admin API (the id is then random, so run the seed with `INDOORO_VIEWER_SUBJECT=<that id>`); never reset the volume for this.

**Change the realm**: dev `keycloak/realm/indooro-realm.json` (placeholders `${KC_*}`), prod `k8s/keycloak-realm-prod.json`. Admin E2E covers only the dev realm.

## 6 Patterns
- Contract tooling is driven from root `package.json` scripts (`contract:*`), see `docs/agents/backend.md`.
- Python in CI runs isolated: `python3 -I -m unittest discover -s <dir> -p 'test_*.py'`.
- Secrets: only `${VAR}` or `change-me-*` placeholders in the tree (`.env.example`, `k8s/secrets.example.yaml`). Test password `test-only-not-a-secret`.

## 7 Traps
- Repo vs live drift, Keycloak: live is 24.0.5 in `start-dev` with a file DB, rebuilt from a ConfigMap on restart (users created in the console are lost). Repo `k8s/keycloak.yaml` is 26.0.8 `start` with Postgres and was never applied. Dev compose uses 26.2. Whether the live realm ConfigMap equals `k8s/keycloak-realm-prod.json` is UNVERIFIED.
- `DEPLOYMENT.md` is stale (April 2026 content, wrong live tag); `docs/RUNBOOK.md` says it is no longer maintained. Use the runbook directory above.
- Backups are manual (`scripts/ops/backup_postgres.py`), no CronJob in `k8s/`.
- Maven Central HTTP 429 flakes CI; rerun the job.
- `backend/indooro_server/build.sh` pushes the old image name and bypasses CI: do not use.
- Root `package.json` `start:a`/`start:b` (`scripts/orchestrator.js`) are LEGACY and cannot work without Postgres.
- Root `playwright.config.mjs` tests only the legacy static admin, not `admin-ui/`.

## 8 What an agent must never do
- Push to `main` (no protection, a push builds and tags `latest`). Work on a branch and open a PR.
- Touch the live cluster: no `kubectl apply/set image/delete`, no changes to live ConfigMaps or Secrets. Rollout is a human step.
- Commit secrets, `.env`, the `backups` directory, tokens, passwords, or real keys. Old demo passwords still sit in Git history (rotation status UNVERIFIED): do not copy them.
- Add `[skip ci]` to a message that is squash-merged to main.
- Edit generated files by hand: `api/openapi/indooro-mobile.yaml`, generated TS types.

## 9 Repo hygiene facts
- LEGACY, do not extend: `app/` (legacy web), `swift/indooro-`, `swift/indooroApp`, `Beacons/`, legacy static admin under `backend/indooro_server/src/main/resources/META-INF/resources/admin/` (only reachable with `?legacy=1`; live admin is `admin-ui/` at `/admin/next/`).
- Not product code, own lockfiles: `indooro-ad-v2/`, `indooro-motion/`, `android/` (docs only), `docs/archive/presentations/`, `media/`.
- Stray tracked files: `.backend.pid`, `convert_to_ndjson.py`, `HANDOFF.md`; `demoproducts.ndjson` is NOT stray (backend tests use it). `app/assets/data/categories.json` is read by `SearchQualityTest`: deleting `app/` breaks it.
- Open Dependabot alerts exist; no dependabot.yml, CODEOWNERS or PR template.

## 10 Read next
`docs/agents/TESTING.md`, `docs/agents/backend.md`, `docs/guides/LOCAL_STACK.md`, `docs/pilot-readiness/operations/README.md`, specs `deployment-operations`, `keycloak-deployment`, `documentation-integrity`.
