## Why

`add-grid-bayes-position-estimator` (EP-06) builds the first model-based estimator: a discrete Bayes filter over the 1 m walkable cells. Its state is quantised to cell centres, its cost grows with `cells × offsets`, and its motion model is a lazy random walk with no velocity or step input. Architecture decision AD-2 listed a map-constrained particle filter as option 3 and deferred it ("not built now", `docs/engineering/ARCHITECTURE-DECISIONS.md` AD-2); the research note names the open question that decides its value: "Only worth it if A shows aisle confusion that motion cues fix" (`docs/engineering/research/positioning-methods.md` section 6.B). The amendment to AD-2 (`docs/engineering/review/CODEX-REVIEW-1.md`) demands that strategies are compared on the real Swift code, on several layouts and on real recordings, because the simulation evidence for `gridBayes` is weak (shared model family, one layout).

The planning queue row EP-31 asks for the particle filter as a second model-based candidate behind the same interface. Reasons to build it as a candidate and not as a replacement:

- A continuous-state estimator with the same likelihood as `gridBayes` separates two questions the benchmark cannot separate today: is an error caused by the radio model (shared by both) or by the 1 m quantisation and the motion kernel (different)? Two estimators with one likelihood make that visible; one estimator cannot.
- It is the natural place for step and heading input (`MotionObservation` of EP-05, fusion owned by EP-33) because particles carry continuous positions. This change only prepares the hook.
- The strategy interface (EP-05) makes it a new class plus one registry entry; the benchmark (EP-09) already runs N strategies. The marginal cost of a third strategy is small, the risk is bounded by the flag.

Verified facts this change builds on: no particle filter exists in the repository (`grep -rin particle swift tools scripts backend` finds nothing; only AD-2, the research note and the queue mention it); the Python prototype `tools/sim-lab/indooro_sim/estimators.py` has `TrilaterationBaseline`, `GridBayesFilter` and `OffsetGridBayesFilter` only, so there is no prototype to cross-check against. Validation therefore uses analytic and property tests plus agreement checks against `gridBayes`, not vectors.

## What Changes

- New strategy `particleFilter` in `IndooroNavigation` (pure Swift, Foundation only): `ParticleFilterEstimator` behind `PositionEstimating` (EP-05). Default strategy stays `trilateration`; selection by configuration `positioningStrategy`, DEBUG setting and `indooro-replay --strategy particleFilter`.
- State: `N` particles (default 500), each with a continuous position on walkable space, a common-offset hypothesis in dB, and a weight. Particles never enter or cross a blocked cell (map constraint by segment test against the walkable-cell lookup of the spatial model).
- Motion: Gaussian random walk scaled by elapsed time with a maximum speed; rejected moves are retried and then kept in place. Step and heading (`MotionObservation`) are accepted and ignored in this change.
- Likelihood: the same radio model as `gridBayes` (log-distance, shelf attenuation by line-of-sight crossings, Gaussian term for heard beacons, censored term for silent beacons, valid-RSSI range, per-epoch averaging), reusing EP-06's `StoreRadioProfile`, `logPhi` and per-cell crossing table instead of a second copy. The distance term uses the particle's exact position, the shelf term uses the particle's cell.
- Resampling: effective-sample-size trigger, systematic resampling, roughening, injection of a small fraction of uniformly drawn particles for recovery (kidnapped-robot case), degeneracy guard.
- Outputs for navigation (consumed by EP-07): weighted-medoid point (always a particle position, so never inside a shelf), weighted mean as `rawPoint`, spread radius, confidence (mass within 3 m), aisle posterior from the particles' aisle labels. Same field semantics as `gridBayes`, so one consumer handles both.
- Determinism: own seeded generator (SplitMix64 algorithm, same as the test kit but not shared), fixed draw order; same seed and observations give identical output on one platform.
- Benchmark: strategy added to the corpus of `add-positioning-benchmark-harness`, entry in `benchmark/estimator-defaults.json`, first scored run committed as a report labelled simulated with paired differences to `gridBayes` and `trilateration`, filter-seed sensitivity study. No gate on the particle filter is set by this change.

**AD-2 conflict.** AD-2 says option 3 (particle filter) "is not built now" and its 2026-12-05 amendment limits the decision to `gridBayes` as a candidate. This change therefore contradicts AD-2 as written. It is `blocked-team` in `backlog.yaml` until the team confirms the override in TD-11 and records an AD-2 amendment; no implementation starts before that.

## Capabilities

### New Capabilities

- `particle-filter-position-estimator`: state, map constraint, motion, likelihood reuse, resampling, outputs, determinism, scheduling, performance bound, benchmark comparison.

### Modified Capabilities

- None. The strategy interface, registry and configuration key are owned by `add-positioning-strategy-interface`; the shared radio model by `add-grid-bayes-position-estimator`; this change registers one more strategy and consumes both.

## Impact

- New files in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/ParticleFilter/`: `ParticleFilterEstimator.swift`, `ParticleFilterModel.swift` (cell lookup, segment test, expected-RSSI adapter over EP-06's table), `ParticleSet.swift` (storage, ESS, resampling), `ParticleRandom.swift`. New tests `Tests/IndooroNavigationTests/ParticleFilter*Tests.swift`.
- Touched: the strategy registry file of EP-05 (`Sources/IndooroNavigation/PositioningStrategyRegistry.swift`, one case), `StabilizedNavigationConfig.swift` (new `ParticleFilterConfig` field), possibly one accessor in the EP-06 model files if the per-cell crossing table is not readable from the same module. Benchmark side: `tools/sim-lab/benchmark/estimator-defaults.json` and the strategy list of `tools/sim-lab/benchmark/corpus.json` (EP-09 files, one entry each). Docs: a research note `docs/engineering/research/particle-filter-implementation.md`, `swift/indooro-EinkaeuferFinal/TESTING.md` (how to run the tests and the seed study).
- No `Package.swift` change (new files are inside the existing `IndooroNavigation` target; no resources).
- Dependencies by id: `port-navigation-core-to-linux` (EP-01), `define-spatial-store-model` (EP-02), `add-positioning-strategy-interface` (EP-05), `add-grid-bayes-position-estimator` (EP-06: shared radio model, spatial adoption in Swift). Needs to finish: `add-positioning-benchmark-harness` (EP-09, scored comparison). Soft: `fix-positioning-pipeline-defects` (EP-04, per-beacon `measuredPowerDbm`), `add-motion-simulation-for-pdr` (EP-27), `add-pdr-fusion-strategy` (EP-33).
- Lane: `swift` (exists in `backlog.yaml`, no new lane). Shared files that can conflict: `StabilizedNavigationConfig.swift` and the registry (EP-04, EP-06, EP-07), the EP-06 model files (read, at most one accessor added). One writing session at a time in the lane.
- Cloud class 2: implementation and tests run on Linux after EP-01, EP-02, EP-05, EP-06; the app build check, the device performance measurement and any real recording need macOS or an iPhone and are tagged in the tasks.
- Out of scope: switching the default, step and heading fusion (EP-33), snapping to the walkable graph with hysteresis (EP-32, which post-processes any strategy's output), per-device RSSI offset models (EP-35, the common offset here is the same online nuisance parameter as in `gridBayes`), fingerprinting (EP-36), outlier and stale-beacon policy beyond what `gridBayes` does (EP-37), a quality indicator (EP-34 reads the outputs defined here), UI, server-side positioning, Android.
- Boundary to EP-06: this change copies no algorithm text of EP-06. Where behaviour must be identical (valid-RSSI range, averaging, censored term, parameter defaults, confidence radius) the spec says "as `gridBayes`" and the implementation calls the same code.
