"""Baseline file, regression rule and `check` (design D7).

Exit codes of `check`: 0 ok (improvements print "re-baseline recommended"), 4 regression, 5 baseline stale
(corpus hash differs, a gated strategy is missing, or a known strategy has no baseline for its pipeline revision).
Strategies absent from the baseline are reported as `new` and are not gated.
"""
from __future__ import annotations

import json
from pathlib import Path
from typing import Dict, List, Optional, Tuple

from . import BENCH_ROOT, LABEL, ORIGIN

EXIT_OK, EXIT_REGRESSION, EXIT_STALE = 0, 4, 5
GATE_FAMILY = "mismatched"
MIN_STRATUM_STORES = 2


def load_rule(path: Optional[Path] = None) -> dict:
    return json.loads((Path(path) if path else BENCH_ROOT / "regression-rule.json").read_text(encoding="utf-8"))


def load_baseline(path: Optional[Path] = None) -> dict:
    return json.loads((Path(path) if path else BENCH_ROOT / "baseline.json").read_text(encoding="utf-8"))


def baseline_entries(result: dict) -> dict:
    """The part of a result a baseline keeps: per strategy (id, pipeline revision) the scenario and family aggregates."""
    entries = []
    for info in result["strategies"]:
        aggs = [{"scenario": a["scenario"], "family": a["family"], "metrics": a["metrics"], "cells": a["cells"], "runs": a["runs"],
                 **({"archetype": a["archetype"], "stores": a["stores"]} if a.get("archetype") else {})}
                for a in result["aggregates"] if a["strategy"] == info["id"]]
        entries.append({"strategy": info["id"], "pipelineRevision": info["pipelineRevision"], "aggregates": aggs})
    return {"corpusVersion": result["corpus"]["version"], "corpusSha256": result["corpus"]["sha256"], "entries": entries}


def make_baseline(results: List[dict], reason: str, previous: Optional[dict]) -> dict:
    """New baseline document: revision = previous + 1, the suites of `results` replace those of the same name."""
    if not reason.strip():
        raise ValueError("--reason must not be empty")
    origins = {r["origin"] for r in results}
    if origins != {ORIGIN}:
        raise ValueError(f"a baseline holds simulated results only, got {sorted(origins)}")
    doc = previous or {"schema": "indooro-benchmark-baseline/1", "origin": ORIGIN, "label": LABEL, "revision": 0, "suites": {}}
    suites = dict(doc.get("suites", {}))
    for r in results:
        suites[r["suite"]] = baseline_entries(r)
    return {"schema": "indooro-benchmark-baseline/1", "origin": ORIGIN, "label": LABEL, "revision": int(doc.get("revision", 0)) + 1,
            "changeReason": reason.strip(), "suites": dict(sorted(suites.items()))}


def _lookup(aggs: List[dict], scenario: Optional[str], family: Optional[str], archetype: Optional[str] = None) -> Optional[dict]:
    for a in aggs:
        if a["scenario"] == scenario and a["family"] == family and a.get("archetype") == archetype:
            return a
    return None


def check(result: dict, baseline: dict, rule: dict) -> Tuple[int, List[str]]:
    lines: List[str] = []
    suite = result["suite"]
    entry = baseline.get("suites", {}).get(suite)
    if entry is None:
        return EXIT_STALE, [f"STALE: the baseline has no entry for suite {suite!r}"]
    if entry["corpusSha256"] != result["corpus"]["sha256"]:
        return EXIT_STALE, [f"STALE: corpus hash differs: baseline {entry['corpusSha256']}, result {result['corpus']['sha256']}"]
    by_id = {}
    for e in entry["entries"]:
        by_id.setdefault(e["strategy"], []).append(e)
    stale: List[str] = []
    result_ids = {s["id"] for s in result["strategies"]}
    for sid in by_id:
        if sid not in result_ids:
            stale.append(f"gated strategy {sid} is missing in the result")
    violations: List[str] = []
    improvements: List[str] = []
    for info in result["strategies"]:
        sid, rev = info["id"], info["pipelineRevision"]
        entries = by_id.get(sid)
        if not entries:
            lines.append(f"new: strategy {sid} (pipeline revision {rev}) has no baseline and is not gated")
            continue
        match = next((e for e in entries if e["pipelineRevision"] == rev), None)
        if match is None:
            have = ", ".join(sorted(e["pipelineRevision"] for e in entries))
            stale.append(f"strategy {sid}: pipeline revision mismatch, baseline {have}, result {rev}")
            continue
        for a in result["aggregates"]:
            if a["strategy"] != sid:
                continue
            arch = a.get("archetype")
            if arch and a.get("stores", 0) < MIN_STRATUM_STORES:      # a stratum of one store says little about the archetype (EP-83 D7)
                lines.append(f"exploratory: {sid} archetype={arch} has {a.get('stores', 0)} store, reported and not gated")
                continue
            if a["scenario"] is None and a["family"] != GATE_FAMILY and not arch:
                continue
            base = _lookup(match["aggregates"], a["scenario"], a["family"], arch)
            where = f"archetype={arch}" if arch else f"scenario={a['scenario']}" if a["scenario"] else f"family={a['family']}"
            if base is None:
                lines.append(f"new: {sid} {where} has no baseline aggregate")
                continue
            for metric, spec in rule["gated"].items():
                b, r = base["metrics"].get(metric, {}).get("value"), a["metrics"].get(metric, {}).get("value")
                if b is None:
                    continue
                if r is None:             # a gated metric that had a value and has none now is never a silent pass
                    violations.append(f"REGRESSION strategy={sid} {where} metric={metric} baseline={b:g} result=missing tolerance={float(spec['tolerance']):g}")
                    continue
                tol = float(spec["tolerance"])
                worse = (r - b) if spec["worse"] == "higher" else (b - r)
                if worse > tol + 1e-9:
                    violations.append(f"REGRESSION strategy={sid} {where} metric={metric} baseline={b:g} result={r:g} tolerance={tol:g}")
                elif -worse > tol + 1e-9:
                    improvements.append(f"improved strategy={sid} {where} metric={metric} baseline={b:g} result={r:g} tolerance={tol:g}")
    if stale:
        return EXIT_STALE, ["STALE: " + s for s in stale] + lines
    if violations:
        return EXIT_REGRESSION, violations + lines
    if improvements:
        lines = improvements + lines + ["re-baseline recommended"]
    return EXIT_OK, lines + ["check passed" if not improvements else "check passed with improvements"]
