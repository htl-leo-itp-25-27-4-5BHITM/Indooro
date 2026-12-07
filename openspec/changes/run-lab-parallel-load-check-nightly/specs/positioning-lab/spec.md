## ADDED Requirements

### Requirement: Parallel-load check runs on a schedule, not on pull requests
The workflow `.github/workflows/beacon-lab.yaml` SHALL contain a job `load` that runs `npm run test:load` in `tools/beacon-lab`. The workflow SHALL start this job on `schedule` (exactly one cron entry, daily) and on `workflow_dispatch`, and SHALL NOT start it on `pull_request` or `push`. The jobs `test` and `e2e` SHALL NOT start on `schedule` or `workflow_dispatch`. A failing run of either of the two parallel suites SHALL fail the job.

#### Scenario: Pull request does not run the load check
- **GIVEN** the workflow file `.github/workflows/beacon-lab.yaml`
- **WHEN** the test `workflowLoadCheck.test.ts` reads the `if` condition of the job `load`
- **THEN** it names `schedule` and `workflow_dispatch` and names neither `pull_request` nor `push`, and the jobs `test` and `e2e` have a condition that names `pull_request` and `push` and not `schedule`

#### Scenario: Nightly and manual start exist
- **GIVEN** the `on:` block of the workflow file
- **WHEN** the test counts its triggers
- **THEN** it has exactly one `cron` line under `schedule` and a `workflow_dispatch` entry, and the job `load` has a step with `npm run test:load` in a job with `working-directory` `tools/beacon-lab` (default of the workflow)

#### Scenario: Nightly run on a branch where a suite fails
- **GIVEN** a manual `workflow_dispatch` run of the job `load` on a branch where one of two parallel `vitest run` processes exits non-zero
- **WHEN** `scripts/test-load.mjs` finishes
- **THEN** it prints `test-load: exit codes` with the non-zero code, exits 1, and the job is red
