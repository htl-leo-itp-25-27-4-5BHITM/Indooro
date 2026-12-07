"""Static-point benchmark mode on external evaluation units (`simlab benchmark run --suite external-static`, design D5).

Every evaluation unit of a converted dataset (UJI: one phone at one point) becomes a hold of `holdEpochs` epochs (default
60) drawn WITH replacement from the unit's real fingerprints by a seeded generator: the marginal statistics are real, the
temporal correlation of the original is lost (documented limit). The hold is replayed through the real `indooro-replay`
with every `truth` line removed; the metrics of the harness (`indooro_sim.bench.metrics.compute_run_metrics`) are computed
on the LAST `metricEpochs` (default 10) epochs of the hold against the point's truth. The temporal metrics (jump rate,
standing jitter, time to first fix, recovery time) are null: a static hold has no walking behaviour to judge.

The result is `indooro-benchmark-result/1` with `origin: external`; its label carries the dataset citation and the
statement that it is not a measurement by the Indooro team. It is never merged with simulated results. Only units with
`role: evaluation` are loaded (leakage guard); calibration units never reach an estimator or a metric.
"""
from __future__ import annotations

import hashlib
import json
import re
import shutil
import tempfile
import time
import zlib
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from types import SimpleNamespace
from typing import Any, Dict, List, Optional, Sequence, Tuple

import numpy as np

from . import DatasetError, EXIT_INVALID, registry
from .convert import CONVERTER
from .. import spatial
from ..bench import audit as A, replay_adapter as R, runner as RN
from ..bench.metrics import Tick, compute_run_metrics
from ..recording import dump_line

SUITE = "external-static"
HOLD_EPOCHS = 60
METRIC_EPOCHS = 10
NOT_APPLICABLE = ("jumpRate", "standingJitter", "timeToFirstFix", "recoveryTime")
MARKER = re.compile(r"^M([0-9]{1,3})$")
UNIT_PHONE = re.compile(r"^(p[0-9]+)-")
NOT_A_MEASUREMENT = "not a measurement by the Indooro team"


@dataclass
class EvalUnit:
    name: str
    phone: str
    point: int
    role: str
    session: dict
    layout_line: dict
    truth: Tuple[str, float, float]
    epochs: List[List[dict]]            # per epoch the measurement lines (without t)
    sha256: str


def refuse_unless_positioning(dataset_id: str, reg: Optional[dict] = None) -> dict:
    """The registry entry; `E_NO_POSITIONING` (exit 2) for a dataset without the positioning capability."""
    entry = registry.get(dataset_id, reg)
    if not entry["capabilities"].get("positioning"):
        raise DatasetError("E_NO_POSITIONING", f"dataset {dataset_id!r} is not a positioning dataset "
                           f"(registry capability positioning = false); the static-point benchmark refuses it", EXIT_INVALID)
    return entry


def label_for(entry: dict) -> str:
    return f"EXTERNAL REAL DATA ({entry['citation']}), {NOT_A_MEASUREMENT}"


def _read(path: Path) -> List[dict]:
    return [json.loads(l) for l in path.read_text(encoding="utf-8").splitlines() if l.strip()]


def load_units(converted: Path, dataset_id: str) -> Tuple[List[EvalUnit], Path, dict]:
    """Evaluation units of a conversion directory, the layout file and the conversion report. Calibration units are skipped."""
    converted = Path(converted)
    layout_file = converted / f"{dataset_id}.layout.json"
    report_file = converted / "conversion-report.json"
    if not layout_file.is_file() or not report_file.is_file():
        raise DatasetError("E_NOT_CONVERTED", f"no converted data in {converted} (run `simlab dataset convert {dataset_id}` first)", EXIT_INVALID)
    report = json.loads(report_file.read_text(encoding="utf-8"))
    if report.get("dataset", {}).get("id") != dataset_id or report.get("origin") != "external":
        raise DatasetError("E_NOT_CONVERTED", f"{converted} does not hold an external conversion of {dataset_id}", EXIT_INVALID)
    epoch_counts = {u["unit"]: u["epochs"] for u in report["units"]}
    units: List[EvalUnit] = []
    for path in sorted(converted.glob("*.jsonl")):
        lines = _read(path)
        session = lines[0]
        if session.get("type") != "session" or session.get("origin") != "external":
            raise DatasetError("E_NOT_CONVERTED", f"{path.name}: not an external recording", EXIT_INVALID)
        if session.get("role") != "evaluation":
            continue                                          # leakage guard: calibration and role-less units never load
        truth = next((l for l in lines if l["type"] == "truth"), None)
        m = MARKER.match(str(truth.get("marker", ""))) if truth else None
        ph = UNIT_PHONE.match(path.stem)
        if truth is None or m is None or ph is None:
            raise DatasetError("E_FORMAT", f"{path.name}: needs a marker truth line M<n> and a unit name p<phone>-...", EXIT_INVALID)
        n_epochs = int(epoch_counts.get(path.stem) or 0)
        meas = [l for l in lines if l["type"] == "measurement"]
        n_epochs = max(n_epochs, int(round(max((l["t"] for l in meas), default=0.0))))
        epochs: List[List[dict]] = [[] for _ in range(n_epochs)]
        for l in meas:
            epochs[int(round(l["t"])) - 1].append({"source": l["source"], "beacon": l["beacon"], "rssi": l["rssi"]})
        if not epochs:
            raise DatasetError("E_FORMAT", f"{path.name}: no epochs", EXIT_INVALID)
        units.append(EvalUnit(path.stem, ph.group(1), int(m.group(1)), "evaluation", session,
                              next(l for l in lines if l["type"] == "layout"),
                              (truth["marker"], float(truth["x"]), float(truth["y"])), epochs,
                              hashlib.sha256(path.read_bytes()).hexdigest()))
    if any(u.role != "evaluation" for u in units):            # defensive: the filter above must make this impossible
        raise DatasetError("E_LEAKAGE", "a unit with another role than evaluation was loaded", EXIT_INVALID)
    if not units:
        raise DatasetError("E_NO_UNITS", f"{converted} contains no unit with role evaluation", EXIT_INVALID)
    return sorted(units, key=lambda u: (u.phone, u.point)), layout_file, report


def corpus_identity(units: Sequence[EvalUnit], layout_file: Path, dataset_id: str, hold: int, metric_epochs: int, seed: int) -> dict:
    h = hashlib.sha256()
    h.update(f"{SUITE}|{dataset_id}|hold={hold}|last={metric_epochs}|seed={seed}\n".encode("utf-8"))
    h.update(layout_file.read_bytes())
    for u in units:
        h.update(f"\n{u.name}\n{u.sha256}".encode("utf-8"))
    return {"version": f"{SUITE}/{dataset_id}/hold{hold}/seed{seed}", "sha256": h.hexdigest()}


def build_hold(unit: EvalUnit, hold: int, seed: int) -> Tuple[str, List[float]]:
    """(recording text of the hold with the truth line, times of all measurement lines). Epoch k is at t = k seconds."""
    rng = np.random.default_rng([int(seed) & 0xFFFFFFFF, zlib.crc32(unit.name.encode("utf-8"))])
    picks = rng.integers(0, len(unit.epochs), size=hold)
    body: List[dict] = []
    marker, x, y = unit.truth
    heard: List[float] = []
    for k, idx in enumerate(picks.tolist(), start=1):
        for m in sorted(unit.epochs[idx], key=lambda m: m["beacon"]):
            body.append({"type": "measurement", "t": float(k), **m})
            heard.append(float(k))
    lines = [dict(unit.session, t=0.0), dict(unit.layout_line, t=0.0),
             {"type": "truth", "t": 1.0, "x": x, "y": y, "marker": marker, "kind": "marker"}] + body
    return "\n".join(dump_line(l) for l in lines) + "\n", sorted(heard)


def point_metrics(model: spatial.SpatialModel, truth_xy: Tuple[float, float], ticks: Sequence[Tick], heard: Sequence[float],
                  hold: int, metric_epochs: int, cfg: dict) -> Tuple[dict, List[float]]:
    """Metrics of the last `metric_epochs` epochs of one hold; temporal metrics null."""
    t0 = float(hold - metric_epochs + 1)
    t1 = float(hold)
    x, y = truth_xy
    rm = compute_run_metrics(model, [(t0, x, y), (t1, x, y)], ticks, heard=list(heard),
                             cfg={**cfg, "warmupS": 0.0, "epochPeriodS": 1.0}, t_start=t0)
    m = dict(rm.metrics)
    for k in NOT_APPLICABLE:
        m[k] = None
    m["jumpPairs"] = 0
    m["jitterWindows"] = 0
    m["noFix"] = bool(m["failureRate"] is not None and m["failureRate"] >= 1.0)   # no usable estimate in the whole window
    m["recovered"] = None
    return m, rm.errors


@dataclass
class Task:
    unit: EvalUnit
    layout_file: str
    strategies: Tuple[str, ...]
    binary: str
    work: str
    hold: int
    metric_epochs: int
    seed: int
    cfg: dict


def execute(task: Task) -> dict:
    """One unit through every strategy (worker process)."""
    t0 = time.perf_counter()
    u = task.unit
    text, heard = build_hold(u, task.hold, task.seed)
    stripped, removed = R.strip_for_estimator(text)
    assert R.count_truth_lines(stripped) == 0, "blind-input violated: a truth line reached the adapter"
    layout_text = Path(task.layout_file).read_text(encoding="utf-8")
    model = spatial.build(json.loads(layout_text))
    neutral = Path(tempfile.mkdtemp(prefix="blind-", dir=task.work))      # neutral names: no unit, phone or point in any path
    try:
        blind, blind_layout = neutral / "input.jsonl", neutral / "layout.json"
        blind.write_text(stripped, encoding="utf-8", newline="\n")
        blind_layout.write_text(layout_text, encoding="utf-8", newline="\n")
        t1 = time.perf_counter()
        ticks, doc = R.run(Path(task.binary), blind, blind_layout, task.strategies, neutral / "replay", "run", u.name)
        t_replay = time.perf_counter() - t1
        out: Dict[str, dict] = {}
        for sid in task.strategies:
            metrics, errors = point_metrics(model, (u.truth[1], u.truth[2]), ticks[sid], heard, task.hold, task.metric_epochs, task.cfg)
            out[sid] = {"metrics": metrics, "errors": errors}
        spec = SimpleNamespace(layout=u.session["environment"]["layoutId"], scenario=f"static-points:{u.phone}", world="external",
                               seed=u.point, family="mismatched", base=u.name)
        return {"spec": spec, "strategies": out, "truthLinesPassed": R.count_truth_lines(stripped), "truthLinesRemoved": removed,
                "config": doc.get("config", {}), "timing": {"replayS": t_replay, "totalS": time.perf_counter() - t0}}
    finally:
        shutil.rmtree(neutral, ignore_errors=True)


def audit_checks(blind: dict, entry: dict, label: str, units: Sequence[EvalUnit]) -> List[dict]:
    roles = sorted({u.role for u in units})
    return [A.blind_input(blind),
            A._check("held-out", roles == ["evaluation"], {"unitRoles": roles, "calibrationUnitsLoaded": 0,
                                                           "rule": "only units with role evaluation reach an estimator; fitted parameters come from calibration units only"}),
            {"id": "external-cross-check", "status": "present", "details": {"suite": SUITE, "note": "this result is itself the external cross-check"}},
            A._check("labels", entry["citation"] in label and NOT_A_MEASUREMENT in label and "EXTERNAL" in label,
                     {"origin": "external", "label": label})]


def run(dataset_id: str, converted: Path, binary: Path, strategies: Optional[Sequence[str]] = None, *, seed: int = 1,
        hold: int = HOLD_EPOCHS, metric_epochs: int = METRIC_EPOCHS, jobs: int = 1, work: Optional[Path] = None,
        resamples: Optional[int] = None, reg: Optional[dict] = None, bootstrap_seed: int = 20260101,
        progress=None, provenance: Optional[dict] = None) -> Tuple[dict, dict, List[str]]:
    """Returns (result, run info with timing, failures). Raises DatasetError for refusals (exit 2)."""
    entry = refuse_unless_positioning(dataset_id, reg)
    if not 1 <= metric_epochs <= hold:
        raise DatasetError("E_INVALID", "metric epochs must be between 1 and the hold length", EXIT_INVALID)
    units, layout_file, _ = load_units(converted, dataset_id)
    if strategies is None:
        known = R.known_strategies(binary)
        strategies = [s for s in A.load_defaults()["strategies"] if s in known]
    strategies = tuple(strategies)
    work = Path(work) if work else RN.default_work_dir()
    work.mkdir(parents=True, exist_ok=True)
    cfg = {"freshnessSeconds": 2.0, "jumpSpeedMps": 2.0}
    tasks = [Task(u, str(layout_file), strategies, str(binary), str(work), hold, metric_epochs, seed, cfg) for u in units]
    t0 = time.perf_counter()
    results: List[dict] = []
    failures: List[str] = []
    if jobs > 1:
        with ProcessPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(execute, t) for t in tasks]
            for f in futures:
                try:
                    results.append(f.result())
                except R.ReplayError as e:
                    failures.append(str(e))
                if progress:
                    progress(len(results) + len(failures), len(tasks))
    else:
        for t in tasks:
            try:
                results.append(execute(t))
            except R.ReplayError as e:
                failures.append(str(e))
            if progress:
                progress(len(results) + len(failures), len(tasks))
    if failures:
        return {}, {}, failures
    results.sort(key=lambda r: (r["spec"].scenario, r["spec"].seed))
    blind = {"runs": len(results), "truthLinesPassed": sum(r["truthLinesPassed"] for r in results),
             "truthLinesRemoved": sum(r["truthLinesRemoved"] for r in results)}
    label = label_for(entry)
    m = {"bootstrapSeed": bootstrap_seed}
    warnings = [f"STATIC HOLD: {hold} epochs per point drawn with replacement from the real fingerprints (seed {seed}); metrics on the last "
                f"{metric_epochs} epochs; temporal metrics are not applicable (null)",
                f"RECEIVER LIMIT: {entry['receiver']}; transmitters: {entry['beaconHardware']}; replay uses the RSSI path, not the ranging path of the app",
                "the estimator defaults were not fitted on this dataset (family `mismatched` is a schema placeholder, not a simulator world)"]
    corpus = corpus_identity(units, layout_file, dataset_id, hold, metric_epochs, seed)
    result = RN.assemble(m, SUITE, results, strategies, R.attach_provenance(R.identity(binary), provenance), audit_checks(blind, entry, label, units), resamples,
                         origin="external", label=label, corpus=corpus, warnings=warnings)
    units_info = [{"unit": r["spec"].base, "replayS": round(r["timing"]["replayS"], 3)} for r in results]
    info = {"schema": "indooro-benchmark-run/1", "origin": "external", "suite": SUITE, "dataset": dataset_id, "recordings": len(results),
            "strategies": list(strategies), "wallSeconds": round(time.perf_counter() - t0, 3), "jobs": jobs,
            "generateSeconds": 0.0, "replaySeconds": round(sum(r["timing"]["replayS"] for r in results), 3),
            "units": units_info, "converter": CONVERTER}
    return result, info, []
