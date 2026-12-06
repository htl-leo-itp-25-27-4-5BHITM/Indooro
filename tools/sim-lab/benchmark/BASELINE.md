# Benchmark baseline

SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.

`baseline.json` is changed only by `simlab benchmark baseline --from RESULT --reason TEXT` in a reviewed commit (the revision then increases by one). History:

| revision | reason | corpus | suites | strategies |
|---|---|---|---|---|
| 1 | initial baseline, trilateration and weightedCentroid, simulated, produced locally in swift:6.2-noble (not on the CI runner) | `831d34f4c88b` | smoke, scoring | trilateration, weightedCentroid |
| 2 | EP-04 fix-positioning-pipeline-defects: trilateration pipeline behaviour changed (beacon identity matching, reference RSSI, position age-out, time constants); trilateration-r1 to r2; simulated | `831d34f4c88b` | smoke, scoring | trilateration, weightedCentroid |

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
- replay binary: indooro-replay, version not reported, sha256 `f852aee23b9e8abdc0de3f86d452ad3b4d331ecfa6413ffa836b6f2965fa928c`
- strategies: `trilateration` (trilateration-r2)
- runtime: not recorded (no run.json given)

## Headline (worst family)

Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled "worst family". The family that was worse is named in brackets.

| strategy | seeds/cell | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 | p95 |
|---|---|---|---|---|---|---|---|
| trilateration | 3 | 0.010 [0.000, 0.023] (mismatched) | 0.114 [0.077, 0.158] (matched) | 0.134 [0.086, 0.182] (mismatched) | 0.177 [0.144, 0.213] (mismatched) | 15.443 [12.888, 16.244] (mismatched) | 16.317 [14.382, 16.900] (mismatched) |

Gated metrics and provisional tolerances: aisleCorrect 0.01, wrongAisle 0.01, failureRate 0.01, jumpRate 0.01, p90 0.15, p95 0.15, standingJitter 0.1, timeToFirstFix 2, recoveryTime 3.

## Per scenario: trilateration

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 3 | 3 | 0.220 / 0.250 / 0.363 / 0.167 | 11.373 [10.890, 11.779] | 12.757 [11.724, 13.447] | 0.125 [0.075, 0.212] | 0.227 [0.222, 0.233] | 2.617 [0.400, 4.250] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 3 | 3 | 0.019 / 0.004 / 0.820 / 0.157 | 15.393 [12.721, 16.244] | 16.290 [13.401, 17.025] | 0.157 [0.086, 0.241] | 0.195 [0.176, 0.208] | 1.933 [0.100, 5.300] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 3 | 3 | 0.000 / 0.000 / 0.889 / 0.111 | 16.033 [13.033, 16.412] | 16.347 [13.452, 16.495] | 0.111 [0.067, 0.200] | 0.159 [0.091, 0.231] | 0.867 [0.400, 1.100] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 3 | 3 | 0.426 / 0.206 / 0.328 / 0.039 | 8.170 [7.029, 8.489] | 8.936 [7.748, 9.528] | 0.018 [0.000, 0.048] | 0.184 [0.164, 0.207] | 0.400 [0.400, 0.400] | 1.694 [1.321, 1.896] | n/a | n/a (0) | n/a (0) |
| standing | matched | 3 | 3 | 0.072 / 0.000 / 0.928 / 0.000 | 11.030 [8.875, 11.362] | 11.307 [9.264, 11.816] | 0.000 [0.000, 0.000] | 0.050 [0.018, 0.114] | 0.400 [0.400, 0.400] | 2.219 [1.217, 4.200] | n/a | n/a (0) | n/a (0) |
| straight | matched | 3 | 3 | 0.000 / 0.000 / 0.889 / 0.111 | 16.033 [13.033, 16.412] | 16.347 [13.452, 16.495] | 0.111 [0.067, 0.200] | 0.159 [0.091, 0.231] | 0.867 [0.400, 1.100] | n/a | n/a | n/a (0) | n/a (0) |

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
- replay binary: indooro-replay, version not reported, sha256 `f852aee23b9e8abdc0de3f86d452ad3b4d331ecfa6413ffa836b6f2965fa928c`
- strategies: `trilateration` (trilateration-r2), `weightedCentroid` (weightedCentroid-r1)
- runtime: not recorded (no run.json given)

## Headline (worst family)

Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled "worst family". The family that was worse is named in brackets.

| strategy | seeds/cell | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 | p95 |
|---|---|---|---|---|---|---|---|
| trilateration | 10 | 0.285 [0.270, 0.299] (mismatched) | 0.320 [0.299, 0.342] (matched) | 0.362 [0.354, 0.370] (mismatched) | 0.169 [0.160, 0.179] (mismatched) | 7.446 [7.308, 7.612] (mismatched) | 9.168 [9.004, 9.387] (mismatched) |
| weightedCentroid | 10 | 0.480 [0.471, 0.489] (mismatched) | 0.326 [0.316, 0.336] (mismatched) | 0.085 [0.077, 0.092] (mismatched) | 0.421 [0.410, 0.433] (mismatched) | 7.890 [7.632, 8.090] (mismatched) | 10.448 [10.004, 10.689] (mismatched) |

Gated metrics and provisional tolerances: aisleCorrect 0.01, wrongAisle 0.01, failureRate 0.01, jumpRate 0.01, p90 0.15, p95 0.15, standingJitter 0.1, timeToFirstFix 2, recoveryTime 3.

## Per scenario: trilateration

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 10 | 60 | 0.419 / 0.255 / 0.018 / 0.309 | 6.962 [6.580, 7.268] | 8.143 [7.702, 8.721] | 0.302 [0.287, 0.319] | 0.212 [0.188, 0.234] | 2.006 [1.535, 2.468] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 10 | 60 | 0.307 / 0.349 / 0.014 / 0.330 | 6.945 [6.710, 7.128] | 8.296 [7.905, 8.661] | 0.330 [0.313, 0.347] | 0.189 [0.177, 0.202] | 4.352 [2.493, 6.916] | n/a | 7.251 [6.200, 8.318] | n/a (0) | n/a (0) |
| crowd-body | mismatched | 10 | 60 | 0.399 / 0.247 / 0.065 / 0.288 | 7.478 [7.229, 7.808] | 9.096 [8.694, 9.478] | 0.248 [0.237, 0.259] | 0.177 [0.169, 0.184] | 1.135 [0.855, 1.473] | 1.327 [1.163, 1.505] | n/a | n/a (0) | n/a (0) |
| device-offset | mismatched | 10 | 60 | 0.099 / 0.291 / 0.010 / 0.600 | 10.019 [9.459, 10.333] | 10.550 [10.121, 11.308] | 0.600 [0.579, 0.622] | 0.122 [0.078, 0.175] | 5.046 [3.890, 6.289] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 10 | 60 | 0.341 / 0.334 / 0.010 / 0.316 | 6.270 [6.118, 6.702] | 7.299 [6.633, 8.409] | 0.316 [0.290, 0.341] | 0.161 [0.138, 0.184] | 1.706 [1.256, 2.194] | n/a | n/a | n/a (0) | n/a (0) |
| pass-beacon | matched | 10 | 60 | 0.092 / 0.517 / 0.194 / 0.197 | 7.250 [6.765, 8.366] | 8.295 [7.092, 9.222] | 0.197 [0.142, 0.258] | 0.000 [0.000, 0.000] | 1.060 [0.791, 1.395] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 10 | 60 | 0.416 / 0.222 / 0.065 / 0.298 | 7.116 [6.821, 7.422] | 8.484 [8.202, 9.007] | 0.257 [0.247, 0.267] | 0.162 [0.155, 0.169] | 1.246 [0.861, 1.666] | 1.078 [0.956, 1.212] | n/a | n/a (0) | n/a (0) |
| slow-interval | mismatched | 10 | 60 | 0.354 / 0.242 / 0.008 / 0.396 | 6.122 [6.025, 6.387] | 6.922 [6.446, 7.827] | 0.396 [0.371, 0.419] | 0.186 [0.156, 0.215] | 2.709 [1.973, 3.501] | n/a | n/a | n/a (0) | n/a (0) |
| sparse-area | mismatched | 10 | 60 | 0.322 / 0.244 / 0.078 / 0.355 | 9.126 [8.452, 9.700] | 11.436 [10.689, 12.964] | 0.328 [0.319, 0.337] | 0.202 [0.181, 0.221] | 4.729 [3.990, 5.520] | n/a | n/a | n/a (0) | n/a (0) |
| standing | matched | 10 | 60 | 0.552 / 0.258 / 0.000 / 0.190 | 7.202 [6.299, 7.891] | 8.544 [7.625, 9.021] | 0.190 [0.141, 0.241] | 0.092 [0.075, 0.110] | 3.581 [1.551, 6.120] | 2.353 [2.001, 2.701] | n/a | n/a (0) | n/a (0) |
| straight | matched | 10 | 60 | 0.350 / 0.324 / 0.010 / 0.316 | 6.249 [6.095, 6.611] | 7.279 [6.611, 8.369] | 0.316 [0.291, 0.341] | 0.159 [0.137, 0.181] | 1.706 [1.254, 2.216] | n/a | n/a | n/a (0) | n/a (0) |
| u-turn | matched | 10 | 60 | 0.341 / 0.346 / 0.002 / 0.312 | 6.821 [6.548, 7.230] | 7.911 [7.239, 8.830] | 0.312 [0.290, 0.334] | 0.172 [0.145, 0.201] | 2.664 [1.871, 3.463] | n/a | n/a | n/a (0) | n/a (0) |
| wrong-measured-power | mismatched | 10 | 60 | 0.170 / 0.509 / 0.005 / 0.316 | 9.488 [8.877, 10.030] | 10.373 [10.111, 10.843] | 0.316 [0.290, 0.340] | 0.147 [0.127, 0.168] | 1.706 [1.253, 2.202] | n/a | n/a | n/a (0) | n/a (0) |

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
| trilateration | weightedCentroid | family matched | -0.236 [-0.251, -0.222] | 0.205 [0.185, 0.226] | -0.050 [-0.074, -0.025] | 0.107 [-0.168, 0.482] | 0.245 [0.224, 0.267] |
| trilateration | weightedCentroid | family mismatched | -0.277 [-0.288, -0.267] | 0.195 [0.181, 0.209] | 0.009 [-0.006, 0.024] | 0.444 [0.201, 0.653] | 0.271 [0.257, 0.284] |
| trilateration | weightedCentroid | aisle-change | -0.254 [-0.268, -0.240] | 0.068 [0.038, 0.098] | 0.132 [0.104, 0.160] | 0.248 [-0.093, 0.636] | 0.192 [0.162, 0.223] |
| trilateration | weightedCentroid | beacons-dead | -0.293 [-0.308, -0.278] | 0.184 [0.152, 0.217] | 0.038 [0.002, 0.074] | 1.839 [1.431, 2.266] | 0.216 [0.198, 0.235] |
| trilateration | weightedCentroid | crowd-body | -0.222 [-0.233, -0.210] | 0.115 [0.094, 0.135] | 0.119 [0.102, 0.138] | -0.592 [-0.909, -0.373] | 0.239 [0.226, 0.252] |
| trilateration | weightedCentroid | device-offset | -0.383 [-0.415, -0.350] | 0.330 [0.288, 0.366] | -0.003 [-0.041, 0.039] | -2.660 [-3.046, -1.980] | 0.288 [0.227, 0.342] |
| trilateration | weightedCentroid | misplaced-beacon | -0.263 [-0.292, -0.231] | 0.214 [0.176, 0.251] | -0.047 [-0.085, -0.009] | 1.293 [0.766, 1.888] | 0.281 [0.246, 0.317] |
| trilateration | weightedCentroid | pass-beacon | -0.197 [-0.256, -0.144] | 0.381 [0.305, 0.461] | -0.406 [-0.511, -0.306] | -4.559 [-5.791, -3.310] | 0.399 [0.258, 0.536] |
| trilateration | weightedCentroid | pause | -0.229 [-0.238, -0.219] | 0.136 [0.117, 0.156] | 0.114 [0.096, 0.134] | -1.071 [-1.316, -0.768] | 0.218 [0.206, 0.230] |
| trilateration | weightedCentroid | slow-interval | -0.305 [-0.341, -0.269] | 0.173 [0.124, 0.222] | 0.055 [0.012, 0.100] | 1.541 [0.985, 2.376] | 0.301 [0.256, 0.343] |
| trilateration | weightedCentroid | sparse-area | -0.214 [-0.239, -0.187] | -0.032 [-0.071, 0.008] | 0.127 [0.083, 0.174] | 0.422 [-0.229, 1.148] | 0.286 [0.251, 0.319] |
| trilateration | weightedCentroid | standing | -0.186 [-0.231, -0.141] | 0.207 [0.134, 0.285] | -0.089 [-0.163, -0.015] | 1.298 [0.461, 2.090] | 0.209 [0.164, 0.254] |
| trilateration | weightedCentroid | straight | -0.263 [-0.293, -0.231] | 0.204 [0.169, 0.239] | -0.038 [-0.076, 0.000] | 1.314 [0.849, 1.889] | 0.283 [0.249, 0.317] |
| trilateration | weightedCentroid | u-turn | -0.287 [-0.308, -0.265] | 0.236 [0.192, 0.281] | -0.016 [-0.056, 0.027] | -0.212 [-0.548, 0.092] | 0.222 [0.181, 0.263] |
| trilateration | weightedCentroid | wrong-measured-power | -0.263 [-0.292, -0.233] | 0.384 [0.347, 0.418] | -0.223 [-0.268, -0.179] | -1.925 [-2.649, -1.090] | 0.295 [0.255, 0.332] |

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
