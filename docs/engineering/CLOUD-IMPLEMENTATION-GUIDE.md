# Cloud implementation guide (start here)

> **2026-12-12: historical.** The cloud routine ended on 2026-12-08. Do not start from this file; start from `AGENTS.md`.

You are a coding agent in a fresh Linux session. You implement **one** OpenSpec change of the Indooro Engineering
Program. This file is everything you need to start. Read it fully, then read only the files of your change.

## 1. What this program is

Indooro guides shoppers through a supermarket (iOS app, Quarkus backend, React admin UI, BLE beacons). Three
programs share one architecture: **A** positioning, **B** simulation and research lab, **C** store digitalisation.
The problem analysis and the decisions are done. Do not redo them.

| Need | File |
|---|---|
| Your work | `openspec/changes/<change-id>/` : `proposal.md`, `design.md`, `specs/**/spec.md`, `tasks.md` |
| Scope of every change, cloud class | `docs/engineering/CHANGE-BACKLOG.md`, `docs/engineering/backlog.yaml` |
| Order, lanes, merge policy | `docs/engineering/IMPLEMENTATION-ROADMAP.md` |
| Decisions (final) | `docs/engineering/ARCHITECTURE-DECISIONS.md` |
| Verified facts, paths | `docs/engineering/FACTS.md` |
| Evidence, only when a task refers to it | `docs/engineering/audit/*.md`, `docs/engineering/research/**` |

## 1b. Branch model

Base branch for all program work is **`eng/integration`**, not `main`. Work branches `eng/<change-id>` start
from it and their PRs target it. "merged" below means merged into `eng/integration`. Only humans bring
`eng/integration` to `main`. The scheduled autonomous routine follows `CLOUD-ROUTINE.md` in addition to this guide.
Path-filtered CI workflows run for PRs against `eng/integration` (measured 2026-12-05). The backend workflow
`ci.yaml` did not until PR #409; until that PR is merged, run `mvn -B verify` yourself for backend changes and paste
the result into the PR. The macOS job runs only on non-draft PRs. Also run `npm run contract:parity` before a
backend or contract change is merged.

## 2. Pick a change

1. You were given a change id: use it. Otherwise open `backlog.yaml` and take the first change with
   `status: ready` or `ready-after-deps` whose `depends_on` are all `merged` and whose lane has no change `in-progress`.
2. Check that nobody works on it: `git ls-remote --heads origin "eng/<change-id>"` and
   `gh pr list --search "eng/<change-id> in:head"`. If a branch exists, continue it (section 6); do not start a
   second one.
3. `status: blocked-team` means a human decision is missing. Do not implement it.

## 3. Start

```bash
git fetch origin
git switch -c eng/<change-id> origin/eng/integration      # or: git switch eng/<change-id> && git pull --rebase
npx -y @fission-ai/openspec@1.3.1 show <change-id>
```

Run section "0. Preconditions" of your `tasks.md` first. If a precondition fails, stop and report (section 7).
Then set `status: in-progress` for your change in `backlog.yaml`, commit, push, open a **draft** PR at once.

## 4. Work rules

- Work through `tasks.md` in order. Tick a task (`- [x]`) in the same commit that completes it.
- Small commits, one logical step each, pushed often. Message style: `feat(scope): …`, `fix(scope): …`,
  `test(scope): …`, `docs(scope): …`.
- Every commit message ends with the trailer
  `Co-Authored-By: Erik Bergi <155442809+bico37@users.noreply.github.com>` (in addition to the model trailer).
  The routine installs a `commit-msg` hook for this (`CLOUD-ROUTINE.md` section 1); check with
  `git log -1 --format=%B`. Never rewrite existing commits to add it.
- Tests first where the tasks say so. Never weaken or delete an existing test to get green. If an existing test
  is wrong, say so in the PR and fix the test with a reason.
- Stay inside the scope of your change. Something else is broken: note it in the PR under "Found, not fixed".
- Do not change requirements silently. The spec is wrong or impossible: write the problem in the PR, propose the
  spec edit as a separate commit `docs(openspec): …`, and continue with the parts that are not affected.
- Skip tasks tagged `(Lokal: macOS/Xcode)`, `(Gerät: iPhone + Beacons)`, `(Mensch: …)`. Leave them unticked and
  list them in the PR.
- Project documentation and code comments in English, UI strings German (see existing files nearby).
- Data honesty: results from the simulator are labelled `simulated`, from public datasets `external`. Only data
  recorded by the team with real devices is `measured`. Never write a simulated or external number into a
  document as a measurement. Never invent measurements, sites or test persons.

## 5. Commands

| Component | Directory | Commands |
|---|---|---|
| OpenSpec | repository root | `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` |
| Backend (Quarkus, Java) | `backend/indooro_server` | `mvn -B verify` (needs Docker for dev services; CI uses an OpenSearch service container) |
| Admin UI | `admin-ui` | `npm ci --no-audit --no-fund`, `npm run typecheck`, `npm run lint`, `npm test`, `npm run build` |
| Positioning Lab | `tools/beacon-lab` | `npm ci --no-audit --no-fund`, `npm run typecheck`, `npm test`, `npm run build` |
| Field scripts | repository root | `python3 -I -m unittest discover -s scripts/field -p 'test_*.py'` |
| Simulation lab | `tools/sim-lab` | until EP-08 lands: `python -m venv .venv && .venv/bin/pip install numpy scipy matplotlib`; afterwards as its README says |
| API contract | repository root | `npm ci --no-audit --no-fund`, `npm run contract:lint`, `npm run contract:test`, `npm run contract:types:check`, `npm run contract:mobile:check` |
| Swift packages | `swift/indooro-EinkaeuferFinal/Packages/IndooroKit` and `swift/indooro-EinkaeuferFinal` | `swift build`, `swift test`. **On Linux this works only after `port-navigation-core-to-linux` is merged.** Before that, Swift changes are verified by the macOS job of `.github/workflows/ios.yaml` on your PR. |

Prerequisites the CI uses: JDK 21, Node version from `.nvmrc`, Python 3.11+ (research scripts need numpy, scipy,
matplotlib >= 3.9, pandas), Chromium with OS dependencies for Playwright (`npx playwright install --with-deps
chromium`), an OpenSearch service for the backend parity tests (see `.github/workflows/ci.yaml`). If a
prerequisite cannot be installed in your session, run what is possible, and list the commands you could not run
in the PR under "Verification".

The iOS app itself (Xcode project, SwiftUI, CoreLocation, CoreBluetooth) cannot be built on Linux. Platform
code you change is unverified until a human runs the macOS build: tag such tasks `(Lokal: macOS/Xcode)`, keep
the edit minimal and say so in the PR.

## 6. Resume an interrupted change

1. `git switch eng/<change-id> && git pull --rebase`.
2. Read the PR description (status note) and the unticked tasks. The ticked tasks are done; verify the last ticked
   one by running its test.
3. `git log --oneline origin/eng/integration..HEAD` shows what exists. Continue with the first unticked cloud task.
4. `eng/integration` moved: merge it into your branch (`git merge origin/eng/integration`), resolve, run the
   tests. No rebase of pushed branches, no force-push.

## 7. Progress and hand-over

Keep the PR description current. It is the hand-over document. Fixed sections:

```
## Status            (in progress | ready for review | blocked)
## Done              (task numbers)
## Open in cloud     (task numbers, next step in one sentence)
## Open local/device/human   (task numbers with tag)
## Verification      (commands run and result, CI links)
## Deviations from spec/design   (what, why)
## Found, not fixed
## Questions for the team
```

When all cloud tasks are done: run every command your `tasks.md` lists under verification, set the PR to "ready
for review", set `status: review` in `backlog.yaml`. Blocked: write the blocker under "Status" and "Questions",
set nothing to done that is not done, and stop.

## 8. Forbidden

- Push or merge to `main`; enable auto-merge; force-push; delete or overwrite branches of others; `git reset
  --hard` on shared branches; rewriting published history.
- Production deployments, changes to live infrastructure, real Kubernetes or database targets.
- Secrets: never read, print, commit or transmit `.env` files, keys, tokens, credentials.
- Paid external services or new paid APIs. New dependencies only when the design names them; pin versions.
- Committing external datasets or anything under `research-data/` (ignored on purpose; licences in each
  `SOURCE.md`).
- Editing other OpenSpec changes than your own, except ticking nothing and changing nothing in them.
- Declaring field, device or beacon tasks done.

## 9. Definition of done (every change)

1. Every requirement scenario of the delta specs is covered by an automated test or by a task that is explicitly
   tagged local/device/human.
2. All cloud tasks ticked; the tagged ones listed in the PR.
3. Component tests, `openspec validate --all --strict` and CI green (macOS job included when Swift changed).
4. Documentation named in the tasks updated.
5. No behaviour change outside the specs of the change.
6. PR description complete (section 7); independent review requested.
