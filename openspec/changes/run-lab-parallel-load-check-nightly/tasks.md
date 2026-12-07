## 0. Preconditions

- [ ] 0.1 Confirm the merged state: `git log --oneline origin/eng/integration | grep EP-103` and `ls tools/beacon-lab/scripts/test-load.mjs`.
- [ ] 0.2 `grep -rn "test:load" .github` finds nothing (start state); `gh api repos/htl-leo-itp-25-27-4-5bhitm/indooro -q .private` gives `false` (quote it in the PR).

## 1. Test first

- [ ] 1.1 Create `tools/beacon-lab/src/test/workflowLoadCheck.test.ts`: read `../../.github/workflows/beacon-lab.yaml` with `node:fs` (path from `import.meta.url`), cut it into `on:` block and jobs by indentation, and assert the three scenarios of the spec (triggers, `if` rules, `npm run test:load`). Read only the `if:` line of each job and the `cron:` lines under `schedule:`; ignore comment lines; do not pin the cron value, the runner or step order (not brittle). Mutation check: a copy of the text with `pull_request` added to the `load` condition makes the check function return a failure.
- [ ] 1.2 Run `cd tools/beacon-lab && npx vitest run src/test/workflowLoadCheck.test.ts` and see it red on the current file.

## 2. Workflow

- [ ] 2.1 In `.github/workflows/beacon-lab.yaml`: add `schedule: - cron: '37 3 * * *'` and `workflow_dispatch:` to `on:`; keep the `pull_request` and `push` filters unchanged.
- [ ] 2.2 Add `if: github.event_name == 'pull_request' || github.event_name == 'push'` to `test` and `e2e`.
- [ ] 2.3 Add the job `load` (`if: github.event_name == 'schedule' || github.event_name == 'workflow_dispatch'`, `runs-on: ubuntu-24.04`, `timeout-minutes: 20`, checkout, setup-node as in `test`, `npm ci --no-audit --no-fund`, `npm run test:load`).
- [ ] 2.4 Split the concurrency group as in design decision 5.
- [ ] 2.5 Add a German comment above `on:` in the style of the file: the load job runs nightly and on demand, not on pull requests.

## 3. Verify

- [ ] 3.1 `cd tools/beacon-lab && npx vitest run src/test/workflowLoadCheck.test.ts` green; `npm test` green.
- [ ] 3.2 Run `cd tools/beacon-lab && npm run test:load` directly on Linux and quote both exit codes and the duration (this proves the script, not the workflow job).
- [ ] 3.2a (Mensch: after promotion to `main`, start `beacon-lab.yaml` once with `gh workflow run beacon-lab.yaml --ref <branch or main>` or the UI; `main` must contain the `workflow_dispatch` trigger first. Quote run number, conclusion and job duration, and later check that a `schedule` run appears the next day.)
- [ ] 3.2b The PR shows that the pull request run of `beacon-lab.yaml` still has the jobs `test` and `e2e` with unchanged names and green or the same result as before, and no `load` job.
- [ ] 3.3 Update `tools/beacon-lab/docs/TESTING.md` row `npm run test:load`: runs nightly and on demand in `beacon-lab.yaml`, not on pull requests; quote the duration measured in 3.2 (direct run) and say that the job duration is not yet measured until 3.2a is done.
- [ ] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate run-lab-parallel-load-check-nightly --strict` and `validate --all --strict` pass.
- [ ] 3.5 State the daily run count added (1) in the PR. The scenario "Nightly run on a branch where a suite fails" and the first scheduled run are not proven in the cloud before 3.2a; say so in the PR body.
