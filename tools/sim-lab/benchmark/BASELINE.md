# Benchmark baseline

SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.

`baseline.json` is changed only by `simlab benchmark baseline --from RESULT --reason TEXT` in a reviewed commit (the revision then increases by one). History:

| revision | reason | corpus | suites | strategies |
|---|---|---|---|---|
| 1 | initial baseline, trilateration and weightedCentroid, simulated, produced locally in swift:6.2-noble (not on the CI runner) | `831d34f4c88b` | smoke, scoring | trilateration, weightedCentroid |
| 2 | EP-04 fix-positioning-pipeline-defects: trilateration pipeline behaviour changed (beacon identity matching, reference RSSI, position age-out, time constants); trilateration-r1 to r2; simulated | `831d34f4c88b` | smoke, scoring | trilateration, weightedCentroid |
| 3 | EP-06 add-grid-bayes-position-estimator: gridBayes-r1 added to the scoring suite; held-out world heldout-1 p1m_dbm -63.0 to -60.5 (so that its mismatch cells exceed the 4 dB margin of the gridBayes default -65), corpus 1.1.0 (hash changed, smoke and scoring re-run, trilateration and weightedCentroid behaviour unchanged); simulated | `03f260b982ad` | smoke, scoring | gridBayes, trilateration, weightedCentroid |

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
- corpus 1.1.0, sha256 `03f260b982ad33c0e9a80827f37ff2eee04ece864887cebe6c1c4d75bd3f12c4`
- simulator: simlab 0.1.0
- replay binary: indooro-replay, version not reported, sha256 `bbf6c459aead6481e7ca84973d921bda4c8b00712ae19b59230b642563875e01`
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
- corpus 1.1.0, sha256 `03f260b982ad33c0e9a80827f37ff2eee04ece864887cebe6c1c4d75bd3f12c4`
- simulator: simlab 0.1.0
- replay binary: indooro-replay, version not reported, sha256 `bbf6c459aead6481e7ca84973d921bda4c8b00712ae19b59230b642563875e01`
- strategies: `trilateration` (trilateration-r2), `weightedCentroid` (weightedCentroid-r1), `gridBayes` (gridBayes-r1)
- runtime: not recorded (no run.json given)

## Headline (worst family)

Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled "worst family". The family that was worse is named in brackets.

| strategy | seeds/cell | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 | p95 |
|---|---|---|---|---|---|---|---|
| trilateration | 10 | 0.232 [0.220, 0.244] (mismatched) | 0.398 [0.379, 0.419] (matched) | 0.349 [0.342, 0.357] (mismatched) | 0.160 [0.152, 0.170] (mismatched) | 7.681 [7.525, 7.851] (mismatched) | 9.428 [9.231, 9.651] (mismatched) |
| weightedCentroid | 10 | 0.481 [0.472, 0.489] (mismatched) | 0.327 [0.318, 0.338] (mismatched) | 0.083 [0.076, 0.091] (mismatched) | 0.422 [0.411, 0.433] (mismatched) | 8.020 [7.796, 8.213] (mismatched) | 10.485 [10.067, 10.764] (mismatched) |
| gridBayes | 10 | 0.674 [0.653, 0.695] (mismatched) | 0.207 [0.186, 0.229] (mismatched) | 0.061 [0.052, 0.069] (mismatched) | 0.009 [0.007, 0.012] (mismatched) | 7.211 [7.071, 8.062] (matched) | 9.434 [9.000, 10.050] (matched) |

Gated metrics and provisional tolerances: aisleCorrect 0.01, wrongAisle 0.01, failureRate 0.01, jumpRate 0.01, p90 0.15, p95 0.15, standingJitter 0.1, timeToFirstFix 2, recoveryTime 3.

## Per scenario: trilateration

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 10 | 60 | 0.344 / 0.329 / 0.018 / 0.309 | 7.214 [6.988, 7.507] | 8.309 [8.035, 8.823] | 0.302 [0.287, 0.319] | 0.197 [0.174, 0.219] | 2.006 [1.535, 2.468] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 10 | 60 | 0.206 / 0.454 / 0.010 / 0.330 | 7.199 [6.960, 7.464] | 8.536 [8.116, 9.022] | 0.330 [0.313, 0.347] | 0.176 [0.164, 0.188] | 4.352 [2.493, 6.916] | n/a | 10.542 [8.097, 12.083] | n/a (0) | n/a (0) |
| crowd-body | mismatched | 10 | 60 | 0.382 / 0.270 / 0.060 / 0.288 | 7.937 [7.636, 8.257] | 9.622 [9.308, 9.981] | 0.248 [0.237, 0.259] | 0.179 [0.172, 0.187] | 1.135 [0.855, 1.473] | 1.223 [1.061, 1.404] | n/a | n/a (0) | n/a (0) |
| device-offset | mismatched | 10 | 60 | 0.143 / 0.333 / 0.008 / 0.517 | 10.062 [9.526, 10.404] | 10.771 [10.215, 11.214] | 0.517 [0.501, 0.532] | 0.149 [0.105, 0.201] | 4.963 [3.713, 6.147] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 10 | 60 | 0.239 / 0.435 / 0.010 / 0.316 | 6.455 [6.223, 6.815] | 7.310 [6.775, 8.364] | 0.316 [0.290, 0.341] | 0.133 [0.111, 0.156] | 1.706 [1.256, 2.194] | n/a | n/a | n/a (0) | n/a (0) |
| pass-beacon | matched | 10 | 60 | 0.092 / 0.589 / 0.122 / 0.197 | 7.178 [7.018, 8.446] | 8.285 [7.092, 9.222] | 0.197 [0.142, 0.258] | 0.013 [0.000, 0.037] | 1.060 [0.791, 1.395] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 10 | 60 | 0.398 / 0.246 / 0.058 / 0.298 | 7.588 [7.276, 7.880] | 9.002 [8.649, 9.185] | 0.257 [0.247, 0.267] | 0.159 [0.153, 0.167] | 1.246 [0.861, 1.666] | 1.088 [0.962, 1.226] | n/a | n/a (0) | n/a (0) |
| slow-interval | mismatched | 10 | 60 | 0.284 / 0.318 / 0.009 / 0.390 | 6.209 [6.087, 6.351] | 6.814 [6.508, 7.145] | 0.390 [0.365, 0.411] | 0.183 [0.155, 0.210] | 2.697 [1.957, 3.498] | n/a | n/a | n/a (0) | n/a (0) |
| sparse-area | mismatched | 10 | 60 | 0.267 / 0.298 / 0.080 / 0.355 | 8.806 [8.040, 9.185] | 11.123 [10.053, 12.581] | 0.328 [0.319, 0.337] | 0.181 [0.161, 0.201] | 4.717 [3.990, 5.508] | n/a | n/a | n/a (0) | n/a (0) |
| standing | matched | 10 | 60 | 0.442 / 0.368 / 0.000 / 0.190 | 7.202 [6.328, 7.891] | 8.544 [7.625, 9.021] | 0.190 [0.141, 0.241] | 0.095 [0.075, 0.118] | 3.581 [1.551, 6.120] | 2.292 [1.939, 2.653] | n/a | n/a (0) | n/a (0) |
| straight | matched | 10 | 60 | 0.247 / 0.427 / 0.010 / 0.316 | 6.417 [6.208, 6.804] | 7.299 [6.705, 8.387] | 0.316 [0.291, 0.341] | 0.134 [0.112, 0.157] | 1.706 [1.254, 2.216] | n/a | n/a | n/a (0) | n/a (0) |
| u-turn | matched | 10 | 60 | 0.259 / 0.428 / 0.002 / 0.312 | 6.884 [6.665, 7.166] | 7.856 [7.236, 8.790] | 0.312 [0.290, 0.334] | 0.161 [0.135, 0.190] | 2.664 [1.871, 3.463] | n/a | n/a | n/a (0) | n/a (0) |
| wrong-measured-power | mismatched | 10 | 60 | 0.104 / 0.577 / 0.004 / 0.316 | 9.981 [9.226, 10.062] | 10.351 [10.112, 10.977] | 0.316 [0.290, 0.340] | 0.127 [0.107, 0.147] | 1.706 [1.253, 2.202] | n/a | n/a | n/a (0) | n/a (0) |

## Per scenario: weightedCentroid

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 10 | 60 | 0.487 / 0.386 / 0.077 / 0.051 | 7.194 [6.973, 7.486] | 8.711 [8.321, 9.306] | 0.048 [0.038, 0.057] | 0.405 [0.385, 0.425] | 0.384 [0.371, 0.396] | n/a | n/a | n/a (0) | n/a (0) |
| beacons-dead | mismatched | 10 | 60 | 0.489 / 0.388 / 0.085 / 0.037 | 9.050 [8.500, 9.500] | 11.792 [11.080, 12.500] | 0.037 [0.026, 0.048] | 0.401 [0.387, 0.415] | 0.391 [0.377, 0.400] | n/a | 1.025 [0.125, 2.125] | n/a (0) | n/a (0) |
| crowd-body | mismatched | 10 | 60 | 0.516 / 0.364 / 0.088 / 0.032 | 6.890 [6.597, 7.113] | 8.500 [8.042, 8.916] | 0.027 [0.020, 0.033] | 0.411 [0.399, 0.423] | 0.400 [0.400, 0.400] | 1.788 [1.615, 1.978] | n/a | n/a (0) | n/a (0) |
| device-offset | mismatched | 10 | 60 | 0.456 / 0.277 / 0.059 / 0.209 | 7.044 [6.759, 7.325] | 8.562 [7.638, 9.500] | 0.209 [0.183, 0.235] | 0.341 [0.307, 0.376] | 0.364 [0.342, 0.384] | n/a | n/a | n/a (0) | n/a (0) |
| misplaced-beacon | mismatched | 10 | 60 | 0.554 / 0.288 / 0.106 / 0.053 | 7.826 [7.483, 8.484] | 10.254 [9.440, 11.407] | 0.053 [0.034, 0.069] | 0.428 [0.397, 0.459] | 0.385 [0.370, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| pass-beacon | matched | 10 | 60 | 0.472 / 0.111 / 0.417 / 0.000 | 2.748 [2.026, 3.604] | 4.808 [2.748, 11.105] | 0.000 [0.000, 0.000] | 0.225 [0.113, 0.338] | 0.400 [0.400, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| pause | matched | 10 | 60 | 0.552 / 0.337 / 0.078 / 0.033 | 6.029 [5.918, 6.192] | 7.302 [7.057, 7.551] | 0.028 [0.021, 0.034] | 0.374 [0.363, 0.385] | 0.400 [0.400, 0.400] | 1.378 [1.249, 1.520] | n/a | n/a (0) | n/a (0) |
| slow-interval | mismatched | 10 | 60 | 0.516 / 0.303 / 0.090 / 0.092 | 7.639 [7.187, 8.500] | 10.559 [9.271, 12.012] | 0.092 [0.064, 0.123] | 0.470 [0.433, 0.507] | 0.390 [0.375, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| sparse-area | mismatched | 10 | 60 | 0.281 / 0.384 / 0.204 / 0.131 | 9.553 [9.236, 10.197] | 12.500 [11.500, 13.491] | 0.114 [0.091, 0.138] | 0.475 [0.433, 0.516] | 0.331 [0.306, 0.354] | n/a | n/a | n/a (0) | n/a (0) |
| standing | matched | 10 | 60 | 0.758 / 0.166 / 0.072 / 0.004 | 8.411 [7.929, 8.500] | 9.705 [8.500, 11.156] | 0.004 [0.001, 0.008] | 0.289 [0.250, 0.330] | 0.390 [0.375, 0.400] | 2.182 [1.875, 2.529] | n/a | n/a (0) | n/a (0) |
| straight | matched | 10 | 60 | 0.554 / 0.288 / 0.106 / 0.053 | 7.826 [7.500, 8.492] | 10.254 [9.458, 11.482] | 0.053 [0.035, 0.070] | 0.428 [0.394, 0.459] | 0.385 [0.370, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| u-turn | matched | 10 | 60 | 0.578 / 0.330 / 0.067 / 0.024 | 6.690 [6.469, 6.928] | 8.120 [7.616, 8.500] | 0.024 [0.017, 0.032] | 0.368 [0.337, 0.398] | 0.395 [0.385, 0.400] | n/a | n/a | n/a (0) | n/a (0) |
| wrong-measured-power | mismatched | 10 | 60 | 0.554 / 0.288 / 0.106 / 0.053 | 7.826 [7.453, 8.494] | 10.254 [9.467, 11.438] | 0.053 [0.036, 0.070] | 0.428 [0.398, 0.461] | 0.385 [0.370, 0.400] | n/a | n/a | n/a (0) | n/a (0) |

## Per scenario: gridBayes

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| aisle-change | matched | 10 | 60 | 0.624 / 0.284 / 0.056 / 0.036 | 9.055 [8.062, 10.050] | 11.000 [9.220, 11.045] | 0.034 [0.024, 0.043] | 0.008 [0.004, 0.011] | 0.396 [0.375, 0.423] | n/a | n/a | 0.112 (2573) | 0.027 (2873) |
| beacons-dead | mismatched | 10 | 60 | 0.811 / 0.159 / 0.011 / 0.020 | 6.403 [6.083, 7.000] | 7.211 [7.071, 8.000] | 0.020 [0.012, 0.029] | 0.003 [0.001, 0.004] | 0.391 [0.377, 0.400] | n/a | 0.444 [0.000, 1.259] | 0.097 (10178) | 0.157 (10289) |
| crowd-body | mismatched | 10 | 60 | 0.552 / 0.285 / 0.145 / 0.018 | 7.280 [7.071, 8.062] | 10.000 [9.055, 11.000] | 0.015 [0.010, 0.021] | 0.006 [0.005, 0.008] | 0.400 [0.400, 0.400] | 1.109 [1.059, 1.166] | n/a | 0.132 (6246) | 0.169 (9619) |
| device-offset | mismatched | 10 | 60 | 0.685 / 0.139 / 0.011 / 0.165 | 10.000 [8.062, 11.000] | 11.000 [9.055, 12.000] | 0.165 [0.134, 0.197] | 0.022 [0.009, 0.038] | 0.364 [0.343, 0.384] | n/a | n/a | 0.162 (986) | 0.054 (999) |
| misplaced-beacon | mismatched | 10 | 60 | 0.771 / 0.177 / 0.019 / 0.033 | 8.602 [7.000, 11.000] | 10.472 [8.000, 13.000] | 0.033 [0.015, 0.053] | 0.007 [0.004, 0.011] | 0.385 [0.370, 0.400] | n/a | n/a | 0.108 (1120) | 0.048 (1136) |
| pass-beacon | matched | 10 | 60 | 0.636 / 0.128 / 0.236 / 0.000 | 3.645 [2.236, 5.000] | 5.000 [3.162, 5.657] | 0.000 [0.000, 0.000] | 0.025 [0.000, 0.062] | 0.400 [0.400, 0.400] | n/a | n/a | 0.243 (99) | 0.283 (120) |
| pause | matched | 10 | 60 | 0.537 / 0.302 / 0.142 / 0.019 | 7.071 [7.000, 8.000] | 10.050 [9.055, 11.314] | 0.016 [0.010, 0.021] | 0.007 [0.005, 0.009] | 0.400 [0.400, 0.400] | 1.016 [0.975, 1.056] | n/a | 0.118 (6250) | 0.162 (9616) |
| slow-interval | mismatched | 10 | 60 | 0.677 / 0.240 / 0.019 / 0.064 | 8.062 [7.071, 14.000] | 11.262 [8.000, 17.720] | 0.064 [0.035, 0.096] | 0.011 [0.004, 0.021] | 0.390 [0.375, 0.400] | n/a | n/a | 0.110 (1099) | 0.032 (1119) |
| sparse-area | mismatched | 10 | 60 | 0.449 / 0.272 / 0.172 / 0.108 | 8.485 [7.071, 9.849] | 10.050 [8.485, 10.817] | 0.095 [0.066, 0.125] | 0.011 [0.004, 0.020] | 2.227 [1.389, 3.051] | n/a | n/a | 0.179 (1119) | 0.132 (1878) |
| standing | matched | 10 | 60 | 0.840 / 0.156 / 0.004 / 0.000 | 6.083 [4.000, 8.000] | 9.000 [6.083, 10.000] | 0.000 [0.000, 0.001] | 0.001 [0.000, 0.001] | 0.390 [0.375, 0.400] | 0.960 [0.777, 1.156] | n/a | 0.107 (6870) | 0.513 (6895) |
| straight | matched | 10 | 60 | 0.772 / 0.176 / 0.019 / 0.033 | 8.602 [7.000, 11.000] | 10.472 [8.000, 13.000] | 0.033 [0.016, 0.053] | 0.006 [0.003, 0.010] | 0.385 [0.370, 0.400] | n/a | n/a | 0.107 (1121) | 0.048 (1136) |
| u-turn | matched | 10 | 60 | 0.781 / 0.187 / 0.024 / 0.008 | 6.325 [6.000, 7.071] | 7.280 [6.403, 9.340] | 0.008 [0.003, 0.014] | 0.007 [0.003, 0.013] | 0.395 [0.385, 0.400] | n/a | n/a | 0.115 (1504) | 0.166 (1531) |
| wrong-measured-power | mismatched | 10 | 60 | 0.772 / 0.176 / 0.019 / 0.033 | 8.602 [7.000, 11.000] | 10.472 [8.000, 13.000] | 0.033 [0.017, 0.054] | 0.006 [0.003, 0.010] | 0.385 [0.370, 0.400] | n/a | n/a | 0.107 (1121) | 0.048 (1136) |

## Paired strategy differences

Per-recording differences (b minus a) over identical recordings, 95 % bootstrap interval.

| a | b | group | failureRate | aisleCorrect | wrongAisle | p90 | jumpRate |
|---|---|---|---|---|---|---|---|
| trilateration | weightedCentroid | family matched | -0.236 [-0.251, -0.222] | 0.270 [0.251, 0.290] | -0.128 [-0.151, -0.105] | -0.095 [-0.370, 0.197] | 0.242 [0.220, 0.263] |
| trilateration | weightedCentroid | family mismatched | -0.266 [-0.276, -0.256] | 0.249 [0.235, 0.262] | -0.056 [-0.070, -0.043] | 0.339 [0.111, 0.537] | 0.279 [0.266, 0.291] |
| trilateration | weightedCentroid | aisle-change | -0.254 [-0.268, -0.240] | 0.143 [0.114, 0.170] | 0.056 [0.029, 0.084] | -0.020 [-0.348, 0.269] | 0.208 [0.178, 0.239] |
| trilateration | weightedCentroid | beacons-dead | -0.293 [-0.308, -0.278] | 0.283 [0.254, 0.311] | -0.065 [-0.097, -0.033] | 1.851 [1.270, 2.320] | 0.225 [0.207, 0.243] |
| trilateration | weightedCentroid | crowd-body | -0.221 [-0.233, -0.210] | 0.134 [0.112, 0.155] | 0.094 [0.075, 0.114] | -1.047 [-1.379, -0.775] | 0.232 [0.219, 0.245] |
| trilateration | weightedCentroid | device-offset | -0.308 [-0.335, -0.279] | 0.313 [0.274, 0.347] | -0.056 [-0.088, -0.023] | -3.018 [-3.412, -2.487] | 0.257 [0.195, 0.313] |
| trilateration | weightedCentroid | misplaced-beacon | -0.263 [-0.292, -0.231] | 0.315 [0.272, 0.354] | -0.147 [-0.188, -0.105] | 1.370 [0.843, 2.111] | 0.306 [0.274, 0.339] |
| trilateration | weightedCentroid | pass-beacon | -0.197 [-0.256, -0.144] | 0.381 [0.300, 0.461] | -0.478 [-0.572, -0.389] | -4.430 [-5.687, -3.061] | 0.349 [0.208, 0.470] |
| trilateration | weightedCentroid | pause | -0.229 [-0.238, -0.219] | 0.154 [0.136, 0.173] | 0.090 [0.072, 0.111] | -1.560 [-1.831, -1.246] | 0.215 [0.202, 0.227] |
| trilateration | weightedCentroid | slow-interval | -0.298 [-0.333, -0.263] | 0.232 [0.190, 0.272] | -0.015 [-0.058, 0.029] | 1.430 [0.878, 2.319] | 0.313 [0.269, 0.353] |
| trilateration | weightedCentroid | sparse-area | -0.214 [-0.239, -0.187] | 0.014 [-0.022, 0.044] | 0.086 [0.049, 0.130] | 0.748 [0.290, 1.786] | 0.317 [0.281, 0.353] |
| trilateration | weightedCentroid | standing | -0.186 [-0.231, -0.141] | 0.316 [0.255, 0.383] | -0.202 [-0.266, -0.135] | 1.209 [0.405, 2.053] | 0.197 [0.153, 0.241] |
| trilateration | weightedCentroid | straight | -0.263 [-0.293, -0.231] | 0.307 [0.266, 0.344] | -0.139 [-0.180, -0.096] | 1.408 [0.875, 2.117] | 0.306 [0.276, 0.337] |
| trilateration | weightedCentroid | u-turn | -0.287 [-0.308, -0.265] | 0.320 [0.281, 0.357] | -0.098 [-0.141, -0.055] | -0.193 [-0.495, 0.084] | 0.212 [0.173, 0.251] |
| trilateration | weightedCentroid | wrong-measured-power | -0.263 [-0.292, -0.233] | 0.450 [0.417, 0.484] | -0.289 [-0.333, -0.248] | -2.155 [-2.535, -1.175] | 0.312 [0.275, 0.347] |
| trilateration | gridBayes | family matched | -0.247 [-0.262, -0.232] | 0.402 [0.370, 0.434] | -0.192 [-0.222, -0.161] | -0.053 [-0.390, 0.892] | -0.127 [-0.136, -0.118] |
| trilateration | gridBayes | family mismatched | -0.288 [-0.299, -0.277] | 0.442 [0.419, 0.465] | -0.177 [-0.200, -0.152] | -0.470 [-0.751, 0.181] | -0.155 [-0.164, -0.145] |
| trilateration | gridBayes | aisle-change | -0.268 [-0.283, -0.254] | 0.280 [0.234, 0.327] | -0.046 [-0.090, -0.001] | 1.842 [0.939, 2.876] | -0.190 [-0.212, -0.167] |
| trilateration | gridBayes | beacons-dead | -0.310 [-0.327, -0.294] | 0.605 [0.531, 0.680] | -0.295 [-0.366, -0.223] | -0.796 [-1.226, -0.042] | -0.173 [-0.186, -0.160] |
| trilateration | gridBayes | crowd-body | -0.233 [-0.244, -0.222] | 0.170 [0.147, 0.192] | 0.015 [-0.006, 0.038] | -0.657 [-1.093, 0.297] | -0.173 [-0.180, -0.166] |
| trilateration | gridBayes | device-offset | -0.352 [-0.383, -0.321] | 0.542 [0.481, 0.607] | -0.194 [-0.250, -0.140] | -0.062 [-2.148, 1.022] | -0.144 [-0.199, -0.101] |
| trilateration | gridBayes | misplaced-beacon | -0.282 [-0.314, -0.250] | 0.532 [0.463, 0.603] | -0.258 [-0.323, -0.196] | 2.147 [0.069, 4.397] | -0.126 [-0.151, -0.104] |
| trilateration | gridBayes | pass-beacon | -0.197 [-0.256, -0.144] | 0.544 [0.433, 0.653] | -0.461 [-0.575, -0.347] | -3.533 [-5.094, -2.178] | 0.000 [-0.037, 0.037] |
| trilateration | gridBayes | pause | -0.241 [-0.251, -0.231] | 0.139 [0.114, 0.165] | 0.056 [0.028, 0.083] | -0.517 [-0.770, 0.274] | -0.152 [-0.160, -0.144] |
| trilateration | gridBayes | slow-interval | -0.326 [-0.361, -0.287] | 0.394 [0.309, 0.476] | -0.078 [-0.161, 0.006] | 1.853 [0.819, 7.819] | -0.177 [-0.207, -0.148] |
| trilateration | gridBayes | sparse-area | -0.233 [-0.263, -0.204] | 0.182 [0.122, 0.243] | -0.026 [-0.085, 0.036] | -0.320 [-1.630, 0.988] | -0.172 [-0.192, -0.153] |
| trilateration | gridBayes | standing | -0.189 [-0.239, -0.142] | 0.398 [0.304, 0.494] | -0.212 [-0.299, -0.117] | -1.119 [-3.240, 0.989] | -0.094 [-0.116, -0.075] |
| trilateration | gridBayes | straight | -0.282 [-0.314, -0.248] | 0.525 [0.453, 0.592] | -0.251 [-0.317, -0.190] | 2.185 [0.155, 4.575] | -0.127 [-0.150, -0.104] |
| trilateration | gridBayes | u-turn | -0.304 [-0.326, -0.282] | 0.523 [0.441, 0.599] | -0.241 [-0.315, -0.162] | -0.559 [-1.050, 0.270] | -0.154 [-0.183, -0.127] |
| trilateration | gridBayes | wrong-measured-power | -0.282 [-0.314, -0.249] | 0.668 [0.606, 0.727] | -0.401 [-0.460, -0.344] | -1.379 [-3.007, 0.973] | -0.121 [-0.141, -0.100] |

## Exploratory cells

none

## Audit

| check | result | details |
|---|---|---|
| blind-input | passed | runs=780, truthLinesPassed=0, truthLinesRemoved=54660 |
| no-shared-parameters | passed | strategies=['trilateration', 'weightedCentroid', 'gridBayes'] |
| mismatch-margin | passed |  |
| held-out | passed | scoringLayouts=3, scoringOnlyLayouts=['gen-a', 'gen-b', 'gen-c'], sharedLayouts=[], sharedParameterValues={}, sharedSeeds=[] |
| families | passed | headline=worse of the two families, never matched alone, matched=['standing', 'straight', 'aisle-change', 'pause', 'pass-beacon', 'u-turn'], mismatched=['beacons-dead', 'misplaced-beacon', 'crowd-body', 'device-offset', 'slow-interval', 'sparse-area', 'wrong-measured-power'] |
| external-cross-check | missing | No external real-data cross-check attached |
| labels | passed | label=SIMULATED: model prediction on synthetic recordings, not a measurement of the real system., origin=simulated |

A passing audit is necessary, not sufficient: the numbers above are model predictions on synthetic recordings.
<!-- baseline-report:end -->
