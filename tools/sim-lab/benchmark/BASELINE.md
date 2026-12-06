# Benchmark baseline

SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.

`baseline.json` is changed only by `simlab benchmark baseline --from RESULT --reason TEXT` in a reviewed commit (the revision then increases by one). History:

| revision | reason | corpus | suites | strategies |
|---|---|---|---|---|
| 1 | initial baseline, trilateration and weightedCentroid, simulated, produced locally in swift:6.2-noble (not on the CI runner) | `831d34f4c88b` | smoke, scoring | trilateration, weightedCentroid |

<!-- baseline-report:begin -->
# Positioning benchmark report: suite smoke

> **SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.**
>
> audit 6/6 checks passed; external cross-check missing
> No external real-data cross-check attached.
> Warning: SENSITIVITY STUDY ONLY: this run covers one layout and is not a score
> Warning: some cells have fewer than 10 seeds and are exploratory

## Run identity

- origin: `simulated`, suite `smoke`
- corpus 1.0.0, sha256 `831d34f4c88bfb9315933c035b04f596a28b496429dd00ad1e513ba0c0d30aac`
- simulator: simlab 0.1.0
- replay binary: indooro-replay, version not reported, sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`
- strategies: `trilateration` (trilateration-r1)
- runtime: not recorded (no run.json given)

## Headline (worst family)

Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled "worst family". The family that was worse is named in brackets.

| strategy | seeds/cell | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 | p95 |
|---|---|---|---|---|---|---|---|
| trilateration | 3 | 0.007 [0.000, 0.020] (mismatched) | 0.157 [0.132, 0.188] (matched) | 0.508 [0.456, 0.563] (mismatched) | 0.147 [0.071, 0.211] (mismatched) | 14.484 [13.239, 16.136] (mismatched) | 15.969 [13.424, 16.610] (mismatched) |

Gated metrics and provisional tolerances: aisleCorrect 0.01, wrongAisle 0.01, failureRate 0.01, jumpRate 0.01, p90 0.15, p95 0.15, standingJitter 0.1, timeToFirstFix 2, recoveryTime 3.

## Per scenario: trilateration

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 3 | 3 | 0.119 / 0.310 / 0.238 / 0.333 | 12.261 [11.481, 13.181] | 13.224 [12.304, 13.679] | 0.267 [0.200, 0.325] | 0.231 [0.189, 0.281] | 6.817 [3.200, 10.200] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 3 | 3 | 0.013 / 0.002 / 0.525 / 0.460 | 14.196 [13.113, 16.004] | 15.334 [13.362, 16.537] | 0.460 [0.406, 0.526] | 0.142 [0.084, 0.184] | 5.900 [4.300, 8.100] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 3 | 3 | 0.000 / 0.000 / 0.444 / 0.556 | 16.841 [13.459, 19.663] | 17.266 [13.467, 19.663] | 0.556 [0.467, 0.667] | 0.151 [0.000, 0.286] | 5.067 [1.100, 7.050] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 3 | 3 | 0.255 / 0.319 / 0.299 / 0.127 | 9.009 [8.130, 9.484] | 9.622 [8.793, 10.060] | 0.086 [0.020, 0.122] | 0.152 [0.140, 0.164] | 0.633 [0.400, 1.100] | 1.366 [1.047, 1.719] | n/a | n/a (0) | n/a (0) |
| standing | matched | 3 | 3 | 0.000 / 0.000 / 0.997 / 0.003 | 11.169 [9.343, 11.490] | 11.496 [9.628, 11.989] | 0.003 [0.000, 0.009] | 0.012 [0.000, 0.035] | 1.333 [0.400, 3.200] | 0.956 [0.454, 1.397] | n/a | n/a (0) | n/a (0) |
| straight | matched | 3 | 3 | 0.000 / 0.000 / 0.444 / 0.556 | 16.841 [13.459, 19.663] | 17.266 [13.467, 19.663] | 0.556 [0.467, 0.667] | 0.151 [0.000, 0.286] | 5.067 [1.100, 7.050] | n/a | n/a | n/a (0) | n/a (0) |

## Exploratory cells

Cells with fewer than 10 seeds: intervals are exploratory only.

| layout | scenario | world | strategy | seeds |
|---|---|---|---|---|
| demo-supermarket | aisle-change | nominal | trilateration | 3 |
| demo-supermarket | beacons-dead | nominal | trilateration | 3 |
| demo-supermarket | misplaced-beacon | nominal | trilateration | 3 |
| demo-supermarket | pause | nominal | trilateration | 3 |
| demo-supermarket | standing | nominal | trilateration | 3 |
| demo-supermarket | straight | nominal | trilateration | 3 |

## Audit

| check | result | details |
|---|---|---|
| blind-input | passed | runs=18, truthLinesPassed=0, truthLinesRemoved=1764 |
| no-shared-parameters | passed | strategies=['trilateration'] |
| mismatch-margin | passed |  |
| held-out | passed | scoringLayouts=3, scoringOnlyLayouts=['gen-a', 'gen-b', 'gen-c'], sharedLayouts=[], sharedParameterValues={}, sharedSeeds=[] |
| families | passed | headline=worse of the two families, never matched alone, matched=['standing', 'straight', 'aisle-change', 'pause', 'pass-beacon', 'u-turn'], mismatched=['beacons-dead', 'misplaced-beacon', 'crowd-body', 'device-offset', 'slow-interval', 'sparse-area', 'wrong-measured-power'] |
| external-cross-check | missing | No external real-data cross-check attached |
| labels | passed | label=SIMULATED: model prediction on synthetic recordings, not a measurement of the real system., origin=simulated |

A passing audit is necessary, not sufficient: the numbers above are model predictions on synthetic recordings.


# Positioning benchmark report: suite scoring

> **SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.**
>
> audit 6/6 checks passed; external cross-check missing
> No external real-data cross-check attached.

## Run identity

- origin: `simulated`, suite `scoring`
- corpus 1.0.0, sha256 `831d34f4c88bfb9315933c035b04f596a28b496429dd00ad1e513ba0c0d30aac`
- simulator: simlab 0.1.0
- replay binary: indooro-replay, version not reported, sha256 `c5ab681ebd7e1fdcc561497655a7c607fa02a3f7623280a292fce75d776e8124`
- strategies: `trilateration` (trilateration-r1), `weightedCentroid` (weightedCentroid-r1)
- runtime: not recorded (no run.json given)

## Headline (worst family)

Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled "worst family". The family that was worse is named in brackets.

| strategy | seeds/cell | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 | p95 |
|---|---|---|---|---|---|---|---|
| trilateration | 10 | 0.252 [0.239, 0.265] (mismatched) | 0.288 [0.265, 0.311] (matched) | 0.442 [0.434, 0.450] (mismatched) | 0.161 [0.149, 0.173] (mismatched) | 9.593 [9.345, 9.850] (mismatched) | 11.217 [11.013, 11.454] (mismatched) |
| weightedCentroid | 10 | 0.480 [0.471, 0.489] (mismatched) | 0.326 [0.316, 0.336] (mismatched) | 0.085 [0.077, 0.092] (mismatched) | 0.421 [0.410, 0.433] (mismatched) | 7.890 [7.632, 8.090] (mismatched) | 10.448 [10.004, 10.689] (mismatched) |

Gated metrics and provisional tolerances: aisleCorrect 0.01, wrongAisle 0.01, failureRate 0.01, jumpRate 0.01, p90 0.15, p95 0.15, standingJitter 0.1, timeToFirstFix 2, recoveryTime 3.

## Per scenario: trilateration

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 10 | 60 | 0.412 / 0.249 / 0.018 / 0.320 | 8.273 [7.875, 8.987] | 9.978 [9.355, 10.393] | 0.314 [0.297, 0.333] | 0.184 [0.162, 0.205] | 2.445 [1.987, 2.917] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 10 | 60 | 0.345 / 0.298 / 0.010 / 0.347 | 9.081 [8.564, 9.593] | 10.440 [10.113, 10.749] | 0.347 [0.330, 0.365] | 0.169 [0.156, 0.182] | 5.267 [3.328, 7.722] | n/a | 8.028 [6.886, 9.214] | n/a (0) | n/a (0) |
| crowd-body | mismatched | 10 | 60 | 0.328 / 0.303 / 0.065 / 0.304 | 8.795 [8.499, 9.033] | 10.405 [10.017, 10.813] | 0.262 [0.251, 0.273] | 0.178 [0.170, 0.185] | 1.153 [0.861, 1.491] | 1.336 [1.147, 1.531] | n/a | n/a (0) | n/a (0) |
| device-offset | mismatched | 10 | 60 | 0.086 / 0.230 / 0.001 / 0.682 | 13.061 [12.399, 13.238] | 13.837 [13.257, 14.221] | 0.682 [0.665, 0.700] | 0.116 [0.067, 0.172] | 6.385 [4.629, 8.092] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 10 | 60 | 0.387 / 0.273 / 0.006 / 0.334 | 8.207 [7.643, 9.036] | 9.884 [9.021, 10.199] | 0.334 [0.306, 0.362] | 0.145 [0.125, 0.166] | 2.080 [1.552, 2.634] | n/a | n/a | n/a (0) | n/a (0) |
| pass-beacon | matched | 10 | 60 | 0.097 / 0.497 / 0.192 / 0.214 | 7.346 [6.222, 8.858] | 8.500 [7.270, 9.608] | 0.214 [0.150, 0.283] | 0.156 [0.000, 0.312] | 1.070 [0.762, 1.445] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 10 | 60 | 0.338 / 0.297 / 0.059 / 0.306 | 9.001 [8.703, 9.261] | 10.337 [10.025, 10.784] | 0.264 [0.253, 0.275] | 0.163 [0.156, 0.172] | 1.374 [0.995, 1.788] | 1.093 [0.899, 1.299] | n/a | n/a (0) | n/a (0) |
| slow-interval | mismatched | 10 | 60 | 0.293 / 0.259 / 0.005 / 0.443 | 8.681 [7.961, 9.643] | 10.328 [9.512, 11.310] | 0.443 [0.416, 0.468] | 0.183 [0.155, 0.212] | 2.827 [2.057, 3.661] | n/a | n/a | n/a (0) | n/a (0) |
| sparse-area | mismatched | 10 | 60 | 0.278 / 0.220 / 0.113 / 0.389 | 10.407 [9.710, 10.967] | 12.379 [11.413, 13.153] | 0.360 [0.339, 0.384] | 0.154 [0.135, 0.173] | 6.093 [5.129, 7.105] | n/a | n/a | n/a (0) | n/a (0) |
| standing | matched | 10 | 60 | 0.647 / 0.149 / 0.000 / 0.204 | 7.319 [6.316, 8.028] | 8.564 [7.647, 9.429] | 0.204 [0.152, 0.257] | 0.064 [0.047, 0.084] | 4.158 [1.929, 6.767] | 2.030 [1.707, 2.361] | n/a | n/a (0) | n/a (0) |
| straight | matched | 10 | 60 | 0.391 / 0.269 / 0.006 / 0.334 | 8.227 [7.618, 9.066] | 9.884 [9.024, 10.311] | 0.334 [0.306, 0.361] | 0.145 [0.124, 0.167] | 2.080 [1.575, 2.651] | n/a | n/a | n/a (0) | n/a (0) |
| u-turn | matched | 10 | 60 | 0.391 / 0.266 / 0.010 / 0.333 | 8.789 [8.064, 9.523] | 10.214 [9.402, 10.641] | 0.333 [0.310, 0.356] | 0.203 [0.154, 0.261] | 3.336 [2.492, 4.190] | n/a | n/a | n/a (0) | n/a (0) |
| wrong-measured-power | mismatched | 10 | 60 | 0.048 / 0.285 / 0.001 / 0.666 | 15.115 [14.221, 15.442] | 16.207 [15.370, 17.170] | 0.666 [0.645, 0.686] | 0.183 [0.118, 0.254] | 8.767 [7.159, 10.334] | n/a | n/a | n/a (0) | n/a (0) |

## Per scenario: weightedCentroid

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 10 | 60 | 0.487 / 0.387 / 0.075 / 0.051 | 7.211 [6.975, 7.538] | 8.830 [8.336, 9.534] | 0.048 [0.038, 0.057] | 0.404 [0.384, 0.424] | 0.384 [0.371, 0.396] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 10 | 60 | 0.492 / 0.387 / 0.085 / 0.037 | 8.784 [8.362, 9.192] | 11.684 [10.896, 12.500] | 0.037 [0.026, 0.048] | 0.406 [0.392, 0.420] | 0.391 [0.377, 0.400] | n/a | 5.520 [5.040, 6.280] | n/a (0) | n/a (0) |
| crowd-body | mismatched | 10 | 60 | 0.514 / 0.366 / 0.087 / 0.032 | 6.886 [6.620, 7.123] | 8.500 [8.062, 8.933] | 0.027 [0.020, 0.033] | 0.416 [0.404, 0.427] | 0.400 [0.400, 0.400] | 1.810 [1.634, 1.998] | n/a | n/a (0) | n/a (0) |
| device-offset | mismatched | 10 | 60 | 0.429 / 0.288 / 0.066 / 0.217 | 7.359 [7.110, 7.736] | 10.113 [8.510, 11.488] | 0.217 [0.190, 0.247] | 0.334 [0.296, 0.374] | 0.364 [0.342, 0.384] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 10 | 60 | 0.554 / 0.286 / 0.107 / 0.053 | 7.563 [7.175, 8.139] | 10.177 [8.944, 11.242] | 0.053 [0.034, 0.069] | 0.431 [0.398, 0.463] | 0.385 [0.370, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| pass-beacon | matched | 10 | 60 | 0.472 / 0.111 / 0.417 / 0.000 | 2.691 [1.823, 4.112] | 4.280 [2.569, 11.105] | 0.000 [0.000, 0.000] | 0.263 [0.150, 0.375] | 0.400 [0.400, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 10 | 60 | 0.552 / 0.336 / 0.079 / 0.033 | 6.045 [5.966, 6.200] | 7.302 [7.062, 7.566] | 0.028 [0.021, 0.034] | 0.380 [0.369, 0.392] | 0.400 [0.400, 0.400] | 1.415 [1.281, 1.561] | n/a | n/a (0) | n/a (0) |
| slow-interval | mismatched | 10 | 60 | 0.527 / 0.298 / 0.084 / 0.092 | 7.663 [7.187, 8.408] | 10.745 [9.361, 12.373] | 0.092 [0.064, 0.123] | 0.461 [0.422, 0.499] | 0.390 [0.375, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| sparse-area | mismatched | 10 | 60 | 0.290 / 0.371 / 0.207 / 0.131 | 9.548 [9.048, 9.949] | 12.305 [11.276, 13.246] | 0.114 [0.091, 0.138] | 0.466 [0.428, 0.506] | 0.331 [0.306, 0.354] | n/a | n/a | n/a (0) | n/a (0) |
| standing | matched | 10 | 60 | 0.759 / 0.168 / 0.068 / 0.004 | 8.500 [8.007, 8.502] | 9.705 [8.500, 11.156] | 0.004 [0.001, 0.008] | 0.298 [0.258, 0.339] | 0.390 [0.375, 0.400] | 2.229 [1.922, 2.580] | n/a | n/a (0) | n/a (0) |
| straight | matched | 10 | 60 | 0.554 / 0.286 / 0.107 / 0.053 | 7.563 [7.176, 8.139] | 10.177 [9.002, 11.494] | 0.053 [0.035, 0.070] | 0.431 [0.399, 0.462] | 0.385 [0.370, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| u-turn | matched | 10 | 60 | 0.577 / 0.330 / 0.069 / 0.024 | 6.609 [6.430, 6.835] | 7.926 [7.548, 8.500] | 0.024 [0.017, 0.032] | 0.389 [0.360, 0.418] | 0.395 [0.385, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| wrong-measured-power | mismatched | 10 | 60 | 0.554 / 0.286 / 0.107 / 0.053 | 7.563 [7.176, 8.139] | 10.177 [9.044, 11.495] | 0.053 [0.036, 0.070] | 0.431 [0.399, 0.464] | 0.385 [0.370, 0.400] | n/a | n/a | n/a (0) | n/a (0) |

## Paired strategy differences

Per-recording differences (b minus a) over identical recordings, 95 % bootstrap interval.

| a | b | group | failureRate | aisleCorrect | wrongAisle | p90 | jumpRate |
|---|---|---|---|---|---|---|---|
| trilateration | weightedCentroid | family matched | -0.251 [-0.267, -0.235] | 0.188 [0.163, 0.211] | -0.018 [-0.044, 0.008] | -1.220 [-1.456, -0.929] | 0.237 [0.200, 0.275] |
| trilateration | weightedCentroid | family mismatched | -0.357 [-0.368, -0.347] | 0.228 [0.213, 0.243] | 0.059 [0.044, 0.074] | -1.703 [-2.030, -1.402] | 0.270 [0.249, 0.290] |
| trilateration | weightedCentroid | aisle-change | -0.266 [-0.282, -0.250] | 0.075 [0.048, 0.100] | 0.138 [0.109, 0.167] | -1.063 [-1.826, -0.573] | 0.223 [0.192, 0.253] |
| trilateration | weightedCentroid | beacons-dead | -0.311 [-0.326, -0.295] | 0.146 [0.111, 0.181] | 0.089 [0.052, 0.129] | -0.297 [-0.937, 0.347] | 0.237 [0.217, 0.257] |
| trilateration | weightedCentroid | crowd-body | -0.235 [-0.246, -0.224] | 0.186 [0.164, 0.208] | 0.064 [0.043, 0.084] | -1.909 [-2.259, -1.584] | 0.238 [0.225, 0.251] |
| trilateration | weightedCentroid | device-offset | -0.465 [-0.496, -0.432] | 0.342 [0.308, 0.377] | 0.058 [0.020, 0.094] | -5.702 [-6.107, -4.858] | 0.271 [0.161, 0.376] |
| trilateration | weightedCentroid | misplaced-beacon | -0.281 [-0.312, -0.246] | 0.168 [0.117, 0.215] | 0.013 [-0.039, 0.063] | -0.644 [-1.491, 0.164] | 0.297 [0.263, 0.333] |
| trilateration | weightedCentroid | pass-beacon | -0.214 [-0.278, -0.156] | 0.375 [0.280, 0.472] | -0.386 [-0.494, -0.286] | -4.655 [-6.095, -2.994] | 0.256 [-0.031, 0.531] |
| trilateration | weightedCentroid | pause | -0.236 [-0.246, -0.225] | 0.214 [0.194, 0.233] | 0.039 [0.019, 0.059] | -2.956 [-3.186, -2.634] | 0.217 [0.202, 0.231] |
| trilateration | weightedCentroid | slow-interval | -0.351 [-0.386, -0.313] | 0.234 [0.174, 0.289] | 0.039 [-0.011, 0.087] | -1.018 [-2.049, 0.066] | 0.303 [0.256, 0.346] |
| trilateration | weightedCentroid | sparse-area | -0.246 [-0.279, -0.213] | 0.012 [-0.027, 0.051] | 0.152 [0.116, 0.192] | -0.860 [-1.562, -0.079] | 0.334 [0.303, 0.365] |
| trilateration | weightedCentroid | standing | -0.200 [-0.250, -0.154] | 0.113 [0.050, 0.176] | 0.019 [-0.051, 0.088] | 1.181 [0.330, 2.105] | 0.237 [0.194, 0.280] |
| trilateration | weightedCentroid | straight | -0.281 [-0.313, -0.247] | 0.163 [0.114, 0.212] | 0.017 [-0.036, 0.070] | -0.664 [-1.522, 0.150] | 0.297 [0.264, 0.331] |
| trilateration | weightedCentroid | u-turn | -0.309 [-0.333, -0.285] | 0.186 [0.136, 0.236] | 0.064 [0.006, 0.118] | -2.180 [-2.906, -1.469] | 0.199 [0.128, 0.260] |
| trilateration | weightedCentroid | wrong-measured-power | -0.613 [-0.639, -0.587] | 0.506 [0.468, 0.544] | 0.002 [-0.040, 0.042] | -7.552 [-8.143, -6.370] | 0.204 [0.108, 0.306] |

## Exploratory cells

none

## Audit

| check | result | details |
|---|---|---|
| blind-input | passed | runs=780, truthLinesPassed=0, truthLinesRemoved=54660 |
| no-shared-parameters | passed | strategies=['trilateration', 'weightedCentroid'] |
| mismatch-margin | passed |  |
| held-out | passed | scoringLayouts=3, scoringOnlyLayouts=['gen-a', 'gen-b', 'gen-c'], sharedLayouts=[], sharedParameterValues={}, sharedSeeds=[] |
| families | passed | headline=worse of the two families, never matched alone, matched=['standing', 'straight', 'aisle-change', 'pause', 'pass-beacon', 'u-turn'], mismatched=['beacons-dead', 'misplaced-beacon', 'crowd-body', 'device-offset', 'slow-interval', 'sparse-area', 'wrong-measured-power'] |
| external-cross-check | missing | No external real-data cross-check attached |
| labels | passed | label=SIMULATED: model prediction on synthetic recordings, not a measurement of the real system., origin=simulated |

A passing audit is necessary, not sufficient: the numbers above are model predictions on synthetic recordings.
<!-- baseline-report:end -->
