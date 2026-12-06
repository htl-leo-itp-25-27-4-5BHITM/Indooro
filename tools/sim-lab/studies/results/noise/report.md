# Sensitivity study: noise

**SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.**

Local response around the base point, not a forecast.

Radio noise: slow shadowing and per-packet fading, each varied alone (two factors, one-at-a-time).

## Identity

- origin: `simulated`, kind: `sensitivity-study`, schema `indooro-sensitivity-result/1`
- study: `noise`, sha256 `c0aa2988c05b454f27c562abde6361a863b414055ca8e5e47426f228cfa22ca4`
- corpus (study, world, layouts, scenarios): sha256 `17b87d95392446018b22e45390925fe266f9c7ea1342763085add067720d7164`
- simlab 0.1.0
- replay binary: `indooro-replay` sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`
- layouts (2): `builtin:demo-supermarket`, `builtin:testroom`
- scenarios: `standing`, `straight`, `aisle-change`, `pause`; world `nominal`
- seeds (10): 2001 to 2010
- design: `oat`
- recordings: 720; bootstrap: 2000 resamples, seed 20261205
- strategies: `trilateration`, `weightedCentroid`

- run time (from run.json): 225.771 s with 2 jobs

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
| 3 | 10 | 0.219 [0.189, 0.256] | 0.235 [0.187, 0.283] | 0.294 [0.256, 0.329] | 0.253 [0.208, 0.296] | 0.234 [0.191, 0.279] | 7.23 [6.95, 7.49] | 0.110 [0.079, 0.156] | 0.942 [0.924, 0.963] | -0.023 [-0.052, -0.003] |
| 4 | 10 | 0.223 [0.194, 0.259] | 0.222 [0.173, 0.276] | 0.321 [0.258, 0.384] | 0.234 [0.185, 0.283] | 0.217 [0.167, 0.266] | 7.44 [7.19, 7.70] | 0.129 [0.100, 0.162] | 0.955 [0.936, 0.972] | -0.019 [-0.049, 0.002] |
| 5 (base) | 10 | 0.242 [0.209, 0.281] | 0.220 [0.176, 0.267] | 0.314 [0.237, 0.389] | 0.224 [0.165, 0.279] | 0.210 [0.151, 0.264] | 7.64 [7.21, 8.15] | 0.131 [0.108, 0.161] | 0.967 [0.957, 0.978] | base |
| 6 | 10 | 0.245 [0.193, 0.297] | 0.219 [0.175, 0.267] | 0.335 [0.261, 0.417] | 0.200 [0.147, 0.254] | 0.189 [0.139, 0.240] | 8.03 [7.54, 8.57] | 0.122 [0.108, 0.139] | 0.969 [0.957, 0.981] | 0.003 [-0.041, 0.052] |
| 7 | 10 | 0.245 [0.191, 0.292] | 0.205 [0.154, 0.257] | 0.377 [0.296, 0.471] | 0.173 [0.117, 0.232] | 0.165 [0.115, 0.219] | 8.27 [7.64, 8.93] | 0.137 [0.121, 0.154] | 0.969 [0.957, 0.980] | 0.002 [-0.038, 0.051] |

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
| 2 | 10 | 0.230 [0.194, 0.271] | 0.200 [0.161, 0.245] | 0.268 [0.199, 0.342] | 0.302 [0.234, 0.367] | 0.280 [0.211, 0.343] | 6.72 [6.30, 7.17] | 0.122 [0.098, 0.159] | 0.887 [0.844, 0.929] | -0.013 [-0.055, 0.024] |
| 2.75 | 10 | 0.226 [0.199, 0.262] | 0.206 [0.174, 0.242] | 0.300 [0.214, 0.388] | 0.268 [0.206, 0.328] | 0.249 [0.190, 0.310] | 7.12 [6.76, 7.52] | 0.114 [0.089, 0.147] | 0.930 [0.902, 0.958] | -0.016 [-0.050, 0.006] |
| 3.5 (base) | 10 | 0.242 [0.209, 0.281] | 0.220 [0.179, 0.267] | 0.314 [0.241, 0.392] | 0.224 [0.163, 0.279] | 0.210 [0.153, 0.263] | 7.64 [7.19, 8.13] | 0.131 [0.109, 0.160] | 0.967 [0.957, 0.978] | base |
| 4.25 | 10 | 0.259 [0.220, 0.297] | 0.228 [0.186, 0.274] | 0.344 [0.284, 0.408] | 0.169 [0.121, 0.216] | 0.158 [0.111, 0.207] | 7.95 [7.54, 8.36] | 0.131 [0.113, 0.150] | 0.982 [0.974, 0.987] | 0.017 [-0.012, 0.054] |
| 5 | 10 | 0.259 [0.202, 0.309] | 0.244 [0.186, 0.300] | 0.372 [0.319, 0.432] | 0.125 [0.096, 0.153] | 0.117 [0.091, 0.142] | 8.03 [7.49, 8.60] | 0.141 [0.124, 0.158] | 0.989 [0.985, 0.993] | 0.017 [-0.027, 0.068] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 2 | 10 | 0.298 [0.286, 0.310] | 0.214 [0.173, 0.253] | 0.483 [0.432, 0.534] | 0.006 [0.000, 0.017] | 0.006 [0.000, 0.017] | 5.94 [5.31, 6.54] | 0.288 [0.255, 0.323] | 0.887 [0.844, 0.929] | 0.008 [0.003, 0.014] |
| 2.75 | 10 | 0.293 [0.282, 0.305] | 0.214 [0.175, 0.251] | 0.491 [0.445, 0.540] | 0.002 [0.000, 0.006] | 0.002 [0.000, 0.006] | 6.10 [5.48, 6.65] | 0.344 [0.312, 0.375] | 0.930 [0.902, 0.958] | 0.004 [0.001, 0.007] |
| 3.5 (base) | 10 | 0.289 [0.279, 0.300] | 0.228 [0.191, 0.262] | 0.483 [0.440, 0.530] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.40 [5.80, 7.00] | 0.412 [0.380, 0.439] | 0.967 [0.957, 0.978] | base |
| 4.25 | 10 | 0.287 [0.277, 0.298] | 0.212 [0.175, 0.250] | 0.501 [0.455, 0.544] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.65 [5.99, 7.31] | 0.459 [0.428, 0.488] | 0.982 [0.974, 0.987] | -0.002 [-0.008, 0.004] |
| 5 | 10 | 0.282 [0.273, 0.294] | 0.216 [0.176, 0.255] | 0.501 [0.456, 0.547] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 7.12 [6.41, 7.80] | 0.497 [0.473, 0.522] | 0.989 [0.985, 0.993] | -0.007 [-0.014, -0.000] |

heard3Share: rises as sigmaFastDb rises over 2 to 5 dB; range effect 0.102.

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
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.102 | increasing |
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.026 | increasing |

Basis `trilateration`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `sigmaFastDb` | 2 to 5 dB | 3.5 | 0.044 | 0.033 | flat |
| `sigmaShadowDb` | 3 to 7 dB | 5 | 0.029 | 0.026 | flat |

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
