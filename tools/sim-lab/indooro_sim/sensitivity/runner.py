"""Run a study: scenario per point, recording, radio metrics, blind replay, benchmark metrics (design D4, D5, D9).

Only public functions of `indooro_sim.bench` are used (replay adapter, `compute_run_metrics`, `parse_recording`,
`metric_config`). Truth never reaches the estimator: the adapter gets a copy without `truth` lines and the runner asserts it.
"""
from __future__ import annotations

import json
import shutil
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Dict, List, Optional, Sequence, Tuple

from .. import generate as gen
from .. import scenario as sc
from .. import spatial
from ..bench import corpus as C
from ..bench import replay_adapter as R
from ..bench.metrics import compute_run_metrics
from ..bench.runner import default_work_dir, event_end, metric_config, parse_recording
from . import ORIGIN, radio_metrics as RM
from .design import Point
from .study import Study

KEEP_METRICS = ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed", "failureRate", "p90", "jumpRate", "timeToFirstFix")


class RunFailure(RuntimeError):
    """Generation or replay failure of one run (exit 3); the message names factor, level, layout, scenario, seed, strategy."""


class RunRefused(ValueError):
    """A recording that must not be used here, for example a different origin (exit 2)."""


def build_scenario(study: Study, point: Point) -> dict:
    """Catalogue scenario copy with the base world, the study device and every factor level of the condition applied."""
    doc = json.loads(json.dumps(sc.load_scenario(point.scenario)))
    doc["world"] = {**study.world_params(), **doc.get("world", {})}
    if study.device:
        doc["device"] = {**doc.get("device", {}), **study.device}
    for fid, level in point.condition.values:
        doc = study.factor(fid).factor.apply(doc, level, study.factor(fid).variant)
    errs = sc.validate_scenario(doc)
    if errs:
        raise RunFailure(f"{point.label()}: generated scenario is invalid: " + "; ".join(f"{p} {m}" for p, m in errs))
    return doc


@dataclass
class Task:
    study: Study
    point: Point
    index: int
    binary: Optional[str]
    strategies: Tuple[str, ...]
    work: str
    cfg: dict
    metric_cfg: dict


_MODELS: Dict[str, spatial.SpatialModel] = {}


def _model(layout_text: str) -> spatial.SpatialModel:
    if layout_text not in _MODELS:
        doc = json.loads(layout_text)
        _MODELS[layout_text] = spatial.build(doc.get("layout", doc))
    return _MODELS[layout_text]


def _origin(recording: str) -> Optional[str]:
    first = recording.split("\n", 1)[0]
    return json.loads(first).get("origin")


def execute(task: Task) -> dict:
    """One point: generate, radio metrics, optionally blind replay of every strategy. Runs in a worker process."""
    point, study = task.point, task.study
    rid = point.label()
    scenario = build_scenario(study, point)
    try:
        g = gen.generate(scenario, point.seed, layout=study.layout_ref(point.layout))
    except Exception as e:                                           # generation failure is exit 3, never skipped
        raise RunFailure(f"{rid}: generation failed: {e}") from e
    origin = _origin(g.recording)
    if origin != ORIGIN:
        raise RunRefused(f"{rid}: recording origin is {origin!r}; only origin {ORIGIN!r} is supported in a sensitivity study")
    out: dict = {"index": task.index, "point": point, "radio": RM.radio_metrics(g.recording, task.cfg),
                 "layoutInfo": RM.layout_info(g.layout), "strategies": {}, "truthLinesPassed": 0, "truthLinesRemoved": 0}
    if task.binary is None:
        return out
    neutral = Path(tempfile.mkdtemp(prefix="blind-", dir=task.work))
    try:
        stripped, removed = R.strip_for_estimator(g.recording)
        out["truthLinesRemoved"] = removed
        out["truthLinesPassed"] = R.count_truth_lines(stripped)
        assert out["truthLinesPassed"] == 0, "blind-input violated: a truth line reached the adapter"
        (neutral / "input.jsonl").write_text(stripped, encoding="utf-8", newline="\n")
        (neutral / "layout.json").write_text(g.layout, encoding="utf-8", newline="\n")
        try:
            ticks, _doc = R.run(Path(task.binary), neutral / "input.jsonl", neutral / "layout.json", task.strategies,
                                neutral / "replay", "run", rid)
        except R.ReplayError as e:
            raise RunFailure(str(e)) from e
        truth, heard, start = parse_recording(g.recording)
        model = _model(g.layout)
        end = event_end(scenario, start)
        for sid in task.strategies:
            rm = compute_run_metrics(model, truth, ticks[sid], heard=heard, cfg=task.metric_cfg,
                                     t_start=(heard[0] if heard else None), event_end=end)
            m = {k: rm.metrics.get(k) for k in KEEP_METRICS}
            m["noFix"] = 1.0 if rm.metrics.get("noFix") else 0.0
            out["strategies"][sid] = m
        return out
    finally:
        shutil.rmtree(neutral, ignore_errors=True)


def run_points(study: Study, points: Sequence[Point], binary: Optional[Path], strategies: Sequence[str], jobs: int = 1,
               work: Optional[Path] = None, keep_going: bool = False,
               progress: Optional[Callable[[int, int], None]] = None) -> Tuple[List[dict], List[str]]:
    """(results sorted by expansion order, failure messages). Without `keep_going` the first failure stops the run.
    `RunRefused` (exit 2) is raised, not collected."""
    work = Path(work) if work else default_work_dir()
    work.mkdir(parents=True, exist_ok=True)
    cfg = RM.default_config()
    mcfg = metric_config(C.load_manifest())
    tasks = [Task(study, p, i, str(binary) if binary else None, tuple(strategies), str(work), cfg, mcfg) for i, p in enumerate(points)]
    results: List[dict] = []
    failures: List[str] = []

    def take(get):
        try:
            results.append(get())
        except RunFailure as e:
            failures.append(str(e))
            return not keep_going
        if progress:
            progress(len(results) + len(failures), len(tasks))
        return False

    if jobs > 1 and len(tasks) > 1:
        with ProcessPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(execute, t) for t in tasks]
            try:
                for f in futures:
                    if take(f.result):
                        break
            finally:
                for f in futures:
                    f.cancel()
    else:
        for t in tasks:
            if take(lambda t=t: execute(t)):
                break
    results.sort(key=lambda r: r["index"])
    return results, failures
