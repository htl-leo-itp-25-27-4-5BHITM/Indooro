## Why

Audit 02 §1, §5 and §9 (four divergent generators) identify conflicting propagation defaults in `tools/beacon-lab/src/data/synthetic.ts`, `tools/beacon-lab/src/planning/simulate.ts`, `scripts/field/make_synthetic_{walk,recordings}.py` and the historical inverse-distance demo `Beacons/test_distance.js`. EP-08 establishes the maintained packet simulator in `tools/sim-lab/indooro_sim/signal.py`. A shared, executable channel contract can align new generator defaults while preserving the browser lab's lightweight offline workflows.

## What Changes

- Publish one versioned JSON parameter registry with EP-08's values, ranges and evidence classes. Package it with Python and import the same source into the TypeScript build.
- Share the deterministic log-distance and receiver-sensitivity contract through checked-in numerical vectors. The two browser generators use documented reductions of the Python channel.
- Mark the field generators as fixture and rehearsal tools, and the Node script as a historical distance demo. Preserve existing invocation and fixture behaviour.

## Capabilities

### New Capabilities

- `ble-channel-model` defines the normative synthetic channel parameters, common kernel, consumer profiles and conformance.

### Modified Capabilities

- `simulation-lab` (EP-08) and `positioning-lab` (`add-positioning-lab`) consume the contract. Their requirements for provenance, determinism and offline operation continue to apply. The permanent `beacon-placement-planning` capability covers the geometric planner and editor overlay outside this scope.

## Impact

- **depends_on** EP-08. **Soft** EP-09 (benchmark identity coordination), EP-11 (lab workflow and CI coordination).
- **Lane** `simlab` with `beaconlab` coordination. Serialize edits to `tools/sim-lab/indooro_sim/{params,signal}.py`, package configuration, MODEL.md and parameter tests, and `tools/beacon-lab/{vite.config.ts,src/data/synthetic.ts,src/planning/simulate.ts}` plus the Lab workflow.
- **Cloud class 1.** Python and TypeScript tooling only, with no runtime service, database migration or product API change.
- EP-17 owns headless plan evaluation, outage robustness maps and coverage evidence. EP-25 covers channel defaults used by the browser preview and EP-08 generator. Full Python packet-model parity in the browser, estimator calibration, readiness rules, new physical assumptions, fixture regeneration and rewriting historical results are outside this change.
