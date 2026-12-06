# Grid Bayes: first scoring-suite run and gate table

**SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.** Suite `scoring`
(gen-a, gen-b, gen-c, 13 scenarios, worlds heldout-1 and heldout-2, seeds 1001 to 1010, 780 recordings), corpus 1.1.0
(hash `03f260b9...`), `indooro-replay` built in swift:6.2-noble with a static stdlib, produced locally on a shared 4-core
machine, not on the CI runner. Full report: `grid-bayes-benchmark-run-1-report.md`; baseline revision 3 in
`tools/sim-lab/benchmark/baseline.json`.

Corpus change that this run needed: the audit check `mismatch-margin` failed for the gridBayes defaults (-65 dBm,
n 2.3) because `heldout-1` (p1m -63, n 2.1) was within the margins (4 dB, 0.3) in four mismatch scenarios. `heldout-1`
`p1m_dbm` was changed from -63.0 to -60.5 (inside the registry range -72 ... -60), `corpusVersion` 1.0.0 to 1.1.0. This
changes the numbers of every strategy; all three were re-run. `gridBayes` is not in `smoke` or `tuning`: their `nominal`
world has exactly the gridBayes defaults (-65, 2.3), which the audit check `no-shared-parameters` rejects.

## Headline (worse of matched and mismatched family, 95 % bootstrap interval)

| strategy | aisleCorrect | wrongAisle | failureRate | jumpRate | p90 (m) | p95 (m) |
|---|---|---|---|---|---|---|
| trilateration | 0.232 [0.220, 0.244] | 0.398 [0.379, 0.419] | 0.349 [0.342, 0.357] | 0.160 [0.152, 0.170] | 7.681 [7.525, 7.851] | 9.428 [9.231, 9.651] |
| weightedCentroid | 0.481 [0.472, 0.489] | 0.327 [0.318, 0.338] | 0.083 [0.076, 0.091] | 0.422 [0.411, 0.433] | 8.020 [7.796, 8.213] | 10.485 [10.067, 10.764] |
| gridBayes | 0.674 [0.653, 0.695] | 0.207 [0.186, 0.229] | 0.061 [0.052, 0.069] | 0.009 [0.007, 0.012] | 7.211 [7.071, 8.062] | 9.434 [9.000, 10.050] |

## Gate table (design D12, spec "Acceptance is relative ...")

| gate | result | evidence |
|---|---|---|
| (a) non-regression: aisleCorrect, failure rate, jump rate, P90, P95 not worse than trilateration beyond the tolerance | met on the headline | table above (P95 9.434 vs 9.428 is inside the 0.15 m tolerance); time to first fix about 0.4 s in most scenarios, 2.2 s in sparse-area; per-scenario check of every gated metric not done here |
| (b) wrongAisle lower on the aggregate with non-overlapping intervals | met | 0.207 [0.186, 0.229] vs 0.398 [0.379, 0.419] |
| (b) wrongAisle lower in every scenario class where trilateration's is above 0 | **not met** | point values: crowd-body 0.285 vs 0.270 and pause 0.302 vs 0.246 are higher; the other 11 classes are lower (intervals not compared per class) |
| (c) all reports labelled simulated | met | report header and `origin` |
| (d) mismatch scenarios in the suite | met | device-offset, wrong-measured-power, beacons-dead, misplaced-beacon, crowd-body, slow-interval, sparse-area; shelf loss 0 and 2x are not scenarios of the corpus (open) |
| calibration: aisle ECE <= 0.10 | **not met** | per scenario 0.097 to 0.243 (n 99 to 10 178) |
| calibration: spread coverage >= 0.68 | **not met** | per scenario 0.027 to 0.513 (n 120 to 9 619): the reported spread radius is too small |

Result: the gate is **nicht erfuellt**. `gridBayes` stays behind its flag and the default stays `trilateration`
regardless (no field recordings, no device measurement).

## Proposal for numeric tolerances (to be confirmed by the team)

Keep the harness tolerances of `regression-rule.json` for the non-regression gates. For calibration keep ECE <= 0.10
and coverage >= 0.68 as the targets; the first run shows the spread radius needs a calibration factor or a different
definition before coverage can pass (the radius is the root of the covariance trace, which for a 2-D Gaussian covers
about 0.63 of the mass at one radius when isotropic). Per-class wrong-aisle comparison should use paired intervals, not point values.
