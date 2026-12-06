# Committed study results (SIMULATED)

Results of the six committed studies, run with the real `indooro-replay` (SHA-256 in every `result.json` and report) and `--jobs 2`. **Every file here is a
simulated sensitivity study: model prediction on synthetic recordings, not a measurement of the real system or of a real store.** They show the local response
of the model around the nominal base point; they contain no target, no verdict and no recommendation, and they are not read by any gate.

They go stale when the estimator pipeline changes (for example the trilateration revision of EP-04): rerun a study with
`simlab sensitivity run studies/<id>.json --jobs 2 --out out/<id> && simlab sensitivity report out/<id>` and compare the binary SHA-256. `report.md` prints the run time
from `run.json` of the original run (the only wall-clock value; `result.json` and `levels.csv` have none).
