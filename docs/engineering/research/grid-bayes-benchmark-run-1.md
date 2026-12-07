# Grid Bayes: benchmark status (gate not met, no valid scored run)

**SIMULATED: model prediction on synthetic recordings, not a measurement of the real system.**

A first scoring-suite run was made with `gridBayes` against a modified held-out world (`heldout-1` `p1m_dbm` changed from
-63 to -60.5 so that the audit accepted the gridBayes defaults). That change was reverted in review: a held-out world must
not be changed to let a candidate pass the audit, and it changed the numbers of every strategy. The run is therefore
**withdrawn as acceptance evidence**; its report file was removed (it stays in the git history of the PR).

State on the unmodified corpus (1.0.x): the audit rejects `gridBayes` (defaults -65 dBm, n 2.3): `no-shared-parameters`
on `smoke` and `tuning` (their `nominal` world has exactly these values) and `mismatch-margin` on `scoring` (`heldout-1`
is within the margins 4 dB / 0.3 in four mismatch scenarios). `gridBayes` is not in any corpus strategy list, and there is
no ungated mode. Indicative numbers of the withdrawn run (modified held-out world, not valid as evidence): aisle ECE
0.10 to 0.24 per scenario (limit 0.10), spread coverage 0.03 to 0.51 (target 0.68), wrongAisle higher than trilateration in
crowd-body (0.285 vs 0.270) and pause (0.302 vs 0.246). The gate is **not met**. `trilateration` stays the default.
Decision needed from the team: see the PR body (`team_decisions`).
