# Sensitivity study: adv-interval

**SIMULATED sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.**

Local response around the base point, not a forecast.

Advertising interval 0.1 to 0.9 s around the nominal 0.5 s.

## Identity

- origin: `simulated`, kind: `sensitivity-study`, schema `indooro-sensitivity-result/1`
- study: `adv-interval`, sha256 `d92c7bf4f272214a1c2701639ba7660a0c18695a923cacc0466eaf9f5aaac2fd`
- corpus (study, world, layouts, scenarios): sha256 `912bc102b90155cb93f25f18fe9de9d28e4a35fb4b67fe0130911e78621de0af`
- simlab 0.1.0
- replay binary: `indooro-replay` sha256 `2d6c5a83b11c8a6fae673c75f4a016e22caad267e57dbb8036397fd98322de1e`
- layouts (2): `builtin:demo-supermarket`, `builtin:testroom`
- scenarios: `standing`, `straight`, `aisle-change`, `pause`; world `nominal`
- seeds (10): 2001 to 2010
- design: `oat`
- recordings: 400; bootstrap: 2000 resamples, seed 20261205
- strategies: `trilateration`, `weightedCentroid`

- run time (from run.json): 229.59 s with 2 jobs

## Base point and varied parameters

| factor | unit | base | levels | valid range | simulator parameter | evidence class | variant |
|---|---|---|---|---|---|---|---|
| `advIntervalS` | s | 0.5 | 0.1, 0.25, 0.5, 0.7, 0.9 | 0.1 to 2 | `adv_interval_s` | assumption | - |

- `advIntervalS`: The simulator has only loss_base for packet loss: the interval acts through averaging and freshness, collisions are not modelled.

## Factor `advIntervalS` (s)

Strategy `trilateration` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 0.1 | 10 | 0.286 [0.247, 0.331] | 0.195 [0.163, 0.238] | 0.514 [0.469, 0.557] | 0.005 [0.002, 0.008] | 0.005 [0.002, 0.008] | 8.49 [7.95, 9.02] | 0.124 [0.114, 0.135] | 0.998 [0.995, 1.000] | -0.002 [-0.053, 0.053] |
| 0.25 | 10 | 0.288 [0.243, 0.334] | 0.184 [0.152, 0.226] | 0.500 [0.445, 0.550] | 0.029 [0.016, 0.042] | 0.026 [0.014, 0.039] | 8.19 [7.73, 8.67] | 0.128 [0.114, 0.145] | 0.989 [0.984, 0.995] | 0.000 [-0.054, 0.051] |
| 0.5 (base) | 10 | 0.287 [0.257, 0.319] | 0.208 [0.164, 0.255] | 0.428 [0.373, 0.479] | 0.077 [0.054, 0.102] | 0.071 [0.047, 0.093] | 8.14 [7.53, 8.76] | 0.141 [0.122, 0.158] | 0.967 [0.957, 0.978] | base |
| 0.7 | 10 | 0.332 [0.288, 0.377] | 0.186 [0.148, 0.232] | 0.359 [0.309, 0.411] | 0.123 [0.090, 0.165] | 0.116 [0.082, 0.157] | 8.16 [7.64, 8.64] | 0.146 [0.129, 0.162] | 0.941 [0.910, 0.967] | 0.044 [0.009, 0.087] |
| 0.9 | 10 | 0.298 [0.247, 0.350] | 0.192 [0.146, 0.245] | 0.324 [0.249, 0.405] | 0.186 [0.133, 0.238] | 0.172 [0.125, 0.220] | 7.98 [7.42, 8.52] | 0.128 [0.106, 0.149] | 0.896 [0.850, 0.939] | 0.010 [-0.057, 0.075] |

Strategy `weightedCentroid` (the four aisle shares always sum to 1):

| level | n seeds | aisle correct | wrong aisle | undecided | failed | failure rate | P90 (m) | jump rate | heard3Share | vs base (aisle correct) |
|---|---|---|---|---|---|---|---|---|---|---|
| 0.1 | 10 | 0.333 [0.300, 0.376] | 0.219 [0.179, 0.256] | 0.448 [0.416, 0.487] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.31 [5.60, 7.07] | 0.335 [0.302, 0.374] | 0.998 [0.995, 1.000] | 0.044 [0.015, 0.081] |
| 0.25 | 10 | 0.299 [0.291, 0.307] | 0.204 [0.158, 0.249] | 0.498 [0.450, 0.545] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.31 [5.61, 6.98] | 0.366 [0.317, 0.422] | 0.989 [0.984, 0.995] | 0.009 [0.002, 0.016] |
| 0.5 (base) | 10 | 0.289 [0.278, 0.300] | 0.228 [0.191, 0.264] | 0.483 [0.440, 0.526] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 6.40 [5.77, 7.00] | 0.412 [0.380, 0.439] | 0.967 [0.957, 0.978] | base |
| 0.7 | 10 | 0.293 [0.282, 0.303] | 0.244 [0.207, 0.274] | 0.461 [0.422, 0.502] | 0.003 [0.000, 0.008] | 0.003 [0.000, 0.008] | 6.36 [5.84, 6.90] | 0.410 [0.379, 0.442] | 0.941 [0.910, 0.967] | 0.004 [-0.002, 0.010] |
| 0.9 | 10 | 0.298 [0.276, 0.332] | 0.250 [0.209, 0.286] | 0.447 [0.415, 0.484] | 0.005 [0.000, 0.013] | 0.005 [0.001, 0.013] | 6.44 [5.58, 7.24] | 0.412 [0.369, 0.449] | 0.896 [0.850, 0.939] | 0.008 [-0.012, 0.040] |

heard3Share: falls as advIntervalS rises over 0.1 to 0.9 s; range effect 0.102.

- aisleCorrect (trilateration): non-monotone response over 0.1 to 0.9 s, level means (unsmoothed, in level order): 0.286, 0.288, 0.287, 0.332, 0.298.
- wrongAisle (trilateration): no effect was detected within the swept range (0.1 to 0.9 s); every level mean lies inside the base interval.
- aisleCorrect (weightedCentroid): non-monotone response over 0.1 to 0.9 s, level means (unsmoothed, in level order): 0.333, 0.299, 0.289, 0.293, 0.298.
- wrongAisle (weightedCentroid): no effect was detected within the swept range (0.1 to 0.9 s); every level mean lies inside the base interval.
- Read the four aisle shares together: a falling wrong-aisle share can come from epochs that get no estimate at all (the failed share rises).

## Ranking of factors by range effect

The range effect is the difference between the largest and the smallest level mean. It depends on the swept range: a factor with a wide range looks important. The ranges are printed next to the effects.

Basis `radio`, ordered by heard3Share:

| factor | range swept | base | range effect heard3Share | heard3Share response |
|---|---|---|---|---|
| `advIntervalS` | 0.1 to 0.9 s | 0.5 | 0.102 | decreasing |

Basis `trilateration`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `advIntervalS` | 0.1 to 0.9 s | 0.5 | 0.024 | 0.046 | flat |

Basis `weightedCentroid`, ordered by wrongAisle, aisleCorrect:

| factor | range swept | base | range effect wrongAisle | range effect aisleCorrect | wrongAisle response |
|---|---|---|---|---|---|
| `advIntervalS` | 0.1 to 0.9 s | 0.5 | 0.046 | 0.044 | flat |

## Exploratory cells

None: every level has at least 10 seeds.

## Warnings

- advIntervalS acts through averaging and freshness only; packet collisions are not modelled

## What this report does not contain

This report contains no accuracy target, no pass or fail verdict and no recommended beacon count.

The numbers say how the model reacts to the swept input, not how a building behaves.
