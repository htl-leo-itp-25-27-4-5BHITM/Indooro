## Why

The scenario "Two suites run at the same time" of EP-103 (`stabilize-beacon-lab-tests-under-load`, requirement "Lab test suite stays green under parallel machine load") has no automatic check. Evidence, verified 2026-12-07:

- `npm run test:load` (`tools/beacon-lab/package.json` line 19, `scripts/test-load.mjs`) starts two `vitest run` processes at once. It ran green three times by hand (EP-103 task 5.2, PR #423).
- No workflow calls it. `grep -rn "test:load" .github` finds nothing; `.github/workflows/beacon-lab.yaml` runs `npm test` once per pull request.
- `routine/SCENARIO-MATRIX.md` row `EP-103 | Lab test suite stays green under parallel machine load | Two suites run at the same time` says `partial`. This change closes that row.
- The course check of 2026-12-06 (section 3) found 3 timeouts of the 714 tests under parallel load. A second check of the suite under load protects the fix, but running it on every pull request would double the Lab test time and add jobs (course check section 5, Actions budget).

## What Changes

- `.github/workflows/beacon-lab.yaml` gets two triggers, `schedule` (one cron per day) and `workflow_dispatch`, and a new job `load` that runs `npm ci` and `npm run test:load` in `tools/beacon-lab`.
- `load` runs only for `schedule` and `workflow_dispatch`. The jobs `test` and `e2e` get `if: github.event_name == 'pull_request' || github.event_name == 'push'`, so a nightly run executes one job, not three.
- The concurrency group is split so that a nightly or manual run does not cancel (and is not cancelled by) a push run on the same ref.
- A Vitest test reads the workflow file and asserts the trigger and `if` rules, so a later edit cannot move the load job onto pull requests.
- `tools/beacon-lab/docs/TESTING.md` names the nightly job. The matrix row becomes a covered row.

## Capabilities

### Modified Capabilities

- `positioning-lab`: ADDED requirement "Parallel-load check runs on a schedule, not on pull requests" (the capability lives in unarchived changes, same situation as EP-103).

## Impact

- Files: `.github/workflows/beacon-lab.yaml`, new `tools/beacon-lab/src/test/workflowLoadCheck.test.ts`, `tools/beacon-lab/docs/TESTING.md`, `docs/engineering/routine/SCENARIO-MATRIX.md` (one row, by the matrix agent). About 100 to 150 changed lines (guess). Cloud class 1 (the Vitest test runs on Linux; the job itself can first run only after promotion to `main`, by a human-started `workflow_dispatch` (task 3.2a)).
- Depends on EP-103 (merged). No product code, no dependency, no secret.
- Shared file that can conflict: `.github/workflows/beacon-lab.yaml` (EP-84 adds a separate workflow, no overlap).
- Actions budget (limit 900 runs per 12 h, `CLOUD-ROUTINE.md` section 3e and 8 step 5): the schedule adds **1 workflow run per day** (one job; a run counts once however many jobs it has), that is 1 of 1800 allowed per day (0.06 %). It adds no run per pull request and none per commit. A manual dispatch adds one run each. The repository is public (`gh api repos/htl-leo-itp-25-27-4-5bhitm/indooro -q .private` gave `false` on 2026-12-07), so standard runners cost no minutes; the course check repeats that check. The duration of the job is measured in task 3.2, not assumed.
- Not in the change: `test:slow` (also not in a workflow, see matrix row "Slow test declares its timeout"; separate idea), running `test:load` on pull requests, retry on failure, an issue or notification bot, changing any timeout or the suite.
