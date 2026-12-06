# Sensitivity study: tx-power

**SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.**

Local response around the base point, not a forecast.

Transmit power: shift of the 1 m RSSI by -6 to +6 dB (declared power follows), around the nominal world.

## Identity

- origin: `simulated`, kind: `sensitivity-study`, schema `indooro-sensitivity-result/1`
- study: `tx-power`, sha256 `28f2a7b4e5b1fc9d9bf525996e9f71921e28de79fd00583fd11d635f8361c949`
- corpus (study, world, layouts, scenarios): sha256 `c9671859d080999cb421823a2e06389b47a08808b5799a72c6ac266725c1e5d6`
- simlab 0.1.0
- replay binary: `indooro-replay` sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`
- layouts (2): `builtin:demo-supermarket`, `builtin:testroom`
- scenarios: `standing`, `straight`, `aisle-change`, `pause`; world `nominal`
- seeds (10): 2001 to 2010
- design: `oat`
- recordings: 400; bootstrap: 2000 resamples, seed 20261205
- strategies: `trilateration`, `weightedCentroid`

- run time (from run.json): 106.199 s with 2 jobs

## Base point and varied parameters

| factor | unit | base | levels | valid range | simulator parameter | evidence class | variant |
|---|---|---|---|---|---|---|---|
| `txPowerShiftDb` | dB | 0 | -6, -3, 0, 3, 6 | -20 to 10 | `p1m_dbm` | literature | follows |

- `txPowerShiftDb`: Assumption: 1 dB of RSSI at 1 m per dB of transmit power (datasheet curve in research/beacon-signal/PARAMETERS.md); a real beacon can differ. Variant `follows`: the declared measured power follows the shift (calibrated beacons); variant `stale`: it stays at the base value (mis-declared).

## Factor `txPowerShiftDb` (dB)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| -6 | 10 | 0.252 [0.206, 0.299] | 0.111 [0.074, 0.154] | 0.158 [0.099, 0.227] | 0.479 [0.426, 0.536] | 0.443 [0.390, 0.501] | 5.21 [4.92, 5.48] | 0.127 [0.098, 0.163] | 0.624 [0.562, 0.684] | 0.009 [-0.034, 0.062] |
| -3 | 10 | 0.267 [0.212, 0.319] | 0.182 [0.132, 0.237] | 0.288 [0.208, 0.378] | 0.263 [0.207, 0.316] | 0.246 [0.192, 0.297] | 6.99 [6.63, 7.37] | 0.136 [0.108, 0.167] | 0.812 [0.762, 0.865] | 0.024 [-0.023, 0.084] |
| 0 (base) | 10 | 0.242 [0.209, 0.280] | 0.220 [0.176, 0.265] | 0.314 [0.238, 0.394] | 0.224 [0.166, 0.279] | 0.210 [0.156, 0.268] | 7.64 [7.21, 8.13] | 0.131 [0.108, 0.160] | 0.967 [0.957, 0.978] | base |
| 3 | 10 | 0.227 [0.193, 0.266] | 0.239 [0.196, 0.287] | 0.296 [0.211, 0.384] | 0.238 [0.167, 0.325] | 0.222 [0.154, 0.309] | 7.36 [7.02, 7.71] | 0.102 [0.079, 0.137] | 0.997 [0.994, 0.999] | -0.015 [-0.026, -0.004] |
| 6 | 10 | 0.212 [0.183, 0.246] | 0.263 [0.209, 0.317] | 0.230 [0.172, 0.291] | 0.296 [0.209, 0.382] | 0.277 [0.197, 0.357] | 7.58 [7.05, 8.13] | 0.089 [0.063, 0.131] | 0.999 [0.997, 1.000] | -0.031 [-0.069, 0.005] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| -6 | 10 | 0.306 [0.286, 0.334] | 0.236 [0.196, 0.273] | 0.406 [0.365, 0.451] | 0.052 [0.016, 0.094] | 0.052 [0.017, 0.092] | 5.90 [5.23, 6.58] | 0.315 [0.282, 0.348] | 0.624 [0.562, 0.684] | 0.017 [-0.002, 0.047] |
| -3 | 10 | 0.310 [0.288, 0.344] | 0.215 [0.177, 0.252] | 0.459 [0.407, 0.508] | 0.016 [0.000, 0.037] | 0.016 [0.000, 0.037] | 6.00 [5.34, 6.66] | 0.361 [0.333, 0.387] | 0.812 [0.762, 0.865] | 0.021 [0.004, 0.049] |
| 0 (base) | 10 | 0.289 [0.278, 0.300] | 0.228 [0.190, 0.264] | 0.483 [0.439, 0.528] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.40 [5.81, 7.00] | 0.412 [0.379, 0.440] | 0.967 [0.957, 0.978] | base |
| 3 | 10 | 0.293 [0.281, 0.308] | 0.222 [0.186, 0.258] | 0.485 [0.441, 0.532] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.51 [5.83, 7.19] | 0.406 [0.372, 0.437] | 0.997 [0.994, 0.999] | 0.004 [-0.002, 0.011] |
| 6 | 10 | 0.291 [0.279, 0.304] | 0.222 [0.184, 0.258] | 0.488 [0.445, 0.531] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.49 [5.78, 7.19] | 0.410 [0.372, 0.446] | 0.999 [0.997, 1.000] | 0.001 [-0.004, 0.006] |

heard3Share: rises as txPowerShiftDb rises over -6 to 6 dB; range effect 0.375.

- aisleCorrect (trilateration): no effect was detected within the swept range (-6 to 6 dB); every level mean lies inside the base interval.
- wrongAisle (trilateration): rises as txPowerShiftDb rises over -6 to 6 dB; range effect 0.151.
- aisleCorrect (weightedCentroid): non-monotone response over -6 to 6 dB, level means (unsmoothed, in level order): 0.306, 0.310, 0.289, 0.293, 0.291.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (-6 to 6 dB); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).
- Note: level -6 gives p1m_dbm = -72, equal to the declared default of strategy `trilateration` (informational: the estimator is tuned to this value, not a gate).

## Ranking of factors by range effect

The range effect is the difference between the largest and the smallest level mean. It depends on the swept range: a factor with a wide range looks important. The ranges are printed next to the effects.

Basis `radio`, ordered by heard3Share:

| factor | range swept | base | range effect heard3Share | heard3Share response |
|---|---|---|---|---|
| `txPowerShiftDb` | -6 to 6 dB | 0 | 0.375 | increasing |

Basis `trilateration`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `txPowerShiftDb` | -6 to 6 dB | 0 | 0.151 | 0.055 | increasing |

Basis `weightedCentroid`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `txPowerShiftDb` | -6 to 6 dB | 0 | 0.021 | 0.021 | flat |

## Exploratory cells

None: every level has at least 10 seeds.

## Warnings

- txPowerShiftDb assumes 1 dB of RSSI at 1 m per dB of transmit power; a real beacon can differ

## What this report does not contain

This report contains no accuracy target, no pass or fail verdict and no recommended beacon count.

The numbers say how the model reacts to the swept input, not how a building behaves.
