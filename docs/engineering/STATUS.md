# Engineering Program: working status

> **2026-12-12: frozen.** The engineering programme ended on 2026-12-08; this file is its last hand-off and is not updated. Current state: `AGENTS.md`, `docs/agents/STATE.md`. Since then 97 of the programme's changes were archived (`docs/agents/SPECS.md` section 2).

Updated: 2026-12-05. Branch `docs/engineering-program`, base `origin/main` `61a3ab4d`.
A new session continues from this file. Entry for implementers: `CLOUD-IMPLEMENTATION-GUIDE.md`.

## Done
- Audits: `audit/01`–`04` (iOS positioning, lab and field tools, backend and digitalisation, tests/CI/OpenSpec).
- Research: `research/positioning-methods.md`, `ble-signal-literature.md`, `ble-datasets.md`, `research/positioning-technologies-comparison.md`.
- Beacon signal research: prototype `tools/sim-lab`, experiments, `research/beacon-signal/{PARAMETERS,RESULTS}.md`, figures, raw JSON.
- Sprint interim report (German): `SPRINT-BEACON-RESULTS.md`.
- Decisions: `ARCHITECTURE-DECISIONS.md` (AD-1 … AD-12).
- Backlog: `CHANGE-BACKLOG.md`, `backlog.yaml`, `IMPLEMENTATION-ROADMAP.md`.
- 18 OpenSpec changes under `openspec/changes/` (ids in `backlog.yaml`), validated strict.
- Independent review (Codex): `review/CODEX-REVIEW-1.md`; answers: `ARCHITECTURE-DECISIONS.md` section "Amendments", `backlog.yaml` lane notes, corrected changes.

## Not done / open
- No implementation of the 18 changes (by design; cloud sessions do that).
- No own physical measurement. Protocol is in `SPRINT-BEACON-RESULTS.md` section 10.
- Team decisions TD-1 … TD-5 (`backlog.yaml`).
- External datasets are local only (`research-data/`, ignored by git). Re-download: `research/ble-datasets.md`.

## How to continue
- Orchestrate implementation: `IMPLEMENTATION-ROADMAP.md` (waves, lanes, first sessions).
- Change a decision: edit `ARCHITECTURE-DECISIONS.md` first, then the affected changes, then validate.

## Orchestration state (2026-12-05, 19:45 UTC)

This file is the orchestrator hand-off (the repository root `HANDOFF.md` belongs to the project).

- All preparation packages are finished and committed: audits, research, sprint report, decisions, backlog,
  18 OpenSpec changes (strict-valid, no task ticked), Codex review 1 and its corrections.
- Implementation is done by the autonomous cloud routine (`CLOUD-ROUTINE.md`) on branch `eng/integration`,
  every 2 hours until 2026-12-10 19:00 UTC. State of each change: `backlog.yaml` on `eng/integration`.
  Run history: `routine/LOG.md`. Throttle: `routine/CONTROL.md`.
- `docs/engineering-program` is the preparation branch; `eng/integration` was created from it and moves on.
- Nothing is merged to `main`. A human brings `eng/integration` to `main`.
