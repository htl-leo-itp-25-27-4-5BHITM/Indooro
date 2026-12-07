## 0. Preconditions

- [ ] 0.1 Confirm the merged state: `git log --oneline origin/eng/integration | grep EP-103` and `ls tools/beacon-lab/scripts/test-load.mjs`.
- [ ] 0.2 `grep -rn "test:load" .github` finds nothing (start state); `gh api repos/htl-leo-itp-25-27-4-5bhitm/indooro -q .private` gives `false` (quote it in the PR).

## 1. Test first

- [ ] 1.1 Create `tools/beacon-lab/src/test/workflowLoadCheck.test.ts`: read `../../.github/workflows/beacon-lab.yaml` with `node:fs` (path from `import.meta.url`), cut it into `on:` block and jobs by indentation, and assert the three scenarios of the spec (triggers, `if` rules, `npm run test:load`). Mutation check: a copy of the text with `pull_request` added to the `load` condition makes the check function return a failure.
- [ ] 1.2 Run `cd tools/beacon-lab && npx vitest run src/test/workflowLoadCheck.test.ts` and see it red on the current file.

## 2. Workflow

- [ ] 2.1 In `.github/workflows/beacon-lab.yaml`: add `schedule: - cron: '37 3 * * *'` and `workflow_dispatch:` to `on:`; keep the `pull_request` and `push` filters unchanged.
- [ ] 2.2 Add `if: github.event_name == 'pull_request' || github.event_name == 'push'` to `test` and `e2e`.
- [ ] 2.3 Add the job `load` (`if: github.event_name == 'schedule' || github.event_name == 'workflow_dispatch'`, `runs-on: ubuntu-24.04`, `timeout-minutes: 20`, checkout, setup-node as in `test`, `npm ci --no-audit --no-fund`, `npm run test:load`).
- [ ] 2.4 Split the concurrency group as in design decision 5.
- [ ] 2.5 Add a German comment above `on:` in the style of the file: the load job runs nightly and on demand, not on pull requests.

## 3. Verify

- [ ] 3.1 `cd tools/beacon-lab && npx vitest run src/test/workflowLoadCheck.test.ts` green; `npm test` green.
- [ ] 3.2 After the PR branch is pushed, start the job once with `gh api -X POST repos/htl-leo-itp-25-27-4-5bhitm/indooro/actions/workflows/beacon-lab.yaml/dispatches -f ref=<branch>` (the workflow file must exist on the default branch for this call; if it does not, record that and leave this task open as `(Mensch: first dispatch after promotion to main)`). Quote run number, conclusion and duration of the job.
- [ ] 3.3 Update `tools/beacon-lab/docs/TESTING.md` row `npm run test:load`: runs nightly and on demand in `beacon-lab.yaml`, not on pull requests; quote the measured duration from 3.2 or say not yet measured.
- [ ] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate run-lab-parallel-load-check-nightly --strict` and `validate --all --strict` pass.
- [ ] 3.5 In the PR: list pull request runs of `beacon-lab.yaml` for the branch and show that the job `load` is skipped or absent there; state the daily run count added (1).
