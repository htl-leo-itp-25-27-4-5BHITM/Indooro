# Grid Bayes position estimator: implementation note

Change: `openspec/changes/add-grid-bayes-position-estimator` (EP-06). Code: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/GridBayes/`.
Prototype: `tools/sim-lab/indooro_sim/estimators.py`, class `OffsetGridBayesFilter`.

**No accuracy claim is made here.** Every number below is a property of the code or a SIMULATED output on synthetic
recordings. The strategy `gridBayes` is a candidate behind a flag; the default stays `trilateration`.

## Parameters and evidence class

Classes as in `beacon-signal/PARAMETERS.md`: OWN (measured by the team, none exists), EXT (computed from public data),
LIT (literature or manufacturer), ASM (assumption). All defaults are provisional until the commissioning walk
(`add-store-commissioning-walk`) writes a store profile; until then every estimate carries
`parametersOrigin = assumedDefaults`.

| Parameter | Default | Class | Where |
| --- | --- | --- | --- |
| reference RSSI at 1 m | -65 dBm | LIT/ASM | `StoreRadioProfile.referenceRSSIDBm` (overridden per beacon by layout `measuredPowerDbm`, then the profile per-beacon value) |
| path-loss exponent | 2.3 | LIT+EXT | `StoreRadioProfile.pathLossExponent` |
| shelf loss per blocking element, cap | 3 dB, 24 dB | ASM | `StoreRadioProfile` |
| sigma of heard beacons | 7 dB | ASM | `GridBayesConfig.sigmaDB` (above the 6.1 dB total fading on purpose) |
| detection threshold, miss sigma, miss weight | -95 dBm, 6 dB, 1.0 | LIT, ASM, ASM | `GridBayesConfig` |
| offset hypotheses, diffusion | -24 ... +24 dB step 3 (17), 0.002 | ASM | `GridBayesConfig` |
| walking speed, floor, seed sigma, confidence radius, pull, epoch | 1.3 m/s, 1e-4, 1.5 m, 3 m, 4.0, 1 s | ASM | `GridBayesConfig` |
| relocalisation time and mass | 5 s, 0.8 | ASM (provisional) | `GridBayesConfig` |

## Walkable cells of the demo layout

`Tests/IndooroNavigationTests/GridBayesPerformanceTests` on `layout-demosupermarkt.json`: **N = 1509** walkable cells
(design D11 estimated "about 1 500"). With 17 offsets the belief has 25 653 entries.

## Cross-check vectors

`tools/sim-lab/experiments/make_gridbayes_vectors.py` writes 12 JSON vectors (SIMULATED) to
`Packages/IndooroKit/Tests/IndooroNavigationTests/Resources/gridbayes-vectors/`: `corridor-clean`, `corridor-noisy`
(sigma 4 dB, seed 20261206), `silence-5-epochs`, `teleport-15m`, `single-beacon`, `no-beacon-heard`, `wall-between`,
`shelf-mounted-beacon`, `prediction-point-mass` (the 10 x 3 example of the spec), `offset-plus-9`,
`two-beacon-corridor` (0.889 / 0.51 of the spec) and `logphi-table`. Each carries the grid arrays (`blocked`,
`blockedElementId`, `aisleLabel`), beacons, parameters, observations and per step the expected marginal, offset
marginal, mean, estimate index (with second index and score margin), confidence, aisle mass and spread radius, plus the
`mu` and `crossings` tables. `tools/sim-lab/tests/test_gridbayes_vectors.py` regenerates them and compares within 1e-12.

Tolerances of the Swift test (`GridBayesCrossCheckTests`): marginal, offset marginal, aisle mass and confidence 1e-9;
mean and spread radius 1e-6 m; `mu` 1e-9 dB; `logPhi` 1e-9 relative. Observed maxima (Linux x86_64, Swift 6.2, 77
steps): marginal 5.8e-16, offset marginal 2.0e-15, aisle mass 3.4e-15, mean 2.8e-14, spread 4.4e-15, confidence 3.1e-15,
`mu` 4.3e-14 dB, `logPhi` 1.5e-10 relative (limit of the reference `log_ndtr` near x = -5; the Swift value uses `erfc`
down to -20). The tolerances were not changed.

The teleport vector: after the 15 m jump the mass within 3 m of the new position first exceeds 0.5 at the fifth observation epoch after the jump
(prototype and Swift agree; the masses are 0.30 at the fourth and 0.65 at the fifth epoch).

## Known differences to the prototype

- Cell order and neighbour order are fixed by the spec (row-major, +x -x +y -y) and equal the prototype's
  `np.nonzero(~blocked)` order; the beacon order is by name (the vectors list them sorted).
- `logPhi`: Swift has no `log_ndtr`. The design text says asymptotic series for `x <= -5` with three terms; the
  three-term series is only accurate to about 3e-4 at x = -5. The implementation uses `log(0.5 erfc(-x / sqrt 2))` for
  `x > -20` and a five-term series below (error < 3e-12), which meets the 1e-9 tolerance on the whole table.
- The prototype computes the unrestricted point read-out. The Swift estimator adds the reachability rule (design D7);
  the cross-check compares the unrestricted read-out (`unrestrictedCellIndex`, `unrestrictedConfidence`), the
  reachability and relocalisation rules have their own unit tests.
- Scheduler: the prototype's `step(t, obs)` is the core function `GridBayesEstimator.step`; the one-epoch scheduler,
  the wait for the first valid observation and the display states are only in the `PositionEstimating` adapter.
- Added in Swift: dropping of invalid RSSI values, averaging within an epoch, degenerate-evidence guard, unknown beacons.
- The measured-power byte of an iBeacon frame (reference order level 2) is not part of `BeaconObservation`, so the
  adapter passes none; the order is implemented and tested in `GridBayesReference.select`.

## Findings (not fixed here)

- **Long silence collapses the belief (spec scenario "Ten epochs of silence" NOT met, task 3.6 open).** With every beacon silent for several epochs the censored term pushes the belief
  to cells far from all beacons: spread first grows (store layout, 4 beacons: 1.5 m, 2.7 m, 4.6 m), then shrinks again
  (2.9 m after 5 further epochs, 1.5 m after 11) and confidence returns to about 0.95. The prototype behaves the same (see the `silence-5-epochs` and `no-beacon-heard` vectors), so the scenario text
  "ten epochs of silence: spread larger and confidence smaller than before" does not hold. The spec text is unchanged and the requirement is open; the test pins five epochs only as a characterisation. Candidates for a later change: a smaller `missWeight` for
  repeated silence, or a silence budget after which the belief diffuses without the censored term.
- **Reachable set after a long hold.** The reachable radius grows with the time since the position was adopted
  (spec text). A user who stands for 20 s therefore has a radius of 26 cells; the rule then no longer prevents a jump
  through a shelf. A cap on the elapsed time (for example the distance the posterior mean moved) is a design question.

## Performance

See the section at the end of this note (filled in from `GridBayesPerformanceTests`; the binding measurement on the
oldest supported iPhone is open, `(Gerät: iPhone)`).

### Host measurement (information only)

`GridBayesPerformanceTests`, release build (`swift test -c release -Xswiftc -enable-testing`), swift:6.2-noble on a
shared 4-core x86_64 host under load (not a device): demo layout N = 1509 cells, 40 beacons (8 heard per update, 32
silent), 17 offsets, 1000 updates: P50 32.3 ms, P95 42.8 ms, max 67.8 ms per update, model build 87 ms, resident
memory delta 1.6 MB. Debug build: P50 130 ms (not representative). The provisional budget (P95 <= 50 ms, 15 MB) is met on
this host, which says nothing about the oldest supported iPhone: the Instruments measurement (task 6.3) is open, so no
budget is claimed. Thirty-two silent beacons dominate the cost (`logPhi` per silent beacon, offset and cell).
