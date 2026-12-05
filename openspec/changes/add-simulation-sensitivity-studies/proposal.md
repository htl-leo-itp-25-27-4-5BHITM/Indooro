## Why

Audit 02 §5 and §9 identify browser-only previews and the lack of a reproducible headless evaluation path on the real positioning pipeline. The limits in `docs/engineering/research/beacon-signal/RESULTS.md` §3 include fixed shadowing decorrelation and a device offset tested in only one direction. EP-09 supplies blind Swift replay and comparable AD-1 metrics. A declared study can isolate how those metrics react to changes in the simulated world.

## What Changes

- Add `simlab study` with a versioned JSON manifest, fixed paired seeds, and one-factor sweeps for path-loss exponent, shadowing sigma, shadowing correlation length, spacing, receiver gain offset, beacon outage and advertising interval.
- Run each level through the EP-09 generation, blind replay, metric and summary path. Emit origin-labelled JSON, CSV, SVG figures and Markdown.
- Check the checked-in study using a deterministic stub-replay regression fixture in the sim-lab test suite. Keep the study outside the EP-09 scoring and baseline gates.

## Capabilities

### New Capabilities

- `simulation-sensitivity-studies` defines the study manifest, paired runs, outputs and regression contract.

### Modified Capabilities

- None. The new capability consumes EP-08 `simulation-lab` and EP-09 `positioning-benchmark`. No permanent product capability changes.

## Impact

- **depends_on** EP-09. **Soft** EP-25 (shared defaults when present). EP-08, EP-05, EP-03 and EP-01 are inherited via EP-09.
- **Lane** `simlab`. Serialize changes to `tools/sim-lab/indooro_sim/cli.py` with EP-17 and `indooro_sim/bench/runner.py` with other benchmark consumers. New code lives in `tools/sim-lab/indooro_sim/study.py`, with manifests in `tools/sim-lab/studies/`.
- **Cloud class 1.** Linux Swift replay for the end-to-end run. No product API or database migration.
- EP-17 owns candidate-plan reports, hot spots, leave-one-beacon-out and readiness evidence. Spacing here is a property of the EP-08 grid generator on a single study layout. Factorial interactions, optimizer, score gates, tuning, external or field data and readiness attachment are outside this scope.
