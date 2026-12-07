"""Suite runner: simulator -> blind copy -> `indooro-replay` -> metrics -> result (design D3, D6, D7, D12).

Generates every recording of a suite with the simulator, removes every `truth` line from a copy before the replay,
runs every strategy of the suite on that copy and scores the estimator output against the truth of the ORIGINAL
recording. The result is deterministic: no wall-clock time, cells and seeds sorted; timing goes to `run.json`.
"""
from __future__ import annotations

import json
import shutil
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from .. import __version__, spatial
from .. import generate as gen
from . import LABEL, ORIGIN, audit as A, corpus as C, replay_adapter as R, stats as S
from .metrics import Tick, compute_run_metrics


class RunFailure(RuntimeError):
    """Generation or replay failure of one run (exit 3); the message names the recording and the strategy."""


@dataclass
class Task:
    manifest: dict
    spec: C.RunSpec
    strategies: Tuple[str, ...]
    binary: str
    work: str
    keep_replay: Optional[str]


_MODEL_CACHE: Dict[str, spatial.SpatialModel] = {}


def _model(layout_doc: dict, key: str) -> spatial.SpatialModel:
    if key not in _MODEL_CACHE:
        _MODEL_CACHE[key] = spatial.build(layout_doc)
    return _MODEL_CACHE[key]


def parse_recording(text: str) -> Tuple[List[Tuple[float, float, float]], List[float], float]:
    truth, heard, start = [], [], 0.0
    for line in text.splitlines():
        d = json.loads(line)
        if d["type"] == "session":
            start = float(d["t"])
        elif d["type"] == "truth" and d.get("kind", "continuous") == "continuous":
            truth.append((float(d["t"]), float(d["x"]), float(d["y"])))
        elif d["type"] == "measurement":
            heard.append(float(d["t"]))
    return truth, sorted(heard), start


def event_end(scenario: dict, start: float) -> Optional[float]:
    ends = [float(e["toS"]) for e in scenario.get("events", [])
            if e.get("kind") in ("beacon_dead", "beacon_flaky") and "toS" in e]
    return start + max(ends) if ends else None


def metric_config(m: dict) -> dict:
    return {"warmupS": m["warmupS"], "freshnessSeconds": m["freshnessSeconds"], "jumpSpeedMps": m.get("jumpSpeedMps", 2.0),
            "epochPeriodS": 1.0 / float(m.get("epochHz", 1))}


def execute(task: Task) -> dict:
    """One recording through every strategy. Runs in a worker process."""
    m, spec = task.manifest, task.spec
    rid = spec.base
    t0 = time.perf_counter()
    scenario = C.resolved_scenario(m, spec)
    plan = C.plan_path(m, spec.layout)
    try:
        g = gen.generate(scenario, spec.seed, layout=C.layout_ref(m, spec.layout), plan=str(plan) if plan else None)
    except Exception as e:                                           # generation failure is exit 3, never skipped
        raise RunFailure(f"{rid}: generation failed: {e}") from e
    t_gen = time.perf_counter() - t0
    work = Path(task.work) / rid
    work.mkdir(parents=True, exist_ok=True)
    neutral = None
    try:
        original = work / f"{rid}.jsonl"
        layout_file = work / f"{rid}.layout.json"
        # the estimator sees neutral file names only: no scenario, world or seed in any path or `--name`
        neutral = Path(tempfile.mkdtemp(prefix="blind-", dir=task.work))
        blind = neutral / "input.jsonl"
        blind_layout = neutral / "layout.json"
        original.write_text(g.recording, encoding="utf-8", newline="\n")
        layout_file.write_text(g.layout, encoding="utf-8", newline="\n")
        stripped, removed = R.strip_for_estimator(g.recording)
        assert R.count_truth_lines(stripped) == 0, "blind-input violated: a truth line reached the adapter"
        blind.write_text(stripped, encoding="utf-8", newline="\n")
        blind_layout.write_text(g.layout, encoding="utf-8", newline="\n")
        t1 = time.perf_counter()
        ticks, doc = R.run(Path(task.binary), blind, blind_layout, task.strategies, neutral / "replay", "run", rid)
        t_replay = time.perf_counter() - t1
        truth, heard, start = parse_recording(g.recording)
        model = _model(json.loads(g.layout), f"{spec.layout}")
        cfg = metric_config(m)
        end = event_end(scenario, start)
        out: Dict[str, dict] = {}
        for sid in task.strategies:
            rm = compute_run_metrics(model, truth, ticks[sid], heard=heard, cfg=cfg, t_start=(heard[0] if heard else None),
                                     event_end=end)
            out[sid] = {"metrics": rm.metrics, "errors": rm.errors}
        if task.keep_replay:
            keep = Path(task.keep_replay)
            keep.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(original, keep / f"{rid}.jsonl")
            shutil.copyfile(layout_file, keep / f"{rid}.layout.json")
            shutil.copyfile(neutral / "replay" / "run-comparison.json", keep / f"{rid}.comparison.json")
        return {"spec": spec, "strategies": out, "truthLinesPassed": R.count_truth_lines(stripped), "truthLinesRemoved": removed,
                "config": doc.get("config", {}), "timing": {"generateS": t_gen, "replayS": t_replay, "totalS": time.perf_counter() - t0}}
    finally:
        shutil.rmtree(work, ignore_errors=True)
        if neutral is not None:
            shutil.rmtree(neutral, ignore_errors=True)


def default_work_dir() -> Path:
    import os
    return Path(os.environ.get("SIMLAB_WORK") or (C.BENCH_ROOT.parent / ".work"))


def _runs_by_cell(results: Sequence[dict], strategies: Sequence[str]) -> Dict[tuple, List[dict]]:
    cells: Dict[tuple, List[dict]] = {}
    for res in results:
        sp: C.RunSpec = res["spec"]
        for sid in strategies:
            r = res["strategies"][sid]
            cells.setdefault((sp.layout, sp.scenario, sp.world, sid, sp.family), []).append(
                {"seed": sp.seed, "metrics": r["metrics"], "errors": r["errors"]})
    for runs in cells.values():
        runs.sort(key=lambda r: r["seed"])
    return cells


def _round(o):
    if isinstance(o, float):
        return round(o, 6) + 0.0
    if isinstance(o, dict):
        return {k: _round(v) for k, v in o.items()}
    if isinstance(o, list):
        return [_round(v) for v in o]
    return o


PAIRED_METRICS = ("failureRate", "aisleCorrect", "wrongAisle", "p90", "jumpRate")


def assemble(m: dict, suite: str, results: Sequence[dict], strategies: Sequence[str], binary_identity: dict,
             audit_checks: List[dict], resamples: Optional[int] = None, strategy_info: Optional[List[dict]] = None,
             origin: str = ORIGIN, label: str = LABEL, corpus: Optional[dict] = None, warnings: Optional[List[str]] = None) -> dict:
    """Deterministic result document (`indooro-benchmark-result/1`) from the per-run results.

    `origin`, `label`, `corpus` and `warnings` are overridden only by the `external-static` suite of the dataset import
    (`indooro_sim.datasets.static_points`), whose recordings do not come from a corpus manifest."""
    seed = int(m["bootstrapSeed"])
    B = int(resamples or m.get("bootstrapResamples", S.RESAMPLES))
    cells = _runs_by_cell(results, strategies)
    cell_docs = []
    archetype_of = {l: spec["archetype"] for l, spec in m.get("layouts", {}).items() if spec.get("archetype")}
    for (layout, scenario, world, sid, family), runs in sorted(cells.items()):
        key = f"{suite}|{layout}|{scenario}|{world}|{sid}"
        summary = S.cell_summary(runs, seed, key, B)
        cell_docs.append({"suite": suite, "layout": layout, "scenario": scenario, "world": world, "strategy": sid,
                          "family": family, **({"archetype": archetype_of[layout]} if layout in archetype_of else {}),
                          "n": len(runs), "exploratory": len(runs) < S.EXPLORATORY_BELOW,
                          "runs": [{"seed": r["seed"], "noFix": r["metrics"]["noFix"], "recovered": r["metrics"]["recovered"],
                                    "metrics": {k: v for k, v in r["metrics"].items() if k not in ("noFix", "recovered")}}
                                   for r in runs], "summary": summary})
    aggregates = []
    for sid in strategies:
        groups: Dict[tuple, List[List[dict]]] = {}
        stores: Dict[str, set] = {}
        for (layout, scenario, world, s, family), runs in cells.items():
            if s != sid:
                continue
            groups.setdefault(("scenario", scenario), []).append(runs)
            groups.setdefault(("family", family), []).append(runs)
            if layout in archetype_of:                      # store families: one more level, the stores of one archetype (EP-83 D7)
                groups.setdefault(("archetype", archetype_of[layout]), []).append(runs)
                stores.setdefault(archetype_of[layout], set()).add(layout)
        for (kind, name), group_cells in sorted(groups.items()):
            agg = S.aggregate(group_cells, seed, f"{suite}|agg|{sid}|{kind}|{name}", B)
            extra = {"archetype": name, "stores": len(stores[name])} if kind == "archetype" else {}
            aggregates.append({"strategy": sid, "scenario": name if kind == "scenario" else None,
                               "family": name if kind == "family" else None, **extra, **agg})
    comparisons = []
    if len(strategies) > 1:
        base = strategies[0]
        for other in strategies[1:]:
            groups: Dict[tuple, Tuple[Dict[str, list], Dict[str, list]]] = {}
            for (layout, scenario, world, s, family), runs in cells.items():
                if s not in (base, other):
                    continue
                cid = f"{layout}|{scenario}|{world}"
                for kind, name in (("scenario", scenario), ("family", family)):
                    a, b = groups.setdefault((kind, name), ({}, {}))
                    (a if s == base else b)[cid] = runs
            for (kind, name), (ca, cb) in sorted(groups.items()):
                comparisons.append({"a": base, "b": other, "scenario": name if kind == "scenario" else None,
                                    "family": name if kind == "family" else None, "difference": "b minus a",
                                    "metrics": {met: S.paired_difference(ca, cb, met, seed, f"{suite}|pair|{base}|{other}|{kind}|{name}|{met}", B)
                                                for met in PAIRED_METRICS}})
    defaults = A.load_defaults()
    infos = strategy_info or [{"id": s, "pipelineRevision": defaults["strategies"].get(s, {}).get("pipelineRevision"),
                               "configSha256": A.config_hash(s, defaults, results[0]["config"] if results else {})}
                              for s in strategies]
    doc = {"schema": "indooro-benchmark-result/1", "origin": origin, "label": label, "suite": suite,
           "corpus": corpus or {"version": m["corpusVersion"], "sha256": C.corpus_hash(m)}, "simlab": {"version": __version__},
           "replay": binary_identity, "strategies": infos, "cells": cell_docs, "aggregates": aggregates,
           "comparisons": comparisons, "audit": {"checks": audit_checks}, "warnings": []}
    if warnings is not None:
        doc["warnings"].extend(warnings)
    elif len({c["layout"] for c in cell_docs}) == 1:
        doc["warnings"].append("SENSITIVITY STUDY ONLY: this run covers one layout and is not a score")
    if any(c["exploratory"] for c in cell_docs):
        doc["warnings"].append("some cells have fewer than 10 seeds and are exploratory")
    return _round(doc)


def run_suite(m: dict, suite: str, binary: Path, strategies: Optional[Sequence[str]] = None, seeds_limit: Optional[int] = None,
              jobs: int = 1, work: Optional[Path] = None, keep_replay: Optional[Path] = None, keep_going: bool = False,
              external_result: Optional[dict] = None, resamples: Optional[int] = None, progress=None,
              verify_families: bool = True, provenance: Optional[dict] = None) -> Tuple[dict, dict, List[str]]:
    """Returns (result, run info with timing, failures)."""
    strategies = tuple(strategies) if strategies else tuple(m["suites"][suite]["strategies"])
    specs = C.expand(m, suite, seeds_limit)
    work = Path(work) if work else default_work_dir()
    work.mkdir(parents=True, exist_ok=True)
    tasks = [Task(m, s, strategies, str(binary), str(work), str(keep_replay) if keep_replay else None) for s in specs]
    t0 = time.perf_counter()
    results: List[dict] = []
    failures: List[str] = []

    def take(fn_result):
        results.append(fn_result)
        if progress:
            progress(len(results), len(tasks))

    if jobs > 1:
        with ProcessPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(execute, t) for t in tasks]
            for f in futures:
                try:
                    take(f.result())
                except (RunFailure, R.ReplayError) as e:
                    failures.append(str(e))
                    if not keep_going:
                        for g in futures:
                            g.cancel()
                        break
    else:
        for t in tasks:
            try:
                take(execute(t))
            except (RunFailure, R.ReplayError) as e:
                failures.append(str(e))
                if not keep_going:
                    break
    if failures:
        return {}, {}, failures
    results.sort(key=lambda r: (r["spec"].layout, r["spec"].scenario, r["spec"].world, r["spec"].seed))
    blind = {"runs": len(results), "truthLinesPassed": sum(r["truthLinesPassed"] for r in results),
             "truthLinesRemoved": sum(r["truthLinesRemoved"] for r in results)}
    checks = A.run_checks(m, suite, strategies, blind=blind, external_result=external_result, verify_families=verify_families)
    result = assemble(m, suite, results, strategies, R.attach_provenance(R.identity(binary), provenance), checks, resamples)
    info = {"schema": "indooro-benchmark-run/1", "origin": ORIGIN, "suite": suite, "recordings": len(results),
            "strategies": list(strategies), "wallSeconds": round(time.perf_counter() - t0, 3), "jobs": jobs,
            "generateSeconds": round(sum(r["timing"]["generateS"] for r in results), 3),
            "replaySeconds": round(sum(r["timing"]["replayS"] for r in results), 3)}
    return result, info, []
