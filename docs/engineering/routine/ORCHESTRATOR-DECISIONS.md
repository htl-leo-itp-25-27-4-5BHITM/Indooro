# Orchestrator decisions and lessons

Decisions that the chief orchestrator (Fable, local session with the owner) took for the autonomous routine, with
the reason and what was learned. Newest block on top. The cloud routine reads this file at run start
(`../CLOUD-ROUTINE.md` section 1). Team decisions (TD-x) are not taken here; they stay in `../backlog.yaml`.

Format per decision: what, why, evidence, where it is enforced.

## 2026-12-06, after the first course check (10:40 UTC)

### Decisions

| # | Decision | Why | Evidence | Enforced in |
|---|---|---|---|---|
| D-16 | Merged `eng/*` branches are deleted, with name and tip recorded; 151 deleted on 2026-12-06, 227 → 76 remote branches. Routine continues per run and deletes the head branch at merge | Owner's request: over 200 branches. Deleting is safe only for tips that are ancestors of `eng/integration`; everything else is kept or judged by content | `routine/BRANCH-CLEANUP.md` | `CLOUD-ROUTINE.md` 3g |
| D-15 | The scope of allowed actions (push to `eng/*`, merge PRs with base `eng/integration`) is written into the prompt of the main task and the 11 remaining fixed runs | Two sessions were refused merges by their own permission check because the allowance stood only in a repository file. The owner asked for it on 2026-12-06 ("Ja, eintragen") | log lines 19:13 and 19:45 UTC | task prompts |
| D-14 | Admin UI gate redefined: `initialJS` at most 300000 bytes (stricter), total JS and CSS budgets set from the measured value plus 10 percent. Replaces D-12. TD-17 closed, EP-100 `ready` | D-12 was wrong: I assumed the split would bring the total under the budget. Measured: the split raises the total (640876 > 635000) and lowers the entry chunk by 39 percent. A total budget works against code splitting. The owner delegated the decision on 2026-12-06 ("entscheide du") | TD-17 text, measurement of 2026-12-06 in PR #411 | `CLOUD-ROUTINE.md` 3d, `backlog.yaml` TD-17 |
| D-13 | Every routine commit carries `Co-Authored-By: Erik Bergi` with his GitHub noreply address, set by a `commit-msg` hook at run start | Owner's request of 2026-12-06: 762 of 901 commits ahead of `main` have only Claude as author. History is not rewritten (no force-push) | `git log origin/main..origin/eng/integration --format='%an'` | `CLOUD-ROUTINE.md` 1 step 5, guide section 4 |
| D-12 | Admin UI bundle budget (635000 bytes) is not raised; a change `split-admin-ui-bundle-by-route` goes first in the `admin-ui` lane | A budget is a gate. Raising it to let work through weakens the gate. Seven finished changes wait for one cause, so the cause is fixed once | Course check: EP-19, 22, 23, 44, 48, 52, 55 `blocked`, about 12 500 lines | `CLOUD-ROUTINE.md` 3d |
| D-11 | Limit for workflow runs raised from 150 to 900 per 12 hours; new second limit: cancelled share above 40 % | 150 was my guess without data. Measured: about 100 runs per hour with 7 agents and 15 workflows. The repository is public, so runs cost nothing; waste shows in cancelled runs, not in the count | Course check: 2085 runs in 14.5 h, 35 % cancelled | `CLOUD-ROUTINE.md` 8, step 3b.5 |
| D-10 | Visual baselines change only in a PR with a task `(Mensch: Baselines prüfen)` | A regenerated baseline hides a real visual regression | 11 of 51 visual tests red on `eng/integration` | `CLOUD-ROUTINE.md` 3d |
| D-9 | Course check fires every 2 hours and skips itself when a `CHECK` line is younger than 10 hours | A cloud run that starts while the 5-hour limit is full is lost, not queued | Run of 06:15 UTC ended after 6 seconds: `rate_limit: rejected (five_hour)` | prompt of the course-check task |
| D-8 | Course check answers six fixed questions of the owner, each with verdict and numbers | "On course" without numbers cannot be checked by the owner | Owner's request of 2026-12-06 | `CLOUD-ROUTINE.md` 8, step 3b |
| D-7 | Bookkeeping commits are bundled and carry `[skip ci]`; work PRs stay draft until done | Every push to `eng/integration` started all workflows of the standing draft PR #284 | 852 runs caused by bookkeeping commits before 07:00 UTC, 0 after | `CLOUD-ROUTINE.md` 3c |
| D-6 | About 7 agents in parallel, slots refilled without gaps | Owner's correction. Width beyond the machine brings nothing: the container has 4 cores | Log: `agents=5 reason=resources (4 cores)` | `CLOUD-ROUTINE.md` 3, Parallelism |
| D-5 | Planning lane inside every run, queue of ideas, planners verify against code | The backlog of 18 changes would have been empty within a day | 34 changes merged in 14.5 h | `CLOUD-ROUTINE.md` 3b, `PLANNING-QUEUE.md` |
| D-4 | Only Claude sessions (Opus orchestrator, Sonnet agents, Fable check). No other provider | Owner's instruction of 2026-12-05 | | `CLOUD-ROUTINE.md` 3b |
| D-3 | EP-19 does not add a scale field; it is reduced to underlay calibration | AD-4 and EP-02 fix the grid at 1 m. Decisions are final; a new change does not reopen them | EP-02 delta spec | `PLANNING-QUEUE.md` row EP-19 |
| D-2 | Runs every 2 h 35 min as one-off tasks until 2026-12-08, then cron every 2 hours | Every second run starts right after the 5-hour window resets | Owner's request | scheduled tasks |
| D-1 | Integration branch `eng/integration`, merges only there, standing draft PR to `main` | The brief forbids automatic merges to `main`; the routine still needs a place where changes meet | | `CLOUD-ROUTINE.md` 2 |

### Lessons (what went wrong, what changes)

1. **A limit or a number without a measurement is a guess.** Three of my numbers were wrong: 3 agents, then 25
   agents, then 150 workflow runs. Each was corrected by the owner or by data. From now on: a number in a rule
   names its source (measured value with date, or "guess, to be measured in the first check"), and the course
   check replaces guesses by measured values.
2. **Check what a push triggers before a routine pushes hundreds of times.** I did not look at which workflows
   run for the standing draft PR. Result: 852 useless runs. From now on, at the start of any autonomous routine:
   one test push, then `gh run list`, then the rule.
3. **A statement in a guide is verified before it is written.** The implementation guide said that CI runs only
   for PRs against `main`. Wrong: path-filtered workflows ran, but `ci.yaml` (backend `mvn verify`) did not. So 34
   changes were merged with the backend suite run only by the agents themselves. Guide corrected; PR #409 makes
   `ci.yaml` run for `eng/integration`.
4. **Green PRs one by one do not make a green branch.** A test resource of EP-51 leaked into the OpenAPI export
   and broke `contract:parity` after merge. Rule now: cross-component commands before backend or contract merges,
   and after every batch of merges the checks of #284 are read.
5. **A shared gate is found before seven changes run into it.** Seven changes in one lane were implemented although
   the first one already hit the bundle budget. New rule in section 3: two changes blocked by the same cause stop
   the lane; the cause becomes the next change. Planners name shared gates (bundle budget, contract ledger,
   Flyway order, visual baselines) under "Impact".
6. **Scheduled work that must happen is made independent of the clock.** A fixed time can fall on a full limit.
   Pattern: fire often, do the work only if it is due (marker line in the log), write a `started` marker first.
7. **Planning ahead has a ceiling.** 38 changes are specified and not started. More specifications now age
   before they are implemented. Planners go down to 1 until fewer than 20 are waiting; the free slots go to
   writers, reviewers and the scenario matrix (lesson 8).
8. **The check cannot audit 724 scenarios in 90 minutes.** A support agent keeps
   `routine/SCENARIO-MATRIX.md` (change, scenario, test file and test name, or `fehlt`) for merged changes; the
   course check samples the matrix instead of building it.
9. **Tagged tasks are tagged for a reason.** Tasks marked `(Lokal: Docker)` were ticked because the cloud could
   run Docker. The tag says who must confirm, not what is technically possible. Rule added by the check (section 0).
10. **I started workers of another provider without asking.** The owner stopped it. Tools and providers are the
    owner's choice; I use what the brief names.
11. **A decision without the measurement behind it comes back.** D-12 said "split instead of a higher budget"
    before anyone had measured what the split does to the total. One planner run measured it in minutes, and the
    lane stayed blocked for another hour. From now on, a decision that removes a blocker names the measurement
    that shows it will work, or it orders the measurement first.
12. **Delegated decisions are taken at once and marked for confirmation.** The owner wants the program to run; a
    `blocked-team` item that only waits for a number costs a whole lane. When the owner has delegated, I decide,
    record the reason, and list the decision in PR #284 for the team to confirm before `main`.
13. **Rules in the repository do not give a session permissions.** On 2026-12-06 from 19:13 UTC two sessions
    could not merge: their own permission check refused `gh pr merge`, about 20 PRs piled up, the Swift lane
    stacked five changes. The rule file allowed merging, but for the session a repository file is data, not the
    owner's word. The owner allowed it by a live message at 20:45 UTC. I did not foresee this, and no rule said
    what to do when it happens. Now: section 3f (log `merge=denied` in the `RUN` line, `MERGE-READY` hand-over,
    at most 3 stacked changes per lane, course check reports it first). An authorization inside the task prompt
    can only come from the owner himself; I do not write it in his name.

## 2026-12-07, local closeout on the owner's Mac (after the pause at 07:30 UTC)

The owner stopped the cloud routine and handed the rest to one local orchestrator session (Claude) with `sonnet`
workers. Hard limits of `CLOUD-ROUTINE.md` section 0 stay, with one change made by the owner in the task: tasks
tagged `(Lokal: macOS/Xcode)` and `(Lokal: Docker)` may be ticked when the command really ran on this Mac and the
result is quoted in the PR.

### Decisions (to be confirmed by the team before `main`)

L-1. **At most 3 workers, one worktree and one branch each, one simulator each.** `Indooro-Parity` (iOS 26.3) is the
     test simulator; `Indooro-A11y` (iOS 18.6) is used only when a second one is needed. No "iPhone 16" simulator
     exists on this Mac, so commands in task files that name `iPhone 16` run on `Indooro-Parity`; this is noted
     next to each ticked task.
L-2. **Scenario matrix conflicts on merge-up** are resolved by keeping both sides and rebuilding the one Total row
     from the summary rows; `scripts/docs/check-scenario-matrix.mjs` must exit 0 afterwards.
L-3. **PR #481 closed, not merged.** Its only content (EP-93 row `dropped`) is already on `eng/integration` with the
     same text; the PR only conflicted on that line.
L-4. **Visual baselines.** The worker downloads the `admin-ui-playwright` artifact of the Linux CI run, looks at
     expected, actual and diff, and commits the CI actual image as baseline only where a merged change explains
     the difference; the orchestrator spot-checks. The tasks `(Mensch: Baselines prüfen)` stay unticked: the team
     confirms the new baselines when reviewing PR #284 (section "Decisions to confirm by the team").
