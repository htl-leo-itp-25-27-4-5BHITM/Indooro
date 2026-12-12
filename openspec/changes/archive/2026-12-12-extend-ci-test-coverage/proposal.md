## Why

Several test suites exist in the repository and are red-or-green only on a developer machine, because no workflow runs them. Evidence (verified in this worktree, `grep` over `.github/workflows/*.yaml` and local runs):

- `scripts/beacon-planner/test_planner.py`, `test_units.py` (59 cases), `scripts/pilot-eval/test_*.py` (129 cases) and `scripts/pilot-data/test_csv_to_ndjson.py` (43 cases) are run by no workflow (audit `docs/engineering/audit/04-tests-ci-openspec.md` section 2, rows "not in CI"; section 2 notes). `spatial-model.yaml` only watches `scripts/beacon-planner/layout.py` and runs only `spatial/reference`.
- The beacon-planner suite is **already red** on this branch: 6 failures and 4 errors, all `FileNotFoundError` for `swift/indooro-EinkaeuferFinal/indooroApp/Resources/layout-demosupermarkt.json` (`test_planner.py` line 23). The demo layout now lives at `swift/indooro-EinkaeuferFinal/Fixtures/Layouts/layout-demosupermarkt.json`. With only that path changed, all 28 cases of `test_planner.py` pass. This is the typical result of a suite that no CI job runs.
- The legacy admin Node tests (`backend/indooro_server/src/test/js/*.test.mjs`, root `npm run admin:test`, 10 files, 65 cases) and the root Playwright smoke suite (`playwright.config.mjs`, `backend/indooro_server/src/test/playwright/*.spec.mjs`, 7 specs) are run by no workflow. `backend-test` in `ci.yaml` runs the admin-ui and pilot-showcase unit tests, not these.
- There is no coverage report in CI at all. JaCoCo is configured (`backend/indooro_server/pom.xml`, spec `backend-test-coverage-reporting`) and `mvn -B verify` writes `target/site/jacoco/`, but `ci.yaml` never uploads it. No JavaScript, TypeScript or Python coverage exists.
- Nothing stops the next suite from being forgotten in the same way: there is no list of "test suite -> CI job".

## What Changes

- New workflow `.github/workflows/extra-tests.yaml` with three jobs: `python-scripts` (beacon-planner, pilot-eval, pilot-data; pilot-eval and pilot-data under `coverage`, beacon-planner as plain `unittest` because its module `scripts/beacon-planner/coverage.py` shadows the PyPI package `coverage`), `legacy-admin-node` (`admin:lint`, `admin:test` with Node coverage; plus `admin:smoke` in Chromium if it runs green on Linux, see design) and `test-inventory` (the check below). Triggers like `spatial-model.yaml`: pull requests to `main` and `eng/integration`, push to `main`, with path filters.
- Fix of the drifted fixture path in `scripts/beacon-planner/test_planner.py` (test-only change; the suite must pass, not be skipped).
- New inventory file `.github/test-inventory.json` plus checker `scripts/ci/check_test_inventory.py` (Python standard library, own unit tests): every committed test file must belong to a suite that names its workflow and command, or be listed as exempt with a reason; every named command must occur in its workflow file; no stale entry.
- Coverage reports, informational only, uploaded as artifacts and summarised in the job summary: backend JaCoCo (new upload step in `ci.yaml` `backend-test`), Node built-in coverage for the `node --test` suites (admin-ui, legacy admin, contract), `@vitest/coverage-v8` for `pilot-showcase` and `tools/beacon-lab` (vitest suites), `coverage.py` for `pilot-eval` and `pilot-data` (not `beacon-planner`, see design decision 2).
- No threshold, no `continue-on-error`, no removed or loosened step in any existing workflow.

## Capabilities

### New Capabilities

- `ci-test-gates`: which test suites must run in CI, how the list is enforced, how coverage reports are produced and that they never gate.

### Modified Capabilities

- None. `backend-test-coverage-reporting` stays as is; the change only uploads the report it already defines.

## Impact

- Files: new `.github/workflows/extra-tests.yaml`, `.github/test-inventory.json`, `scripts/ci/check_test_inventory.py`, `scripts/ci/test_check_test_inventory.py`; edits in `.github/workflows/ci.yaml` (upload steps only), `.github/workflows/beacon-lab.yaml` (coverage step), `scripts/beacon-planner/test_planner.py` (path constant `DEMO`; `ROOM` still exists), `admin-ui/package.json`, `pilot-showcase/package.json`, `tools/beacon-lab/package.json` and their lockfiles (new script `test:coverage`; vitest packages get one pinned devDependency), root `package.json` (script `admin:test:coverage`), one line in `docs/engineering/FACTS.md` (CI list). The audit file stays a snapshot and is not edited.
- API, database, Flyway, contract: none.
- Dependencies by EP id: none hard. Soft: EP-61 (benchmark regression gate) and EP-67 (contract compatibility check) also edit `ci.yaml` or workflows; they share lane `ci` and are implemented one after another.
- Shared files that can conflict: `.github/workflows/ci.yaml`, `admin-ui/package.json` (EP-55, EP-56 may add scripts), `tools/beacon-lab/package.json`. Edits here are small and additive.
- New dependencies: `@vitest/coverage-v8@3.2.4` (MIT, exact version equal to the installed `vitest` of `pilot-showcase`; `tools/beacon-lab` uses `^3.2.4`, the resolved version is checked in task 0), `coverage==7.6.10` (Apache-2.0, installed only in CI with `pip`). Both are dev/CI only, free, no account.
- Cloud class: 1 (every command runs on Linux; the first run of the new workflow happens on GitHub and is tagged `(Mensch: ...)`).
- Not in the change: coverage thresholds or any coverage gate; Swift coverage (`swift test --enable-code-coverage` is a follow-up); backend `*IT.java` classes (the pom has no failsafe plugin, see open question 2); `indooro-motion` and `indooro-ad-v2` film projects; `api-tests/httpyac` (needs a live backend and secrets); the macOS iOS jobs; changing the PR branch filter of `ci.yaml` and `beacon-lab.yaml` to include `eng/integration` (open question 1); new tests for uncovered code.
