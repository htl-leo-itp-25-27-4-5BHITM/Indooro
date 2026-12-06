# Sensitivity study: overview

**SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.**

Local response around the base point, not a forecast.

Overview: every factor one-at-a-time around the nominal world, with a shared base point.

## Identity

- origin: `simulated`, kind: `sensitivity-study`, schema `indooro-sensitivity-result/1`
- study: `overview`, sha256 `adbcba20dcfd5e38232290ede9a54cfb8b3a04fa5f16f9107864d30f399cba20`
- corpus (study, world, layouts, scenarios): sha256 `6d172f76a712cc6026d4302eb19928ff6ee22233b9aefae70eef03ea759c5fa6`
- simlab 0.1.0
- replay binary: `indooro-replay` sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`
- layouts (2): `builtin:demo-supermarket`, `builtin:testroom`
- scenarios: `standing`, `straight`, `aisle-change`, `pause`; world `nominal`
- seeds (10): 2001 to 2010
- design: `oat`
- recordings: 1680; bootstrap: 2000 resamples, seed 20261205
- strategies: `trilateration`, `weightedCentroid`

- run time (from run.json): 441.557 s with 2 jobs

## Base point and varied parameters

| factor | unit | base | levels | valid range | simulator parameter | evidence class | variant |
|---|---|---|---|---|---|---|---|
| `beaconSpacingM` | m | 8 | 4, 6, 8, 12, 16 | 3 to 20 | grid plan | design choice | - |
| `txPowerShiftDb` | dB | 0 | -6, -3, 0, 3, 6 | -20 to 10 | `p1m_dbm` | literature | follows |
| `advIntervalS` | s | 0.5 | 0.1, 0.25, 0.5, 0.7, 0.9 | 0.1 to 2 | `adv_interval_s` | assumption | - |
| `sigmaShadowDb` | dB | 5 | 3, 4, 5, 6, 7 | 0 to 12 | `sigma_shadow_db` | external_data | - |
| `sigmaFastDb` | dB | 3.5 | 2, 2.75, 3.5, 4.25, 5 | 0 to 8 | `sigma_fast_db` | literature | - |

- `beaconSpacingM`: A synthetic grid plan (plan_beacons_grid), not a deployment plan; ids are index based, so beacons of two spacings do not share random streams (no common random numbers).
- `txPowerShiftDb`: Assumption: 1 dB of RSSI at 1 m per dB of transmit power (datasheet curve in research/beacon-signal/PARAMETERS.md); a real beacon can differ. Variant `follows`: the declared measured power follows the shift (calibrated beacons); variant `stale`: it stays at the base value (mis-declared).
- `advIntervalS`: The simulator has only loss_base for packet loss: the interval acts through averaging and freshness, collisions are not modelled.
- `sigmaShadowDb`: Slow part of the channel noise.
- `sigmaFastDb`: Fast part of the channel noise.

## Factor `beaconSpacingM` (m)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | beacons per 100 m2 | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 4 | 10 | 9.21 | 0.232 [0.154, 0.321] | 0.280 [0.224, 0.346] | 0.487 [0.411, 0.562] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.96 [6.67, 7.19] | 0.108 [0.095, 0.120] | 1.000 [1.000, 1.000] | 0.171 [0.092, 0.257] |
| 6 | 10 | 3.83 | 0.200 [0.155, 0.252] | 0.235 [0.183, 0.287] | 0.514 [0.436, 0.595] | 0.050 [0.033, 0.066] | 0.048 [0.033, 0.064] | 6.90 [6.52, 7.29] | 0.117 [0.101, 0.131] | 0.980 [0.973, 0.988] | 0.139 [0.091, 0.191] |
| 8 (base) | 10 | 1.84 | 0.062 [0.049, 0.075] | 0.083 [0.075, 0.092] | 0.219 [0.165, 0.275] | 0.637 [0.581, 0.688] | 0.623 [0.568, 0.673] | 11.55 [10.70, 12.40] | 0.188 [0.147, 0.233] | 0.541 [0.530, 0.552] | base |
| 12 | 10 | 1.08 | 0.033 [0.019, 0.050] | 0.016 [0.009, 0.023] | 0.050 [0.033, 0.068] | 0.900 [0.868, 0.929] | 0.864 [0.832, 0.893] | 10.06 [9.09, 10.94] | 0.166 [0.146, 0.190] | 0.337 [0.303, 0.371] | -0.028 [-0.047, -0.007] |
| 16 | 10 | 0.75 | 0.001 [0.000, 0.003] | 0.001 [0.000, 0.002] | 0.000 [0.000, 0.000] | 0.998 [0.996, 1.000] | 0.995 [0.992, 0.997] | 9.94 [6.91, 13.15] | 0.136 [0.046, 0.233] | 0.035 [0.026, 0.044] | -0.060 [-0.073, -0.048] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | beacons per 100 m2 | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 4 | 10 | 9.21 | 0.419 [0.370, 0.467] | 0.341 [0.319, 0.361] | 0.240 [0.187, 0.296] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 4.26 [4.11, 4.42] | 0.280 [0.266, 0.292] | 1.000 [1.000, 1.000] | 0.141 [0.092, 0.190] |
| 6 | 10 | 3.83 | 0.334 [0.303, 0.365] | 0.389 [0.378, 0.399] | 0.277 [0.247, 0.309] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 4.61 [4.42, 4.80] | 0.299 [0.272, 0.324] | 0.980 [0.973, 0.988] | 0.055 [0.022, 0.088] |
| 8 (base) | 10 | 1.84 | 0.279 [0.269, 0.287] | 0.347 [0.337, 0.358] | 0.368 [0.362, 0.373] | 0.006 [0.001, 0.013] | 0.006 [0.001, 0.012] | 6.63 [6.05, 7.19] | 0.354 [0.319, 0.385] | 0.541 [0.530, 0.552] | base |
| 12 | 10 | 1.08 | 0.147 [0.137, 0.159] | 0.515 [0.493, 0.534] | 0.329 [0.307, 0.347] | 0.008 [0.003, 0.014] | 0.007 [0.003, 0.013] | 7.08 [6.51, 7.71] | 0.338 [0.307, 0.368] | 0.337 [0.303, 0.371] | -0.131 [-0.145, -0.117] |
| 16 | 10 | 0.75 | 0.102 [0.094, 0.110] | 0.479 [0.441, 0.508] | 0.316 [0.286, 0.341] | 0.103 [0.080, 0.125] | 0.098 [0.073, 0.121] | 8.64 [7.97, 9.59] | 0.177 [0.147, 0.208] | 0.035 [0.026, 0.044] | -0.177 [-0.189, -0.164] |

heard3Share: falls as beaconSpacingM rises over 4 to 16 m; range effect 0.965.

- aisleCorrect (trilateration): falls as beaconSpacingM rises over 4 to 16 m; range effect 0.231.
- wrongAisle (trilateration): falls as beaconSpacingM rises over 4 to 16 m; range effect 0.279.
- aisleCorrect (weightedCentroid): falls as beaconSpacingM rises over 4 to 16 m; range effect 0.317.
- wrongAisle (weightedCentroid): non-monotone response over 4 to 16 m, level means (unsmoothed, in level order): 0.341, 0.389, 0.347, 0.515, 0.479.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).
- Differences to the base level are not common random numbers; independent bootstrap intervals are used.

## Factor `txPowerShiftDb` (dB)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| -6 | 10 | 0.063 [0.048, 0.078] | 0.038 [0.034, 0.044] | 0.090 [0.052, 0.143] | 0.808 [0.760, 0.846] | 0.773 [0.730, 0.808] | 8.68 [8.18, 9.23] | 0.212 [0.167, 0.260] | 0.272 [0.233, 0.315] | 0.000 [-0.010, 0.013] |
| -3 | 10 | 0.078 [0.063, 0.091] | 0.064 [0.058, 0.071] | 0.190 [0.135, 0.246] | 0.668 [0.611, 0.719] | 0.651 [0.598, 0.699] | 10.71 [10.02, 11.45] | 0.192 [0.146, 0.244] | 0.396 [0.349, 0.452] | 0.016 [0.004, 0.028] |
| 0 (base) | 10 | 0.062 [0.049, 0.074] | 0.083 [0.075, 0.092] | 0.219 [0.164, 0.276] | 0.637 [0.578, 0.691] | 0.623 [0.570, 0.672] | 11.55 [10.69, 12.49] | 0.188 [0.147, 0.234] | 0.541 [0.530, 0.553] | base |
| 3 | 10 | 0.045 [0.029, 0.061] | 0.096 [0.085, 0.107] | 0.211 [0.155, 0.267] | 0.648 [0.590, 0.706] | 0.632 [0.577, 0.685] | 11.27 [10.63, 11.92] | 0.145 [0.112, 0.193] | 0.568 [0.566, 0.571] | -0.017 [-0.028, -0.006] |
| 6 | 10 | 0.046 [0.026, 0.070] | 0.104 [0.091, 0.118] | 0.155 [0.097, 0.221] | 0.695 [0.623, 0.760] | 0.676 [0.606, 0.737] | 11.82 [11.18, 12.41] | 0.135 [0.091, 0.207] | 0.570 [0.569, 0.571] | -0.015 [-0.033, 0.008] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| -6 | 10 | 0.269 [0.242, 0.287] | 0.330 [0.311, 0.355] | 0.315 [0.273, 0.354] | 0.086 [0.042, 0.134] | 0.084 [0.042, 0.134] | 6.24 [5.71, 6.76] | 0.260 [0.232, 0.292] | 0.272 [0.233, 0.315] | 0.003 [-0.006, 0.010] |
| -3 | 10 | 0.286 [0.276, 0.295] | 0.338 [0.326, 0.351] | 0.346 [0.325, 0.360] | 0.030 [0.009, 0.058] | 0.029 [0.008, 0.060] | 6.34 [5.75, 6.87] | 0.302 [0.275, 0.328] | 0.396 [0.349, 0.452] | 0.008 [0.001, 0.013] |
| 0 (base) | 10 | 0.279 [0.269, 0.288] | 0.347 [0.338, 0.359] | 0.368 [0.362, 0.373] | 0.006 [0.001, 0.014] | 0.006 [0.001, 0.013] | 6.63 [6.04, 7.22] | 0.354 [0.317, 0.385] | 0.541 [0.530, 0.553] | base |
| 3 | 10 | 0.281 [0.270, 0.293] | 0.351 [0.341, 0.361] | 0.365 [0.361, 0.370] | 0.003 [0.000, 0.007] | 0.002 [0.000, 0.006] | 6.73 [6.02, 7.42] | 0.352 [0.317, 0.382] | 0.568 [0.566, 0.571] | 0.003 [-0.002, 0.007] |
| 6 | 10 | 0.279 [0.270, 0.288] | 0.352 [0.342, 0.363] | 0.367 [0.362, 0.372] | 0.002 [0.000, 0.004] | 0.001 [0.000, 0.004] | 6.72 [6.01, 7.39] | 0.356 [0.316, 0.394] | 0.570 [0.569, 0.571] | 0.000 [-0.004, 0.005] |

heard3Share: rises as txPowerShiftDb rises over -6 to 6 dB; range effect 0.298.

- aisleCorrect (trilateration): non-monotone response over -6 to 6 dB, level means (unsmoothed, in level order): 0.063, 0.078, 0.062, 0.045, 0.046.
- wrongAisle (trilateration): rises as txPowerShiftDb rises over -6 to 6 dB; range effect 0.066.
- aisleCorrect (weightedCentroid): non-monotone response over -6 to 6 dB, level means (unsmoothed, in level order): 0.269, 0.286, 0.279, 0.281, 0.279.
- wrongAisle (weightedCentroid): rises as txPowerShiftDb rises over -6 to 6 dB; range effect 0.022.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).
- Note: level -6 gives p1m_dbm = -72, equal to the declared default of strategy `trilateration` (informational: the estimator is tuned to this value, not a gate).

## Factor `advIntervalS` (s)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 0.1 | 10 | 0.071 [0.056, 0.087] | 0.100 [0.086, 0.114] | 0.338 [0.302, 0.374] | 0.491 [0.463, 0.524] | 0.486 [0.460, 0.517] | 12.44 [11.41, 13.52] | 0.152 [0.138, 0.166] | 0.569 [0.567, 0.571] | 0.009 [0.003, 0.017] |
| 0.25 | 10 | 0.069 [0.050, 0.089] | 0.084 [0.076, 0.094] | 0.287 [0.248, 0.327] | 0.560 [0.517, 0.602] | 0.552 [0.511, 0.590] | 11.99 [11.35, 12.67] | 0.147 [0.125, 0.168] | 0.563 [0.557, 0.568] | 0.007 [-0.012, 0.029] |
| 0.5 (base) | 10 | 0.062 [0.049, 0.074] | 0.083 [0.075, 0.092] | 0.219 [0.165, 0.276] | 0.637 [0.582, 0.691] | 0.623 [0.570, 0.675] | 11.55 [10.66, 12.46] | 0.188 [0.149, 0.234] | 0.541 [0.530, 0.553] | base |
| 0.7 | 10 | 0.063 [0.046, 0.085] | 0.081 [0.070, 0.092] | 0.194 [0.149, 0.240] | 0.663 [0.614, 0.709] | 0.647 [0.598, 0.691] | 11.70 [11.18, 12.28] | 0.207 [0.185, 0.226] | 0.516 [0.486, 0.541] | 0.001 [-0.015, 0.022] |
| 0.9 | 10 | 0.065 [0.051, 0.078] | 0.067 [0.054, 0.081] | 0.146 [0.100, 0.197] | 0.722 [0.675, 0.768] | 0.700 [0.654, 0.742] | 10.74 [9.66, 11.66] | 0.187 [0.158, 0.231] | 0.483 [0.440, 0.521] | 0.002 [-0.010, 0.015] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 0.1 | 10 | 0.290 [0.284, 0.295] | 0.346 [0.339, 0.356] | 0.363 [0.358, 0.368] | 0.001 [0.000, 0.004] | 0.001 [0.000, 0.003] | 6.71 [6.08, 7.35] | 0.305 [0.271, 0.342] | 0.569 [0.567, 0.571] | 0.011 [0.005, 0.018] |
| 0.25 | 10 | 0.285 [0.278, 0.294] | 0.348 [0.336, 0.360] | 0.363 [0.357, 0.368] | 0.004 [0.000, 0.011] | 0.004 [0.000, 0.011] | 6.64 [6.04, 7.23] | 0.316 [0.274, 0.361] | 0.563 [0.557, 0.568] | 0.007 [0.000, 0.013] |
| 0.5 (base) | 10 | 0.279 [0.269, 0.288] | 0.347 [0.338, 0.359] | 0.368 [0.362, 0.373] | 0.006 [0.001, 0.013] | 0.006 [0.001, 0.013] | 6.63 [6.05, 7.18] | 0.354 [0.317, 0.386] | 0.541 [0.530, 0.553] | base |
| 0.7 | 10 | 0.281 [0.273, 0.288] | 0.351 [0.338, 0.365] | 0.357 [0.351, 0.363] | 0.011 [0.003, 0.022] | 0.010 [0.003, 0.020] | 6.70 [6.17, 7.19] | 0.344 [0.315, 0.372] | 0.516 [0.486, 0.541] | 0.003 [-0.003, 0.009] |
| 0.9 | 10 | 0.265 [0.243, 0.282] | 0.353 [0.342, 0.363] | 0.362 [0.347, 0.379] | 0.020 [0.009, 0.034] | 0.020 [0.009, 0.032] | 6.86 [6.15, 7.57] | 0.346 [0.306, 0.383] | 0.483 [0.440, 0.521] | -0.001 [-0.007, 0.005] |

heard3Share: falls as advIntervalS rises over 0.1 to 0.9 s; range effect 0.086.

- aisleCorrect (trilateration): no effect was detected within the swept range (0.1 to 0.9 s); every level mean lies inside the base interval.
- wrongAisle (trilateration): falls as advIntervalS rises over 0.1 to 0.9 s; range effect 0.033.
- aisleCorrect (weightedCentroid): non-monotone response over 0.1 to 0.9 s, level means (unsmoothed, in level order): 0.290, 0.285, 0.279, 0.281, 0.265.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (0.1 to 0.9 s); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).

## Factor `sigmaShadowDb` (dB)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 10 | 0.046 [0.032, 0.062] | 0.084 [0.078, 0.091] | 0.195 [0.146, 0.245] | 0.675 [0.628, 0.718] | 0.656 [0.611, 0.700] | 11.19 [10.79, 11.53] | 0.162 [0.114, 0.240] | 0.514 [0.495, 0.533] | -0.016 [-0.020, -0.011] |
| 4 | 10 | 0.053 [0.040, 0.067] | 0.091 [0.083, 0.098] | 0.205 [0.160, 0.254] | 0.651 [0.602, 0.697] | 0.635 [0.585, 0.679] | 11.39 [10.97, 11.85] | 0.184 [0.141, 0.231] | 0.527 [0.510, 0.545] | -0.008 [-0.017, 0.000] |
| 5 (base) | 10 | 0.062 [0.049, 0.075] | 0.083 [0.075, 0.092] | 0.219 [0.165, 0.274] | 0.637 [0.582, 0.691] | 0.623 [0.571, 0.677] | 11.55 [10.75, 12.47] | 0.188 [0.150, 0.231] | 0.541 [0.530, 0.553] | base |
| 6 | 10 | 0.062 [0.048, 0.075] | 0.088 [0.080, 0.094] | 0.239 [0.188, 0.289] | 0.611 [0.561, 0.660] | 0.600 [0.550, 0.649] | 12.14 [11.20, 13.22] | 0.179 [0.151, 0.210] | 0.544 [0.531, 0.557] | 0.000 [-0.008, 0.012] |
| 7 | 10 | 0.069 [0.060, 0.079] | 0.088 [0.076, 0.100] | 0.264 [0.214, 0.314] | 0.578 [0.527, 0.631] | 0.570 [0.519, 0.619] | 12.72 [11.63, 13.84] | 0.195 [0.166, 0.224] | 0.548 [0.535, 0.561] | 0.008 [-0.002, 0.017] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 10 | 0.293 [0.286, 0.300] | 0.343 [0.335, 0.352] | 0.361 [0.356, 0.366] | 0.003 [0.000, 0.008] | 0.003 [0.000, 0.007] | 5.85 [5.48, 6.19] | 0.301 [0.278, 0.323] | 0.514 [0.495, 0.533] | 0.014 [0.009, 0.019] |
| 4 | 10 | 0.286 [0.278, 0.294] | 0.347 [0.336, 0.358] | 0.364 [0.359, 0.369] | 0.003 [0.000, 0.008] | 0.003 [0.000, 0.008] | 6.22 [5.73, 6.69] | 0.318 [0.288, 0.346] | 0.527 [0.510, 0.545] | 0.007 [0.003, 0.012] |
| 5 (base) | 10 | 0.279 [0.269, 0.287] | 0.347 [0.337, 0.358] | 0.368 [0.362, 0.373] | 0.006 [0.001, 0.013] | 0.006 [0.001, 0.012] | 6.63 [6.01, 7.24] | 0.354 [0.318, 0.385] | 0.541 [0.530, 0.553] | base |
| 6 | 10 | 0.272 [0.263, 0.281] | 0.349 [0.337, 0.365] | 0.368 [0.360, 0.376] | 0.010 [0.002, 0.020] | 0.010 [0.002, 0.019] | 7.09 [6.42, 7.85] | 0.352 [0.320, 0.386] | 0.544 [0.531, 0.557] | -0.007 [-0.011, -0.002] |
| 7 | 10 | 0.265 [0.256, 0.274] | 0.352 [0.338, 0.368] | 0.370 [0.363, 0.376] | 0.012 [0.003, 0.024] | 0.012 [0.003, 0.022] | 7.48 [6.72, 8.28] | 0.373 [0.335, 0.410] | 0.548 [0.535, 0.561] | -0.013 [-0.019, -0.006] |

heard3Share: rises as sigmaShadowDb rises over 3 to 7 dB; range effect 0.035.

- aisleCorrect (trilateration): rises as sigmaShadowDb rises over 3 to 7 dB; range effect 0.023.
- wrongAisle (trilateration): no effect was detected within the swept range (3 to 7 dB); every level mean lies inside the base interval.
- aisleCorrect (weightedCentroid): falls as sigmaShadowDb rises over 3 to 7 dB; range effect 0.027.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (3 to 7 dB); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).

## Factor `sigmaFastDb` (dB)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2 | 10 | 0.060 [0.037, 0.091] | 0.085 [0.074, 0.096] | 0.146 [0.093, 0.208] | 0.710 [0.643, 0.769] | 0.687 [0.622, 0.744] | 10.70 [9.92, 11.44] | 0.188 [0.150, 0.249] | 0.467 [0.423, 0.510] | -0.001 [-0.019, 0.025] |
| 2.75 | 10 | 0.056 [0.045, 0.068] | 0.082 [0.073, 0.091] | 0.182 [0.130, 0.246] | 0.679 [0.620, 0.736] | 0.661 [0.600, 0.715] | 11.12 [10.52, 11.70] | 0.168 [0.129, 0.216] | 0.506 [0.479, 0.534] | -0.005 [-0.013, 0.003] |
| 3.5 (base) | 10 | 0.062 [0.049, 0.074] | 0.083 [0.075, 0.093] | 0.219 [0.165, 0.278] | 0.637 [0.581, 0.689] | 0.623 [0.572, 0.671] | 11.55 [10.67, 12.46] | 0.188 [0.149, 0.234] | 0.541 [0.530, 0.553] | base |
| 4.25 | 10 | 0.067 [0.055, 0.079] | 0.091 [0.083, 0.098] | 0.257 [0.213, 0.303] | 0.585 [0.537, 0.632] | 0.574 [0.531, 0.614] | 12.16 [11.38, 12.95] | 0.180 [0.153, 0.208] | 0.555 [0.546, 0.561] | 0.006 [-0.002, 0.012] |
| 5 | 10 | 0.072 [0.064, 0.080] | 0.089 [0.080, 0.096] | 0.293 [0.262, 0.326] | 0.546 [0.515, 0.574] | 0.538 [0.511, 0.564] | 12.37 [11.26, 13.45] | 0.195 [0.167, 0.222] | 0.562 [0.557, 0.566] | 0.011 [-0.000, 0.022] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2 | 10 | 0.286 [0.276, 0.295] | 0.343 [0.330, 0.358] | 0.356 [0.345, 0.366] | 0.015 [0.001, 0.034] | 0.015 [0.001, 0.033] | 6.18 [5.58, 6.73] | 0.253 [0.220, 0.287] | 0.467 [0.423, 0.510] | 0.007 [0.003, 0.011] |
| 2.75 | 10 | 0.282 [0.272, 0.292] | 0.347 [0.337, 0.359] | 0.361 [0.354, 0.368] | 0.010 [0.001, 0.021] | 0.009 [0.001, 0.020] | 6.34 [5.77, 6.91] | 0.299 [0.267, 0.334] | 0.506 [0.479, 0.534] | 0.004 [0.001, 0.006] |
| 3.5 (base) | 10 | 0.279 [0.269, 0.287] | 0.347 [0.338, 0.358] | 0.368 [0.362, 0.373] | 0.006 [0.001, 0.014] | 0.006 [0.001, 0.013] | 6.63 [6.03, 7.20] | 0.354 [0.319, 0.387] | 0.541 [0.530, 0.553] | base |
| 4.25 | 10 | 0.277 [0.270, 0.285] | 0.350 [0.341, 0.361] | 0.368 [0.363, 0.373] | 0.005 [0.000, 0.011] | 0.004 [0.000, 0.009] | 6.91 [6.27, 7.53] | 0.393 [0.360, 0.422] | 0.555 [0.546, 0.561] | -0.001 [-0.006, 0.004] |
| 5 | 10 | 0.273 [0.266, 0.281] | 0.353 [0.345, 0.362] | 0.369 [0.362, 0.376] | 0.004 [0.000, 0.010] | 0.004 [0.000, 0.009] | 7.35 [6.70, 7.98] | 0.419 [0.394, 0.442] | 0.562 [0.557, 0.566] | -0.005 [-0.012, 0.001] |

heard3Share: rises as sigmaFastDb rises over 2 to 5 dB; range effect 0.095.

- aisleCorrect (trilateration): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- wrongAisle (trilateration): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- aisleCorrect (weightedCentroid): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).

## Ranking of factors by range effect

The range effect is the difference between the largest and the smallest level mean. It depends on the swept range: a factor with a wide range looks important. The ranges are printed next to the effects.

Basis `radio`, ordered by heard3Share:

| factor | range swept | base | range effect heard3Share | heard3Share response |
|---|---|---|---|---|
| `beaconSpacingM` | 4 to 16 m | 8 | 0.965 | decreasing |
| `txPowerShiftDb` | -6 to 6 dB | 0 | 0.298 | increasing |
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.095 | increasing |
| `advIntervalS` | 0.1 to 0.9 s | 0.5 | 0.086 | decreasing |
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.035 | increasing |

Basis `trilateration`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `beaconSpacingM` | 4 to 16 m | 8 | 0.279 | 0.231 | decreasing |
| `txPowerShiftDb` | -6 to 6 dB | 0 | 0.066 | 0.033 | increasing |
| `advIntervalS` | 0.1 to 0.9 s | 0.5 | 0.033 | 0.009 | decreasing |
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.009 | 0.016 | flat |
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.008 | 0.023 | flat |

Basis `weightedCentroid`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `beaconSpacingM` | 4 to 16 m | 8 | 0.174 | 0.317 | non-monotone |
| `txPowerShiftDb` | -6 to 6 dB | 0 | 0.022 | 0.017 | increasing |
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.010 | 0.012 | flat |
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.009 | 0.027 | flat |
| `advIntervalS` | 0.1 to 0.9 s | 0.5 | 0.007 | 0.024 | flat |

## Exploratory cells

None: every level has at least 10 seeds.

## Warnings

- beaconSpacingM: beacon ids shift with the plan, so levels are not common random numbers; differences to the base level use independent bootstrap resampling
- txPowerShiftDb assumes 1 dB of RSSI at 1 m per dB of transmit power; a real beacon can differ
- advIntervalS acts through averaging and freshness only; packet collisions are not modelled

## What this report does not contain

This report contains no accuracy target, no pass or fail verdict and no recommended beacon count.

The numbers say how the model reacts to the swept input, not how a building behaves.
