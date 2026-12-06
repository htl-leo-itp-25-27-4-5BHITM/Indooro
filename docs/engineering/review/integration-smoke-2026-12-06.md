# Integration smoke, eng/integration @ f2fc77be (2026-12-06)

Goal: show that the components work together on the current `eng/integration` head after today's merges.
Environment: shared Linux machine, no GPU/macOS. Backend ran against private containers (Postgres 16 on 55460, OpenSearch 2.9.0 on 9260, removed afterwards). Durations are wall clock and include waiting for the shared heavy-run slots.

## Result: all components green, no real failure

| # | Component | Command | Result | Duration |
|---|---|---|---|---|
| 1 | OpenSpec | `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` | 142 passed, 0 failed | 1 s |
| 2 | CI scripts | `python3 scripts/ci/check_test_inventory.py` | consistent | <1 s |
| 3 | CI scripts | `python3 -I -m unittest discover -s scripts/ci -p 'test_*.py'` | 13 tests OK | 1 s |
| 4 | Contract | `npm ci --no-audit --no-fund` (root) | 40 packages | 1 s |
| 5 | Contract | `npm run contract:lint` | valid, 8 warnings, 0 errors | 1 s |
| 6 | Contract | `npm run contract:test` | 55 pass, 0 fail | 7 s |
| 7 | Contract | `npm run contract:types:check` | 3 generated files up to date | 2 s |
| 8 | Contract | `npm run contract:mobile:check` | `indooro-mobile.yaml` up to date | <1 s |
| 9 | Contract | `npm run contract:breaking:static` | 0 errors, 0 warnings | 1 s |
| 10 | Backend | `CI=true DB_PORT=55460 STORE_ISOLATION_OPENSEARCH_PORT=9260 mvn -B verify -Dquarkus.http.test-port=8261 -Dquarkus.http.test-ssl-port=8262` | BUILD SUCCESS, 1167 tests, 0 failures, 0 errors, 4 skipped | 252 s |
| 11 | Admin UI | `npm ci` / `typecheck` / `lint` | OK / OK / OK | 2 / 11 / 9 s |
| 12 | Admin UI | `npm test` | 399 pass, 0 fail | 12 s |
| 13 | Admin UI | `npm run build` then `npm run check:bundle` | OK, within budget (numbers below) | 13 s / <1 s |
| 14 | beacon-lab | `npm ci`, `typecheck`, `build` | OK | 5 / 11 / 15 s |
| 15 | beacon-lab | `npm test` (vitest) | 59 files, 714 tests pass (see note 2) | 38 s |
| 16 | sim-lab | venv with `pip install -c constraints.txt -e ".[dev]"`, `pytest tools/sim-lab/tests -q` | 338 passed | 20 s |
| 17 | channel | `unittest discover -s channel/reference` + `run_vectors.py --check` | 20 tests OK; 31 cases ok, 0 skipped | <1 s |
| 18 | spatial | `unittest discover -s spatial/reference` + `run_vectors.py --check` | 48 tests OK; 46/46 cases (43 hand-derived, 3 reference-generated) | <1 s |
| 19 | recording | `unittest discover -s recording/conformance` + `run_conformance.py --check` | 30 tests OK; conformance check ok (37 cases listed ok) | 1 s |
| 20 | scripts/field | `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` | 487 tests OK | 9 s |
| 21 | scripts/dev | `python3 -I -m unittest discover -s scripts/dev -p 'test_*.py'` | 19 tests OK | 1 s |
| 22 | scripts/docs | `node --test scripts/docs/*.test.mjs` | 36 pass, 0 fail | 1 s |
| 23 | IndooroKit | `docker run ... swift:6.2-noble swift test` (Packages/IndooroKit) | 332 XCTest executed, 2 skipped, 0 failures | 144 s |

### Admin UI bundle (`check:bundle`, rc 0)

| Metric | Raw bytes | Budget raw | Gzip bytes | Budget gzip |
|---|---:|---:|---:|---:|
| initialJS | 399281 | 425814 | 117836 | 125550 |
| totalJS | 634045 | 635000 | 201380 | 202000 |
| css | 93831 | 94019 | 14240 | 15448 |

totalJS is 955 bytes raw (0.15 %) and 620 bytes gzip below budget; css is 188 bytes raw below. The next admin-ui change that adds any code will most likely fail `check:bundle`.

## Cross-component check: simulated recording through both readers

`simlab generate straight --seed 1 --out DIR --layout builtin:testroom` produced `straight-seed1.jsonl` (indooro-recording/3, `origin: simulated`, 4 beacons) and `straight-seed1.layout.json`.

| Reader | Command | Result |
|---|---|---|
| beacon-lab CLI | `npm run -s cli -- evaluate --recording straight-seed1.jsonl --layout straight-seed1.layout.json --origin simulated` | rc 0. `cli.resolved.origin = simulated`, `cli.resolved.simulated = true`, `hasSyntheticData = true`, warning "Synthetische Daten ...", info "Herkunft laut session-Zeile: SIMULIERT". Without `--origin` the origin is taken from the file (`originSource: file`, `simulated: true`). 0 s |
| indooro-replay | `docker run ... swift run --package-path .../IndooroKit indooro-replay straight-seed1.jsonl --layout straight-seed1.layout.json --out OUT --name smoke` | rc 0. Output "Herkunft: SIMULIERT (keine Messung)", note "SYNTHETIC (origin simulated) ...", trilateration median 0.914 m over 5 epochs with reference, 4 files written. 22 s (image and build cache warm) |

Both readers accept the sim-lab file and label it simulated. (The CLI reports "few samples" and "no reference points" warnings because the straight scenario has only 12 measurements and continuous truth; this is expected.)

## Notes

1. Backend, first run: rc 1, 1149 tests, 2 errors (`AdminProductBulkLayoutCheckOffTest`, `MobileRateLimitResourceTest`). Cause: `QuarkusBindException: Port(s) already bound: 8081`. Another process on the shared machine held the Quarkus test port. Environmental, not a product defect. Rerun once with `-Dquarkus.http.test-port=8261 -Dquarkus.http.test-ssl-port=8262`: BUILD SUCCESS, 1167 tests, 0 errors.
2. beacon-lab `npm test`, first run: 2 failed, 712 passed (`review-fixes.test.ts` "warns when the epoch cap truncates a run", `ReportPage.test.tsx` "plan page requires a note to confirm the scale"), both "Test timed out in 5000ms" while the backend build was running on the same machine. Rerun of the two files: 16 pass (1.9 s and well under 5 s). Full rerun: 714 pass in 38 s. Environmental (load), but these two tests have a 5 s timeout and take about 2 s unloaded; they are the first to flake on a busy runner.
3. Not run: macOS/Xcode build, UI tests, Playwright, `contract:parity`/`contract:breaking` (non-static, need oasdiff container and generated backend OpenAPI), admin-ui `test:coverage`, `pilot-showcase`, `swift test` of the root `IndooroNavigationCore` package (outside the requested scope).
4. Backend skipped tests (4) are the guarded integration tests that skip locally without the services; with Postgres and OpenSearch reachable and `CI=true`, the Postgres/OpenSearch tests ran and passed.
