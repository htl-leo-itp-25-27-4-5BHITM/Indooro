# Testing: change-to-test matrix

Verified against commit 57ba5533 (2026-12-12). If code moved, fix this page in the same PR.

Paths are repo-relative; run commands from the repo root unless a `cd` is shown. Runtimes were measured on one Mac (Xcode 27.2, Node 24, Java 24); CI numbers differ.

## 1 Matrix
| Path prefix | Local command | Services | Typical runtime | CI workflow |
|---|---|---|---|---|
| `backend/indooro_server/src/` (Java) | `cd backend/indooro_server && ./mvnw -B test -Dtest=<Class>`; full: `./mvnw -B verify` | Postgres 5432, OpenSearch 9200 for about 500 tests | one class 10-60 s; full 3+ min | `ci.yaml` backend-test, `admin-e2e.yaml` |
| `mcp/indooro-mcp/` | `cd mcp/indooro-mcp && mvn -B verify` (JDK 21); against the running local stack: `python3 -I smoke/smoke.py` and `python3 -I smoke/smoke.py write` (see its README; the write run creates and archives a `TEST-` store) | none (fake backend); the smoke check needs the local stack | about 10 s | `mcp.yaml` |
| legacy admin `backend/indooro_server/src/main/resources/META-INF/resources/admin/` | `npm ci && npm run admin:verify` | none (Playwright browser) | about 1 min | `extra-tests.yaml` |
| `admin-ui/` | `cd admin-ui && npm ci && npm run lint && npm run typecheck && npm test`; browser: `npm run test:browser`; E2E: `npm run test:e2e` | E2E needs the full stack + Keycloak | unit+lint+tsc 17 s | `ci.yaml` admin-ui-browser, `admin-e2e.yaml` |
| `pilot-showcase/` | `cd pilot-showcase && npm ci && npm test && npm run test:e2e && npm run test:visual` | none | UNVERIFIED | `ci.yaml` pilot-showcase-browser |
| `web-quality/` | `cd web-quality && npm ci && npm run test:a11y && npm run test:visual` | none | UNVERIFIED | `ci.yaml` web-quality |
| `design-tokens/` | `node --test design-tokens/build.test.mjs && node design-tokens/build.mjs --check` | none | 5 s | `ci.yaml` contract |
| Flyway migration changed (`backend/indooro_server/src/main/resources/db/migration/`) | `cd backend/indooro_server && ./mvnw -B test -Dtest='PersistenceIndexMigrationTest,DemoAccessMigrationTest,StoreOffersMigrationTest,DataInventoryCoverageTest'`; with Postgres: `-Dtest=LayoutVersionPurgerPostgresTest` and `./mvnw -B verify -Dit.test='StoreStaffRoleMigrationIT,AuditLogGuardPostgresIT'` | the first four read SQL/doc text, no services; `LayoutVersionPurgerPostgresTest` and the two ITs need Postgres (skip locally, fail when `CI=true`) | 10-60 s per class | `ci.yaml` backend-test |
| `api/`, `openspec/specs/shared-api/`, `redocly.yaml`, `scripts/contract/` | `npm ci && npm run contract:check && npm run contract:test` | `contract:parity` runs Maven (`OpenApiExportTest`) and checks OpenAPI structure and resource access annotations, no services | about 1-2 min | `ci.yaml` contract, `ios.yaml` mobile-contract |
| breaking-change check | `npm run contract:breaking -- --base-ref origin/main` | Docker (oasdiff container) | UNVERIFIED | `ci.yaml` contract |
| `api-tests/httpyac/` | `npm run api:test` (live suite) | full local stack + tokens | UNVERIFIED | none (only `api-tests/httpyac/support/*.test.mjs` via `contract:test`) |
| `openspec/` | `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` | none | 2 s | `ci.yaml` contract |
| `docs/`, `scripts/docs/` | `node --test "scripts/docs/*.test.mjs"` and `node scripts/docs/check-doc-references.mjs`; also `node scripts/docs/check-scenario-matrix.mjs`, `node scripts/docs/check-benchmark-claims.mjs` | none | seconds | `docs-check.yaml` |
| `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/` | `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test`; portable core: `INDOORO_CORE_ONLY=1 swift test` | none | about 150 s | `swift-linux.yaml`, `ios.yaml` |
| `swift/indooro-EinkaeuferFinal/` (app root package) | `cd swift/indooro-EinkaeuferFinal && swift test` | none | about 80 s | `ios.yaml` (PR only) |
| iOS app build | `cd swift/indooro-EinkaeuferFinal && xcodebuild build -project MCindooroApp.xcodeproj -scheme MCindooroApp -configuration Debug -destination 'generic/platform=iOS Simulator' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` | Xcode | about 45 s | `ios.yaml` |
| iOS unit + UI tests | `sh scripts/ios/run-ui-tests.sh` (starts `scripts/dev/mock_mobile_api.py` on 18090) | iOS simulator | minutes | `ios.yaml` (PR only), `ios-a11y-audit.yaml` nightly |
| `spatial/` | `python3 -I -m unittest discover -s spatial/reference -p 'test_*.py'` then `python3 -I spatial/reference/run_vectors.py --check` | none | seconds | `spatial-model.yaml` |
| `channel/` | `python3 -I -m unittest discover -s channel/reference -p 'test_*.py'` then `python3 -I channel/reference/run_vectors.py --check` | none | seconds | `channel-model.yaml` |
| `recording/` | `python3 -I -m unittest discover -s recording/conformance -p 'test_*.py'` | none | seconds | `recording-format.yaml` |
| `tools/sim-lab/` | `pip install -c tools/sim-lab/constraints.txt -e "tools/sim-lab[dev]" && pytest tools/sim-lab/tests -q`; MODEL.md table (CI step): `simlab describe params --markdown > /tmp/params.md; sed -n '/<!-- params:begin -->/,/<!-- params:end -->/p' tools/sim-lab/docs/MODEL.md \| sed '1d;$d' \| diff -u - /tmp/params.md`; committed outputs: `python3 -I scripts/ci/check_simulated_outputs.py --check-register` and `--tier pr --out-dir <dir>`; bench: `pytest tools/sim-lab/tests/bench -q` (CI sets `INDOORO_REPLAY_BIN` to a built `indooro-replay`) | none (Python 3.12 in CI) | about 220 s | `sim-lab.yaml`, `benchmark.yaml`, `plan-eval.yaml`, `simulated-outputs.yaml` |
| `tools/beacon-lab/` | `cd tools/beacon-lab && npm ci && npm run typecheck && npm test`; e2e `npx playwright test` | none | 17 s (unit) | `beacon-lab.yaml` |
| `scripts/beacon-planner/`, `scripts/pilot-eval/`, `scripts/pilot-data/`, `scripts/ci/` | `python3 -I -m unittest discover -s <dir> -p 'test_*.py'` | none | under 20 s all | `extra-tests.yaml` |
| `scripts/ops/` | `python3 -I -m unittest discover -s scripts/ops/tests -p 'test_*.py'` | none | seconds | `ci.yaml` backend-test |
| `scripts/field/` | `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` | none | seconds | `field-tools.yaml` |
| `.github/test-inventory.json` | `python3 -I scripts/ci/check_test_inventory.py` | none | 1 s | `extra-tests.yaml` |
| `scripts/dev/`, `docker-compose*.yml` | `python3 -m unittest scripts.dev.test_stack_files` | none | seconds | none (exempt) |
| `k8s/`, `keycloak/`, `android/`, `app/`, `indooro-ad-v2/` | no test | - | - | none (`keycloak/realm` only indirectly via `admin-e2e.yaml`) |

## 2 Known local failures (environment, not product)
| Symptom | Cause | What to do |
|---|---|---|
| IndooroKit `swift test`: 40 failures, all "Fixture ... fehlt in IndooroTestSupport/Resources" in `IndooroNetworkingTests` (21) and `IndooroModelsTests` (19) | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroTestSupport/TestFixtures.swift` builds Bundle.module.bundleURL plus Resources; SwiftPM 6.4.2 bundles use Contents/Resources (inference, no fix tried) | Ignore those two bundles locally; other 8 bundles must be green; CI result decides |
| `tools/beacon-lab`: 2 failures in `tools/beacon-lab/src/channel/golden.test.ts` (hash mismatch) | passes in CI (Node from `admin-ui/.nvmrc`, Linux); local Node 24 / macOS arm64 differs; cause UNVERIFIED | Switch to the CI Node version before calling it a bug; treat as golden-hash reproducibility |
| `./mvnw -B test` without services: about 30 errors (`ConnectException`, `PSQLException`, `FlywaySqlException`, "Failed to start quarkus") and about 470 skips | no Postgres/OpenSearch; assumption-skip locally, hard fail when `CI=true` | Start the stack (`scripts/dev/stack.sh up`) and rerun the class |
| `ServiceProbeTest.listeningPortIsReachable` fails | loopback probe; cause UNVERIFIED (IPv6/IPv4 or sandbox) | ignore unless it also fails in CI |
| `xcodebuild` stops at `Validate plug-in "OpenAPIGenerator"` | package plugin trust prompt, headless | add `-skipPackagePluginValidation` (as `ios.yaml`) |
| iOS Accessibility Audit red | real findings (23 contrast, 2 clipped text on store-map zone labels, product search) | product bug, not environment; it gates nothing |

## 3 Environment failure or real failure
- Environment: error text mentions connection refused, Postgres, Flyway connect, "Failed to start quarkus", missing fixture/resource path, plugin validation, `npm ci` network or Maven Central 429. The same test passes in the last CI run on main.
- Real: an assertion on your changed behaviour; the failing class is one you touched or its direct dependents; a pure unit test (no `@QuarkusTest`, no `@RequiresPostgres`) fails; the failure repeats after starting the services.
- Check the baseline: run the same command on origin/main in a separate worktree. If it fails there too, it is environment.
- Silent skips: a backend run with services off can print BUILD SUCCESS-like numbers with hundreds skipped. Read "Skipped" in the Maven summary; CI fails on missing failsafe reports (`scripts/ci/check_failsafe_reports.py`).
- Passing CI is the real gate for backend integration, positioning replay and iOS UI tests.

## 4 Rules
- A new test file needs a `.github/test-inventory.json` entry (see `docs/agents/infra.md`).
- Contract changes: run `npm run contract:check` before pushing; it is the CI bundle.
- Docs changes: `node scripts/docs/check-doc-references.mjs` verifies backticked paths exist.
- OpenSpec changes: run the validate command above; it is strict and a CI gate.

## 5 Read next
`docs/agents/infra.md` (workflows, stack), `docs/agents/backend.md`, `docs/agents/admin-ui.md`, `docs/agents/ios-app.md`, `docs/agents/tools.md`, `swift/indooro-EinkaeuferFinal/TESTING.md`.
