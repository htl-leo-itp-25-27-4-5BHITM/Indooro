# Sensitivity study: noise

**SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.**

Local response around the base point, not a forecast.

Radio noise: slow shadowing and per-packet fading, each varied alone (two factors, one-at-a-time).

## Identity

- origin: `simulated`, kind: `sensitivity-study`, schema `indooro-sensitivity-result/1`
- study: `noise`, sha256 `c0aa2988c05b454f27c562abde6361a863b414055ca8e5e47426f228cfa22ca4`
- corpus (study, world, layouts, scenarios): sha256 `17b87d95392446018b22e45390925fe266f9c7ea1342763085add067720d7164`
- simlab 0.1.0
- replay binary: `indooro-replay` sha256 `2d6c5a83b11c8a6fae673c75f4a016e22caad267e57dbb8036397fd98322de1e`
- layouts (2): `builtin:demo-supermarket`, `builtin:testroom`
- scenarios: `standing`, `straight`, `aisle-change`, `pause`; world `nominal`
- seeds (10): 2001 to 2010
- design: `oat`
- recordings: 720; bootstrap: 2000 resamples, seed 20261205
- strategies: `trilateration`, `weightedCentroid`

- run time (from run.json): 169.721 s with 2 jobs

## Base point and varied parameters

| factor | unit | base | levels | valid range | simulator parameter | evidence class | variant |
|---|---|---|---|---|---|---|---|
| `sigmaShadowDb` | dB | 5 | 3, 4, 5, 6, 7 | 0 to 12 | `sigma_shadow_db` | external_data | - |
| `sigmaFastDb` | dB | 3.5 | 2, 2.75, 3.5, 4.25, 5 | 0 to 8 | `sigma_fast_db` | literature | - |

- `sigmaShadowDb`: Slow part of the channel noise.
- `sigmaFastDb`: Fast part of the channel noise.

## Factor `sigmaShadowDb` (dB)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 10 | 0.264 [0.238, 0.294] | 0.192 [0.165, 0.225] | 0.439 [0.395, 0.483] | 0.105 [0.074, 0.133] | 0.096 [0.069, 0.126] | 7.61 [7.27, 7.99] | 0.128 [0.117, 0.138] | 0.942 [0.924, 0.963] | -0.024 [-0.061, 0.009] |
| 4 | 10 | 0.281 [0.248, 0.321] | 0.181 [0.148, 0.217] | 0.445 [0.397, 0.487] | 0.094 [0.065, 0.125] | 0.086 [0.056, 0.117] | 7.76 [7.29, 8.21] | 0.141 [0.125, 0.155] | 0.955 [0.936, 0.972] | -0.006 [-0.042, 0.020] |
| 5 (base) | 10 | 0.287 [0.258, 0.319] | 0.208 [0.163, 0.256] | 0.428 [0.372, 0.478] | 0.077 [0.052, 0.101] | 0.071 [0.048, 0.093] | 8.14 [7.54, 8.79] | 0.141 [0.123, 0.158] | 0.967 [0.957, 0.978] | base |
| 6 | 10 | 0.280 [0.252, 0.314] | 0.197 [0.158, 0.243] | 0.451 [0.402, 0.497] | 0.072 [0.048, 0.097] | 0.067 [0.045, 0.090] | 8.44 [7.84, 9.05] | 0.138 [0.124, 0.152] | 0.969 [0.957, 0.981] | -0.007 [-0.021, 0.005] |
| 7 | 10 | 0.273 [0.242, 0.312] | 0.205 [0.159, 0.254] | 0.458 [0.412, 0.503] | 0.063 [0.040, 0.088] | 0.061 [0.041, 0.082] | 8.57 [7.98, 9.20] | 0.150 [0.136, 0.164] | 0.969 [0.957, 0.980] | -0.014 [-0.055, 0.023] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 10 | 0.325 [0.303, 0.357] | 0.230 [0.190, 0.266] | 0.446 [0.416, 0.482] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 5.38 [5.02, 5.74] | 0.357 [0.333, 0.382] | 0.942 [0.924, 0.963] | 0.035 [0.017, 0.065] |
| 4 | 10 | 0.313 [0.291, 0.343] | 0.208 [0.167, 0.249] | 0.479 [0.437, 0.524] | 0.000 [0.000, 0.001] | 0.000 [0.000, 0.001] | 5.84 [5.36, 6.34] | 0.373 [0.343, 0.402] | 0.955 [0.936, 0.972] | 0.023 [0.008, 0.050] |
| 5 (base) | 10 | 0.289 [0.278, 0.300] | 0.228 [0.191, 0.263] | 0.483 [0.437, 0.528] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.40 [5.81, 7.01] | 0.412 [0.378, 0.440] | 0.967 [0.957, 0.978] | base |
| 6 | 10 | 0.280 [0.271, 0.290] | 0.230 [0.187, 0.269] | 0.489 [0.446, 0.533] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.94 [6.20, 7.67] | 0.407 [0.372, 0.439] | 0.969 [0.957, 0.981] | -0.009 [-0.015, -0.002] |
| 7 | 10 | 0.272 [0.261, 0.281] | 0.256 [0.198, 0.307] | 0.472 [0.423, 0.528] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 7.37 [6.51, 8.23] | 0.430 [0.391, 0.466] | 0.969 [0.957, 0.980] | -0.018 [-0.025, -0.009] |

heard3Share: rises as sigmaShadowDb rises over 3 to 7 dB; range effect 0.026.

- aisleCorrect (trilateration): no effect was detected within the swept range (3 to 7 dB); every level mean lies inside the base interval.
- wrongAisle (trilateration): no effect was detected within the swept range (3 to 7 dB); every level mean lies inside the base interval.
- aisleCorrect (weightedCentroid): falls as sigmaShadowDb rises over 3 to 7 dB; range effect 0.053.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (3 to 7 dB); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).

## Factor `sigmaFastDb` (dB)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2 | 10 | 0.299 [0.264, 0.342] | 0.196 [0.165, 0.233] | 0.343 [0.279, 0.410] | 0.162 [0.109, 0.217] | 0.153 [0.099, 0.204] | 7.66 [7.23, 8.19] | 0.129 [0.114, 0.146] | 0.887 [0.844, 0.929] | 0.012 [-0.016, 0.048] |
| 2.75 | 10 | 0.289 [0.249, 0.332] | 0.199 [0.166, 0.234] | 0.392 [0.334, 0.449] | 0.120 [0.080, 0.164] | 0.113 [0.076, 0.154] | 7.88 [7.44, 8.32] | 0.136 [0.119, 0.154] | 0.930 [0.902, 0.958] | 0.002 [-0.041, 0.043] |
| 3.5 (base) | 10 | 0.287 [0.260, 0.318] | 0.208 [0.164, 0.255] | 0.428 [0.376, 0.481] | 0.077 [0.053, 0.100] | 0.071 [0.048, 0.093] | 8.14 [7.52, 8.76] | 0.141 [0.123, 0.159] | 0.967 [0.957, 0.978] | base |
| 4.25 | 10 | 0.307 [0.269, 0.347] | 0.201 [0.157, 0.251] | 0.444 [0.397, 0.492] | 0.048 [0.034, 0.061] | 0.044 [0.031, 0.057] | 8.20 [7.52, 8.86] | 0.147 [0.134, 0.163] | 0.982 [0.974, 0.987] | 0.020 [0.004, 0.043] |
| 5 | 10 | 0.322 [0.283, 0.363] | 0.189 [0.154, 0.230] | 0.459 [0.420, 0.502] | 0.030 [0.022, 0.038] | 0.027 [0.020, 0.035] | 8.16 [7.53, 8.81] | 0.156 [0.142, 0.170] | 0.989 [0.985, 0.993] | 0.034 [0.003, 0.075] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2 | 10 | 0.298 [0.286, 0.310] | 0.214 [0.173, 0.253] | 0.483 [0.432, 0.534] | 0.006 [0.000, 0.017] | 0.006 [0.000, 0.017] | 5.94 [5.31, 6.54] | 0.288 [0.255, 0.323] | 0.887 [0.844, 0.929] | 0.008 [0.003, 0.014] |
| 2.75 | 10 | 0.293 [0.282, 0.305] | 0.214 [0.175, 0.251] | 0.491 [0.445, 0.540] | 0.002 [0.000, 0.006] | 0.002 [0.000, 0.006] | 6.10 [5.48, 6.65] | 0.344 [0.312, 0.375] | 0.930 [0.902, 0.958] | 0.004 [0.001, 0.007] |
| 3.5 (base) | 10 | 0.289 [0.279, 0.300] | 0.228 [0.191, 0.262] | 0.483 [0.440, 0.530] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.40 [5.80, 7.00] | 0.412 [0.380, 0.439] | 0.967 [0.957, 0.978] | base |
| 4.25 | 10 | 0.287 [0.277, 0.298] | 0.212 [0.175, 0.250] | 0.501 [0.455, 0.544] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.65 [5.99, 7.31] | 0.459 [0.428, 0.488] | 0.982 [0.974, 0.987] | -0.002 [-0.008, 0.004] |
| 5 | 10 | 0.282 [0.273, 0.294] | 0.216 [0.176, 0.255] | 0.501 [0.456, 0.547] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 7.12 [6.41, 7.80] | 0.497 [0.473, 0.522] | 0.989 [0.985, 0.993] | -0.007 [-0.014, -0.000] |

heard3Share: rises as sigmaFastDb rises over 2 to 5 dB; range effect 0.102.

- aisleCorrect (trilateration): non-monotone response over 2 to 5 dB, level means (unsmoothed, in level order): 0.299, 0.289, 0.287, 0.307, 0.322.
- wrongAisle (trilateration): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- aisleCorrect (weightedCentroid): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (2 to 5 dB); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).

## Ranking of factors by range effect

The range effect is the difference between the largest and the smallest level mean. It depends on the swept range: a factor with a wide range looks important. The ranges are printed next to the effects.

Basis `radio`, ordered by heard3Share:

| factor | range swept | base | range effect heard3Share | heard3Share response |
|---|---|---|---|---|
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.102 | increasing |
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.026 | increasing |

Basis `trilateration`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.027 | 0.024 | flat |
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.018 | 0.034 | flat |

Basis `weightedCentroid`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.047 | 0.053 | flat |
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.016 | 0.015 | flat |

## Exploratory cells

None: every level has at least 10 seeds.

## Warnings

- none

## What this report does not contain

This report contains no accuracy target, no pass or fail verdict and no recommended beacon count.

The numbers say how the model reacts to the swept input, not how a building behaves.
