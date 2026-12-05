# Engineering Program: working status

Updated: 2026-12-05. Branch `docs/engineering-program`, base `origin/main` `61a3ab4d`.
A new session continues from this file. Entry for implementers: `CLOUD-IMPLEMENTATION-GUIDE.md`.

## Done
- Audits: `audit/01`–`04` (iOS positioning, lab and field tools, backend and digitalisation, tests/CI/OpenSpec).
- Research: `research/positioning-methods.md`, `ble-signal-literature.md`, `ble-datasets.md`.
- Beacon signal research: prototype `tools/sim-lab`, experiments, `research/beacon-signal/{PARAMETERS,RESULTS}.md`, figures, raw JSON.
- Sprint interim report (German): `SPRINT-BEACON-RESULTS.md`.
- Decisions: `ARCHITECTURE-DECISIONS.md` (AD-1 … AD-12).
- Backlog: `CHANGE-BACKLOG.md`, `backlog.yaml`, `IMPLEMENTATION-ROADMAP.md`.
- 18 OpenSpec changes under `openspec/changes/` (ids in `backlog.yaml`), validated strict.
- Independent review: `REVIEW.md`.

## Not done / open
- No implementation of the 18 changes (by design; cloud sessions do that).
- No own physical measurement. Protocol is in `SPRINT-BEACON-RESULTS.md` section 10.
- Team decisions TD-1 … TD-5 (`backlog.yaml`).
- External datasets are local only (`research-data/`, ignored by git). Re-download: `research/ble-datasets.md`.

## How to continue
- Orchestrate implementation: `IMPLEMENTATION-ROADMAP.md` (waves, lanes, first sessions).
- Change a decision: edit `ARCHITECTURE-DECISIONS.md` first, then the affected changes, then validate.
