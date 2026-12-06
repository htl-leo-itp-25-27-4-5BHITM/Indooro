# Sensitivity study: density

**SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.**

Local response around the base point, not a forecast.

Beacon density: grid spacing 4 to 16 m, one-at-a-time around the nominal world.

## Identity

- origin: `simulated`, kind: `sensitivity-study`, schema `indooro-sensitivity-result/1`
- study: `density`, sha256 `c78cbba257302e1bb40ec709d9d9d91e016018a818fb803f4e91a2f6d56c9df4`
- corpus (study, world, layouts, scenarios): sha256 `66cc7c24e31ea0af10e0114bc02b4340a02ade62ce0989aa47183a9771b56c36`
- simlab 0.1.0
- replay binary: `indooro-replay` sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`
- layouts (2): `builtin:demo-supermarket`, `builtin:testroom`
- scenarios: `standing`, `straight`, `aisle-change`, `pause`; world `nominal`
- seeds (10): 2001 to 2010
- design: `oat`
- recordings: 400; bootstrap: 2000 resamples, seed 20261205
- strategies: `trilateration`, `weightedCentroid`

- run time (from run.json): 100.005 s with 2 jobs

## Base point and varied parameters

| factor | unit | base | levels | valid range | simulator parameter | evidence class | variant |
|---|---|---|---|---|---|---|---|
| `beaconSpacingM` | m | 8 | 4, 6, 8, 12, 16 | 3 to 20 | grid plan | design choice | - |

- `beaconSpacingM`: A synthetic grid plan (plan_beacons_grid), not a deployment plan; ids are index based, so beacons of two spacings do not share random streams (no common random numbers).

## Factor `beaconSpacingM` (m)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | beacons per 100 m2 | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 4 | 10 | 9.21 | 0.232 [0.153, 0.318] | 0.280 [0.228, 0.346] | 0.487 [0.413, 0.564] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.96 [6.68, 7.18] | 0.108 [0.095, 0.120] | 1.000 [1.000, 1.000] | 0.171 [0.090, 0.256] |
| 6 | 10 | 3.83 | 0.200 [0.152, 0.252] | 0.235 [0.184, 0.294] | 0.514 [0.439, 0.595] | 0.050 [0.033, 0.066] | 0.048 [0.033, 0.065] | 6.90 [6.52, 7.31] | 0.117 [0.100, 0.131] | 0.980 [0.972, 0.988] | 0.139 [0.087, 0.188] |
| 8 (base) | 10 | 1.84 | 0.062 [0.049, 0.074] | 0.083 [0.075, 0.092] | 0.219 [0.165, 0.275] | 0.637 [0.580, 0.689] | 0.623 [0.569, 0.672] | 11.55 [10.65, 12.52] | 0.188 [0.149, 0.235] | 0.541 [0.530, 0.552] | base |
| 12 | 10 | 1.08 | 0.033 [0.019, 0.051] | 0.016 [0.009, 0.023] | 0.050 [0.034, 0.067] | 0.900 [0.870, 0.928] | 0.864 [0.833, 0.892] | 10.06 [9.10, 10.93] | 0.166 [0.147, 0.190] | 0.337 [0.303, 0.372] | -0.028 [-0.048, -0.008] |
| 16 | 10 | 0.75 | 0.001 [0.000, 0.003] | 0.001 [0.000, 0.002] | 0.000 [0.000, 0.000] | 0.998 [0.996, 1.000] | 0.995 [0.992, 0.997] | 9.94 [6.89, 13.16] | 0.136 [0.051, 0.240] | 0.035 [0.026, 0.044] | -0.060 [-0.073, -0.047] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | beacons per 100 m2 | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 4 | 10 | 9.21 | 0.419 [0.370, 0.466] | 0.341 [0.320, 0.362] | 0.240 [0.188, 0.294] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 4.26 [4.11, 4.41] | 0.280 [0.265, 0.292] | 1.000 [1.000, 1.000] | 0.141 [0.092, 0.189] |
| 6 | 10 | 3.83 | 0.334 [0.304, 0.364] | 0.389 [0.377, 0.400] | 0.277 [0.244, 0.310] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 4.61 [4.41, 4.82] | 0.299 [0.273, 0.324] | 0.980 [0.972, 0.988] | 0.055 [0.025, 0.088] |
| 8 (base) | 10 | 1.84 | 0.279 [0.268, 0.288] | 0.347 [0.337, 0.359] | 0.368 [0.362, 0.373] | 0.006 [0.001, 0.014] | 0.006 [0.001, 0.013] | 6.63 [6.03, 7.23] | 0.354 [0.317, 0.386] | 0.541 [0.530, 0.552] | base |
| 12 | 10 | 1.08 | 0.147 [0.136, 0.159] | 0.515 [0.493, 0.534] | 0.329 [0.308, 0.346] | 0.008 [0.004, 0.015] | 0.007 [0.002, 0.013] | 7.08 [6.51, 7.73] | 0.338 [0.304, 0.369] | 0.337 [0.303, 0.372] | -0.131 [-0.146, -0.117] |
| 16 | 10 | 0.75 | 0.102 [0.094, 0.110] | 0.479 [0.443, 0.508] | 0.316 [0.286, 0.342] | 0.103 [0.079, 0.126] | 0.098 [0.074, 0.121] | 8.64 [7.93, 9.62] | 0.177 [0.149, 0.208] | 0.035 [0.026, 0.044] | -0.177 [-0.189, -0.164] |

heard3Share: falls as beaconSpacingM rises over 4 to 16 m; range effect 0.965.

- aisleCorrect (trilateration): falls as beaconSpacingM rises over 4 to 16 m; range effect 0.231.
- wrongAisle (trilateration): falls as beaconSpacingM rises over 4 to 16 m; range effect 0.279.
- aisleCorrect (weightedCentroid): falls as beaconSpacingM rises over 4 to 16 m; range effect 0.317.
- wrongAisle (weightedCentroid): non-monotone response over 4 to 16 m, level means (unsmoothed, in level order): 0.341, 0.389, 0.347, 0.515, 0.479.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).
- Differences to the base level are not common random numbers; independent bootstrap intervals are used.

## Ranking of factors by range effect

The range effect is the difference between the largest and the smallest level mean. It depends on the swept range: a factor with a wide range looks important. The ranges are printed next to the effects.

Basis `radio`, ordered by heard3Share:

| factor | range swept | base | range effect heard3Share | heard3Share response |
|---|---|---|---|---|
| `beaconSpacingM` | 4 to 16 m | 8 | 0.965 | decreasing |

Basis `trilateration`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `beaconSpacingM` | 4 to 16 m | 8 | 0.279 | 0.231 | decreasing |

Basis `weightedCentroid`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `beaconSpacingM` | 4 to 16 m | 8 | 0.174 | 0.317 | non-monotone |

## Exploratory cells

None: every level has at least 10 seeds.

## Warnings

- beaconSpacingM: beacon ids shift with the plan, so levels are not common random numbers; differences to the base level use independent bootstrap resampling

## What this report does not contain

This report contains no accuracy target, no pass or fail verdict and no recommended beacon count.

The numbers say how the model reacts to the swept input, not how a building behaves.
