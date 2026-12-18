## Context

Verified state (this worktree, branch from `eng/integration`):

- Workflows: `ci.yaml` (PR to `main`/`master`; per-area jobs behind `dorny/paths-filter`), `beacon-lab.yaml` (PR to `main`, `master`, `pilot/first-store`), `field-tools.yaml`, `spatial-model.yaml` (PR to `main`, `eng/integration`), `swift-linux.yaml`, `ios.yaml`, `ios-a11y-audit.yaml`, `visual-baselines.yaml` (manual).
- Node 22.23.3 pinned in `admin-ui/.nvmrc` and `pilot-showcase/.nvmrc`; `tools/beacon-lab` has no `.nvmrc` (its job uses its own `setup-node` step). Local Node here is 22.23.5.
- `admin-ui` unit tests: `node --import tsx --test src/api/*.test.ts src/*.test.ts src/editor/*.test.ts`. `pilot-showcase` and `tools/beacon-lab`: `vitest run` (vitest 3.2.4 and `^3.2.4`).
- Legacy admin tests need the root `npm ci` (`ajv` is a root devDependency); without it `admin-smoke-contract.test.mjs` fails with `ERR_MODULE_NOT_FOUND` (observed). The other 9 files pass without install.
- Backend: JaCoCo with `quarkus-jacoco` and the Maven plugin, report location `target/site/jacoco` (`application.properties` line `%test.quarkus.jacoco.report-location`), HTML and XML.

## Goals / Non-Goals

Goals: every suite that can run on a Linux runner without secrets runs in CI; the list is machine-checked so a new suite cannot be forgotten silently; coverage reports exist for the four tool families (JaCoCo, node:test, vitest, coverage.py); no gate is weakened.

Non-goals: coverage thresholds; new tests for untested code; Swift coverage; changing triggers of existing workflows; fixing product code.

## Decisions

### 1. One new workflow, existing ones only get additive steps

New `extra-tests.yaml` instead of more jobs in `ci.yaml`. Reason: `ci.yaml` is the deploy-image workflow ("Build and Push Backend"), triggers only on `main`/`master`, and is the file other `ci`-lane changes edit (EP-61, EP-67). A separate file cannot change what gates the image build. Alternative rejected: add the jobs to `ci.yaml` (merge conflicts, and a failing script test would sit next to the image build job's `needs`).

Triggers (same pattern as `spatial-model.yaml`): `pull_request` branches `main`, `eng/integration`; `push` branch `main`; `paths` = the union of the watched directories plus the workflow file itself; `concurrency` group per ref with cancel-in-progress for PRs only; `permissions: contents: read`.

### 2. Python suites: one matrix job, `coverage run` around `unittest`

Matrix entries (`name`, `dir`, `cov`): `beacon-planner` (`cov: false`), `pilot-eval` and `pilot-data` (`cov: true`). Steps: `actions/checkout@v4`, `actions/setup-python@v5` (3.12, like `field-tools.yaml`), `python3 -m pip install coverage==7.6.10`, then

`python3 -m coverage run --branch --source=<dir> -m unittest discover -s <dir> -p 'test_*.py'` followed by `python3 -m coverage report --skip-empty` into `$GITHUB_STEP_SUMMARY` and `coverage xml` as artifact.

The Python jobs of the other workflows call `python3 -I -m unittest ...`. Whether `-I` works together with `coverage run` and a pip-installed `coverage` (setup-python installs into the interpreter's own site-packages, which `-I` keeps) is checked in task 0.5; `-I` is used when it works. The tests' own `sys.path` handling stays as is (`test_planner.py` inserts the planner directory itself).

`beacon-planner` runs without coverage.py: `scripts/beacon-planner/coverage.py` is a local module imported as `from coverage import ...` (`selection.py`, `test_planner.py`, `test_units.py`), and with the PyPI package `coverage` installed the first `import coverage` resolves to the package and the suite fails with `ImportError: cannot import name 'build_cover' from 'coverage'` (reproduced with `coverage==7.6.10`). Its entry runs `python3 -I -m unittest discover -s scripts/beacon-planner -p 'test_*.py'` and has no report; renaming the module is a production-code change outside this change (open question 6).

A failing test fails the job: `coverage run` returns the exit code of `unittest`. Report steps run `if: always()` and are the only place where `if: always()` is used.

### 3. Beacon-planner fixture path

`test_planner.py` line 23 `DEMO` points to a removed location. Change to `swift/indooro-EinkaeuferFinal/Fixtures/Layouts/layout-demosupermarkt.json` (exists; verified that all 28 cases of `test_planner.py` pass with it). `ROOM` (`indooroApp/Resources/layout.json`) still exists and stays. Alternative rejected: skip the demo tests when the file is missing (that hides the same drift again). The test additionally asserts at import time that both files exist so a future move fails with a clear message instead of ten tracebacks.

### 4. Legacy admin: Node tests in CI, smoke suite conditional

Job `legacy-admin-node` on `ubuntu-24.04` (Chromium baseline of the other browser jobs): setup-node with `node-version-file: admin-ui/.nvmrc`, root `npm ci --no-audit --no-fund`, `npm run admin:build` (lint plus asset check, both already defined), `npm run admin:test:coverage` (new script: `node --test --experimental-test-coverage backend/indooro_server/src/test/js/*.test.mjs`). The smoke suite (`npm run admin:smoke`, Playwright, `scripts/serve-admin-smoke.mjs` on port 4177) runs as a second step after `npx playwright install --with-deps chromium`. Task 0.6 runs it locally first. If it is red on Linux for reasons in product code, the step is not added; the failing specs go to the PR text as "found, not fixed" and the inventory lists the smoke directory as exempt with that reason. Red suites are never silenced inside the workflow (no `continue-on-error`, no `|| true`).

### 5. Test inventory (the guard against the next forgotten suite)

`.github/test-inventory.json`:

```json
{
  "version": 1,
  "suites": [
    {"id": "beacon-planner", "prefix": "scripts/beacon-planner/",
     "workflow": ".github/workflows/extra-tests.yaml",
     "command": "unittest discover -s scripts/beacon-planner"}
  ],
  "exempt": [
    {"prefix": "Beacons/", "reason": "Manual hardware logger scripts (BLE scanner), not automated tests."}
  ]
}
```

Test file definition (regular expressions on `git ls-files` output): `(^|/)test_[^/]*\.py$`, `\.(test|spec)\.(ts|tsx|js|mjs)$`, `src/test/java/.*(Test|IT)\.java$`, `[^/]*Tests\.swift$`. Helpers without these names are not test files.

Checker rules, each with a distinct error message and exit code 1:

1. Every test file has exactly one longest matching `prefix` among `suites` and `exempt`; no match is an error naming the file.
2. Every suite `command` occurs literally in its `workflow` file; missing workflow file or command is an error.
3. Every `prefix` of a suite or exempt entry matches at least one test file (no stale entries).
4. Every exempt entry has a non-empty `reason` of at least 20 characters.

Deterministic, no network, standard library, reads the file list with `git ls-files -z` (the CI checkout has full file list). The job needs only checkout and Python.

The check is a literal substring match on purpose: it proves that the command text is in the workflow, not that the job is reachable (path filters, `if:` conditions). Stronger checks (parsing the workflow graph) were rejected as brittle. Open question 4 names the residual risk.

### 6. Coverage reports (informational)

| Family | Command | Output | Where |
|---|---|---|---|
| JaCoCo (backend) | none new; existing `mvn -B verify` | `backend/indooro_server/target/site/jacoco/` | `ci.yaml` `backend-test`: new step `actions/upload-artifact@v4` `if: always()`, `if-no-files-found: warn`, name `backend-jacoco` |
| node:test (admin-ui) | new script `test:coverage` = `node --import tsx --test --experimental-test-coverage --test-reporter=spec --test-reporter-destination=stdout --test-reporter=lcov --test-reporter-destination=coverage/lcov.info src/api/*.test.ts src/*.test.ts src/editor/*.test.ts` | text table on stdout, `admin-ui/coverage/lcov.info` | `ci.yaml` `backend-test`: the existing `npm test` step stays unchanged; a second step runs `npm run test:coverage` after it |
| node:test (legacy admin) | root `admin:test:coverage` | same | `extra-tests.yaml` |
| vitest (pilot-showcase, beacon-lab) | new script `test:coverage` = `vitest run --coverage --coverage.reporter=text-summary --coverage.reporter=lcov --coverage.reportsDirectory=coverage` | `coverage/` | `ci.yaml` `backend-test` (pilot-showcase) and `beacon-lab.yaml` (beacon-lab), second step after the unchanged `npm test` |
| coverage.py | decision 2 | step summary, `coverage.xml` | `extra-tests.yaml` |

Running the suites twice (plain and with coverage) costs seconds for these unit suites and keeps every existing gate step byte-identical, which makes "no weakened gate" reviewable by diff. Alternative rejected: replace `npm test` by the coverage script (one run, but changes the gate command).

All uploads use `actions/upload-artifact@v4` (already used in `ci.yaml`) with `retention-days: 14`. Coverage steps are never `required` for anything else.

`node --experimental-test-coverage` prints an experimental warning in Node 22; acceptable for an informational report. `--test-reporter` multi-destination syntax is verified in task 0.4 before use; if it differs on 22.23, the lcov file is dropped and the text table stays.

### 7. Error cases

- Inventory check on a shallow checkout: `actions/checkout@v4` default depth 1 still lists all files via `git ls-files`.
- A test file in a directory with a longer exempt prefix inside a suite prefix (e.g. exempt `scripts/ops/full_run/` inside suite `scripts/ops/`): longest prefix wins, so the exemption applies.
- `coverage` not installed (pip failure): the step fails and so does the job; there is no fallback to uncovered `unittest`, because two code paths would hide a broken install.
- vitest coverage provider mismatch: `@vitest/coverage-v8` must equal the installed `vitest` version; task 0.3 checks the resolved version in each lockfile.

## Risks / Trade-offs

- New jobs can turn red the day they are added (the beacon-planner suite was red; the smoke suite may be). Mitigation: preconditions run every command locally first and the PR lists what was fixed (test paths only) and what was found and not fixed.
- Runner time: three small Python jobs and one Node job, each under two minutes; no service containers.
- `@vitest/coverage-v8` adds a devDependency and lockfile churn in two projects; free (MIT), no account.
- Substring check can pass while a job never runs (path filter). Accepted, see decision 5.

## Migration

None. No data, no runtime change. Branch protection rules (which checks are "required") live in GitHub settings and are a team task (open question 3).

## Open questions for the team

1. Should `ci.yaml` and `beacon-lab.yaml` also run on pull requests to `eng/integration` (today only `spatial-model.yaml` does; audit 04 section 1 notes the same gap for `pilot/first-store`)? This change does not touch the triggers.
2. Backend `*IT.java` classes (`UnderlayPostgresIT`, `StoreOnboardingFullRunIT`) do not run because the pom has no failsafe plugin and they need PostgreSQL. Add a PostgreSQL service container job, or keep them manual? Not decided here.
3. Which of the new jobs (`python-scripts`, `legacy-admin-node`, `test-inventory`) become required status checks in branch protection?
4. Should the inventory checker later also verify that a suite's job is reachable for the paths it watches (path filter vs. suite prefix)?
5. `indooro-motion` has one unit test (`npm run routes:test`) in a Remotion film project with a large install. Exempt it (current plan) or run it?
6. Rename `scripts/beacon-planner/coverage.py` (for example to `cover.py`) so that coverage.py can measure the planner? Not done here; the planner gets no coverage report until then.
