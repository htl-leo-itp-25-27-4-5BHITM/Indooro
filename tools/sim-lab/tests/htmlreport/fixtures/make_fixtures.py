"""Regenerates the committed fixtures of the HTML report tests from the EP-09 stub replay (no Swift needed).

    python tools/sim-lab/tests/htmlreport/fixtures/make_fixtures.py   (from the repository root, simlab installed)

`result-simulated.json` is a real stub run of the tiny smoke suite (two scenarios, three seeds, two strategies) with ONE
addition: synthetic calibration bins are injected into every run of strategy `weightedCentroid` so the calibration figure
has data (the stub reports no aisle probability). `result-external.json` is derived from it; the error variants (failed audit, mixed origins, bad schema, hostile id) are made in `conftest.py`. All of it is test data, not a result.
"""
from __future__ import annotations

import copy
import json
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))                 # tools/sim-lab/tests

from bench.conftest import STUB, make_corpus, run_cli    # noqa: E402

SCENARIOS = ("straight", "aisle-change")
SEEDS = (1, 2, 3)
RESAMPLES = 50
CALIBRATION = [{"bin": 3, "low": 0.3, "n": 40, "observed": 0.35, "meanProbability": 0.34},
               {"bin": 6, "low": 0.6, "n": 12, "observed": 0.5, "meanProbability": 0.65},
               {"bin": 9, "low": 0.9, "n": 60, "observed": 0.85, "meanProbability": 0.94}]


def stub_run(work: Path, keep: Path | None = None) -> tuple[Path, dict]:
    corpus = make_corpus(work / "c", scenarios=SCENARIOS, seeds=SEEDS)
    args = ["benchmark", "run", "--suite", "smoke", "--corpus", corpus, "--replay-bin", STUB, "--out", work / "out",
            "--work", work / "w", "--resamples", RESAMPLES]
    if keep:
        args += ["--keep-replay", keep]
    assert run_cli(*args) == 0
    return corpus, json.loads((work / "out" / "result.json").read_text(encoding="utf-8"))


def with_calibration(result: dict) -> dict:
    doc = copy.deepcopy(result)
    for cell in doc["cells"]:
        if cell["strategy"] == "weightedCentroid":
            for run in cell["runs"]:
                run["metrics"]["calibration"] = {"aisleBins": CALIBRATION, "aisleN": 112, "aisleMissing": 0, "ece": 0.05,
                                                 "coverage": run["metrics"].get("calibration", {}).get("coverage")}
    doc["warnings"] = list(doc["warnings"]) + ["fixture: calibration bins of weightedCentroid are synthetic test data"]
    return doc


def dump(path: Path, doc: dict) -> None:
    path.write_text(json.dumps(doc, sort_keys=True, separators=(",", ":")) + "\n", encoding="utf-8", newline="\n")


def main() -> None:
    with tempfile.TemporaryDirectory() as tmp:
        _, result = stub_run(Path(tmp))
    sim = with_calibration(result)
    dump(HERE / "result-simulated.json", sim)
    ext = copy.deepcopy(sim)
    ext["origin"] = "external"
    ext["label"] = "EXTERNAL REAL DATA (Fixture et al. 2099), not a measurement by the Indooro team"
    ext["suite"] = "external-static"
    ext["corpus"] = {"version": "external-static/fixture-dataset/hold60/seed1", "sha256": "e" * 64}
    ext["warnings"] = ["_note: test fixture, not data"]
    for check in ext["audit"]["checks"]:
        if check["id"] == "labels":
            check["details"] = {"origin": "external", "label": ext["label"]}
    dump(HERE / "result-external.json", ext)


if __name__ == "__main__":
    main()
