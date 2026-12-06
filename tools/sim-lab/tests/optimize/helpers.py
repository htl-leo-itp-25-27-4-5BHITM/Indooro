"""Shared builders of the optimizer tests."""
from __future__ import annotations

import json
from pathlib import Path

from indooro_sim.layout import grid_from_layout
from indooro_sim.optimize.candidates import Candidate, CandidateSet, _hash
from indooro_sim.plan_eval.suite import World

ROOT = Path(__file__).resolve().parents[2]


def world(wid="nominal") -> World:
    doc = json.loads((ROOT / "scenarios" / "worlds" / f"{wid}.json").read_text(encoding="utf-8"))
    return World(wid, dict(doc["params"]), float(doc.get("deviceOffsetDb", 0.0)), f"{wid}.json", "0" * 64)


def room_grid(width=12, height=5):
    """An empty room (no shelves): every cell walkable."""
    doc = {"shopName": "room", "gridSize": {"width": width, "height": height}, "elements": [
        {"id": "e", "type": "entrance", "x": 0, "y": 0, "width": 1, "height": 1}]}
    return grid_from_layout(doc, "room")


def cset(points) -> CandidateSet:
    items = tuple(Candidate(i, float(x), float(y), m) for i, (x, y, m) in enumerate(sorted(points)))
    return CandidateSet("test", items, _hash(items))
