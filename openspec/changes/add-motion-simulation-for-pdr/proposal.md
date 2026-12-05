## Why

Audit 02 §1.5 and §9 identify simplistic synthetic walks and missing human-motion variation. EP-08 supplies walkable trajectories but its writer in planned `tools/sim-lab/indooro_sim/recording.py` emits BLE and truth only. The Swift decoder in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/NavigationReplay.swift` already handles cumulative steps and compass headings, so simulated replays can exercise these inputs using the existing recording contract. `docs/engineering/research/positioning-methods.md` §1.3 and §6 explain why indoor heading and step reliability still need field validation.

## What Changes

- Add opt-in, seeded step and heading synthesis over the EP-08 piecewise-linear walkers. Model missed steps, latency, heading bias, drift, noise and gaps using provisional assumptions.
- Write the existing `step` and `heading` lines in `indooro-recording/3`, with effective motion assumptions included in simulator provenance. Make equivalent BLE-only and motion-enabled runs reproducible for later comparisons.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `simulation-lab` (EP-08) gains opt-in synthetic motion observations. The EP-03 `recording-format` and permanent `mobile-positioning-navigation` capability retain their contracts.

## Impact

- **depends_on** EP-08, with EP-03 inherited. **Soft** EP-06 (future consumer of step/standing input), EP-09 (future benchmark use).
- **Lane** `simlab`. Serialize edits to `tools/sim-lab/indooro_sim/{scenario,recording,rng}.py` and `tools/sim-lab/scenarios/schema/indooro-sim-scenario-1.schema.json` with other simulator work. New generator lives in `tools/sim-lab/indooro_sim/motion.py`.
- **Cloud class 1.** Linux generation and format checks. No mobile code, database migration, new recording fields or product API.
- `improve-positioning-with-motion` owns the app recorder, fusion logic, flag and real-recording evidence gate. EP-06 owns the prediction hook. Adding a motion strategy or replay switch, scoring motion benefits, changing defaults, and enabling any flag are outside this change.
