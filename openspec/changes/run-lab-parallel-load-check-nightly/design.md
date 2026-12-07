## Context

`beacon-lab.yaml` has two jobs (`test`, `e2e`), triggered by `pull_request` and `push` with path filters, concurrency group `beacon-lab-${{ github.ref }}` with `cancel-in-progress: true`. Other workflows already use the same pattern: `ios-a11y-audit.yaml` (`schedule` at 02:30, `workflow_dispatch` with a `ref` input), `benchmark.yaml` (02:17), `plan-eval.yaml` (02:47, jobs selected by `if: github.event_name == ...`).

## Goals / Non-goals

- Goal: an automatic daily check of the EP-103 scenario, a manual trigger, and no cost on pull requests.
- Non-goal: more tests, a fix of any flake, a pull request check, notifications.

## Decisions

1. **Same file, new job.** A new file would duplicate the Node setup. Alternative: new workflow `beacon-lab-load.yaml`. Rejected: the path filter and the Node setup are already in `beacon-lab.yaml`, and the `plan-eval.yaml` precedent uses one file with `if` per event.
2. **Cron `37 3 * * *`** (03:37 UTC). The existing nightly jobs start at 02:17, 02:30 and 02:47; a different minute avoids a start at the same time on the shared runner pool. The value is a choice, not a measurement.
3. **Job `load` runs only on `schedule` and `workflow_dispatch`**; `test` and `e2e` run only on `pull_request` and `push`. Without the second rule a nightly run would repeat `test` and `e2e` (3 jobs for one check).
4. **No `paths` filter for `schedule`** (GitHub ignores it there). The `pull_request` and `push` filters stay unchanged.
5. **Concurrency group** `beacon-lab-${{ (github.event_name == 'schedule' || github.event_name == 'workflow_dispatch') && 'load-' || '' }}${{ github.ref }}`: nightly and manual runs get their own group, so a push run on the same ref neither cancels them nor is cancelled by them; pull request and push keep today's behaviour. `cancel-in-progress` stays true.
6. **Runner `ubuntu-24.04`, `timeout-minutes: 20`**, Node from `admin-ui/.nvmrc`, as `test`. The step is `npm run test:load` with no Playwright. `test:load` exits 1 if either run fails, so the job fails on any red run.
7. **Test of the workflow text** with a line reader (no YAML dependency): `on:` contains `schedule` with exactly one `cron`, and `workflow_dispatch`; the job `load` has an `if` naming `schedule` and `workflow_dispatch` and not `pull_request` or `push`; `test` and `e2e` have `if` with `pull_request` and `push` and not `schedule`; the job runs `npm run test:load`. Alternative: only a manual check. Rejected: the requirement "not on every pull request" must not depend on memory.

## Error cases and risks

- **Schedules and manual dispatch need the workflow on the default branch.** GitHub starts `schedule` only from the workflow file on the default branch (`main`), and `workflow_dispatch` only appears in the UI and accepts the REST dispatch call when the file on `main` already contains the `workflow_dispatch` trigger. `main` has the old `beacon-lab.yaml` without it. So before promotion to `main` neither the nightly nor a dispatch (not even with `ref=<branch>`) can run the job. After promotion, dispatch with `ref` can also target another branch (it runs that branch's file version). The change does not hide this with a skip step. Before promotion the cloud proves only: the Vitest test on the workflow text, that `test` and `e2e` still run on the pull request (job names unchanged, `if` is true for both events), `npm run test:load` green when run directly on Linux, and `openspec validate`.
- **Flaky red run.** A red nightly run is a signal, not a gate; nothing blocks on it. It is read, not re-run blindly (`CLOUD-ROUTINE.md` section 3c).
- **A public repository disables schedules after 60 days without repository activity.** Not a risk while commits continue; named for the team.
- Data honesty: the job's result is a CI measurement of the Lab test suite, not a claim about positioning accuracy.

## Migration

None. Removing the change removes the triggers and the `if` lines.

## Open questions for the team

1. Time of day of the cron, and whether a weekly run is enough (7 runs per week against 1 per day).
2. Who reads a red nightly run (no notification is added here).
3. Whether `npm run test:slow` joins the same job (separate idea).
