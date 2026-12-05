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
- Independent review (Codex): `review/CODEX-REVIEW-1.md`; answers: `ARCHITECTURE-DECISIONS.md` section "Amendments", `backlog.yaml` lane notes, corrected changes.

## Not done / open
- No implementation of the 18 changes (by design; cloud sessions do that).
- No own physical measurement. Protocol is in `SPRINT-BEACON-RESULTS.md` section 10.
- Team decisions TD-1 … TD-5 (`backlog.yaml`).
- External datasets are local only (`research-data/`, ignored by git). Re-download: `research/ble-datasets.md`.

## How to continue
- Orchestrate implementation: `IMPLEMENTATION-ROADMAP.md` (waves, lanes, first sessions).
- Change a decision: edit `ARCHITECTURE-DECISIONS.md` first, then the affected changes, then validate.

## Orchestration state (2026-12-05, evening)

This file is the orchestrator hand-off for the program (the repository root `HANDOFF.md` belongs to the project
and is not used for this). Rules of the mission override the generic orchestrator skill: no merge to `main`, no
implementation of the changes in this session.

| Package | Worker | Writes | State |
|---|---|---|---|
| OpenSpec EP-01, 02, 03, 05 | Sonnet subagent | `openspec/changes/<id>/` | running |
| OpenSpec EP-04, 06, 07, 18 | Sonnet subagent | `openspec/changes/<id>/` | running |
| OpenSpec EP-08, 09, 10, 11, 17 | Sonnet subagent | `openspec/changes/<id>/` | running |
| OpenSpec EP-12 … 16 | Sonnet subagent | `openspec/changes/<id>/` | running |
| German sprint report | Sonnet subagent | `SPRINT-BEACON-RESULTS.md` | running |
| Independent review of decisions, research, roadmap | Codex (read-only) | scratch → `REVIEW.md` | running |

After the workers finish: orchestrator reviews each change, runs `validate --all --strict`, reconciles
dependencies with `backlog.yaml` and the roadmap, second Codex review of selected changes from an implementer's
view, fixes, commit. The sections "Done" above list the target state; items produced by running workers are not
finished until this table says so.
