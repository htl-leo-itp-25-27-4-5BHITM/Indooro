# Positioning benchmark report: suite smoke

> **SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.**
>
> audit 6/6 checks passed; external cross-check missing
> No external real-data cross-check attached.
> Warning: some cells have fewer than 10 seeds and are exploratory

## Run identity

- origin: `simulated`, suite `smoke`
- corpus 1.0.0, sha256 `47471c17112e70595f7407521d5acd31b21ef98181d908505be488917bb561ee`
- simulator: simlab 0.1.0
- replay binary: indooro-replay, version not reported, sha256 `ec3b813b18bac73041587861541affda91a2ecb4a0d1c8196d7e343888fbe4dd`
- strategies: `trilateration` (trilateration-r1), `weightedCentroid` (weightedCentroid-r1)
- runtime: not recorded (no run.json given)

## Headline (worst family)

Each cell is the worse of the `matched` and `mismatched` family value (95 % bootstrap interval), labelled "worst family". The family that was worse is named in brackets.

| strategy | seeds/cell | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 | p95 |
|---|---|---|---|---|---|---|---|
| trilateration | 2 | 0.000 [0.000, 0.000] (matched) | 0.000 [0.000, 0.000] (matched) | 0.133 [0.067, 0.200] (matched) | 0.542 [0.538, 0.545] (matched) | 13.185 [10.756, 13.482] (matched) | 13.428 [10.863, 13.639] (matched) |
| weightedCentroid | 2 | 0.000 [0.000, 0.000] (matched) | 0.000 [0.000, 0.000] (matched) | 0.133 [0.067, 0.200] (matched) | 0.266 [0.077, 0.455] (matched) | 11.491 [10.748, 12.147] (matched) | 12.058 [11.427, 12.407] (matched) |

Gated metrics and provisional tolerances: aisleCorrect 0.01, wrongAisle 0.01, failureRate 0.01, jumpRate 0.01, p90 0.15, p95 0.15, standingJitter 0.1, timeToFirstFix 2, recoveryTime 3.

## Per scenario: trilateration

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| straight | matched | 2 | 2 | 0.000 / 0.000 / 0.867 / 0.133 | 13.185 [10.756, 13.482] | 13.428 [10.863, 13.639] | 0.133 [0.067, 0.200] | 0.542 [0.538, 0.545] | 1.200 [1.200, 1.200] | n/a | n/a | n/a (0) | n/a (0) |

## Per scenario: weightedCentroid

Aisle shares (all four together): correct / wrong / undecided / failed. Calibration: expected calibration error with the number of eligible aisle reports; spread coverage with its count.

| scenario | family | seeds | runs | aisle c / w / u / f | p90 | p95 | failureRate | jumpRate | timeToFirstFix | standingJitter | recoveryTime | ECE (n) | spread coverage (n) |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| straight | matched | 2 | 2 | 0.000 / 0.000 / 0.867 / 0.133 | 11.491 [10.748, 12.147] | 12.058 [11.427, 12.407] | 0.133 [0.067, 0.200] | 0.266 [0.077, 0.455] | 1.200 [1.200, 1.200] | n/a | n/a | n/a (0) | n/a (0) |

## Paired strategy differences

Per-recording differences (b minus a) over identical recordings, 95 % bootstrap interval.

| a | b | group | failureRate | aisleCorrect | wrongAisle | p90 | jumpRate |
|---|---|---|---|---|---|---|---|
| trilateration | weightedCentroid | family matched | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | -1.695 [-1.695, -0.009] | -0.276 [-0.462, -0.091] |
| trilateration | weightedCentroid | straight | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | 0.000 [0.000, 0.000] | -1.695 [-1.695, -0.009] | -0.276 [-0.462, -0.091] |

## Exploratory cells

Cells with fewer than 10 seeds: intervals are exploratory only.

| layout | scenario | world | strategy | seeds |
|---|---|---|---|---|
| demo-supermarket | straight | nominal | trilateration | 2 |
| demo-supermarket | straight | nominal | weightedCentroid | 2 |

## Audit

| check | result | details |
|---|---|---|
| blind-input | passed | runs=2, truthLinesPassed=0, truthLinesRemoved=42 |
| no-shared-parameters | passed | strategies=['trilateration', 'weightedCentroid'] |
| mismatch-margin | passed |  |
| held-out | passed | scoringLayouts=3, scoringOnlyLayouts=['gen-a', 'gen-b', 'gen-c'], sharedLayouts=[], sharedParameterValues={}, sharedSeeds=[] |
| families | passed | headline=worse of the two families, never matched alone, matched=['standing', 'straight', 'aisle-change', 'pause', 'pass-beacon', 'u-turn'], mismatched=['beacons-dead', 'misplaced-beacon', 'crowd-body', 'device-offset', 'slow-interval', 'sparse-area', 'wrong-measured-power'] |
| external-cross-check | missing | No external real-data cross-check attached |
| labels | passed | label=SIMULATED: model prediction on synthetic recordings, not a measurement of the real system., origin=simulated |

A passing audit is necessary, not sufficient: the numbers above are model predictions on synthetic recordings.
