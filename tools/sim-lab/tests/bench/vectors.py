"""Loader for the shared metric vectors (benchmark/vectors/metrics/*.json)."""
from __future__ import annotations

import json
from pathlib import Path

from indooro_sim import spatial
from indooro_sim.bench.metrics import Aisles, MetricConfig, Tick

VEC_DIR = Path(__file__).resolve().parents[2] / "benchmark" / "vectors" / "metrics"


def load_all():
    return [json.loads(p.read_text(encoding="utf-8")) for p in sorted(VEC_DIR.glob("*.json"))]


def ticks_of(v):
    out = []
    for k in v["ticks"]:
        p = k.get("position")
        out.append(Tick(k["t"], None if p is None else p["x"], None if p is None else p["y"], k.get("spreadMeters"),
                        k.get("confidence"), k.get("aisleID"), k.get("aisleProbability"), p is not None))
    return out


def config_of(v):
    c = v["config"]
    return MetricConfig(warmup_s=c.get("warmupS", 5.0))


def aisles_of(v):
    return Aisles.from_model(spatial.build(v["layout"]))
