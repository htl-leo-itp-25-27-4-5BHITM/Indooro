"""Scenario -> recording: walk, signal, observation, writer. Deterministic for (scenario, seed, version)."""
from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional

import numpy as np

from . import crowd as crowd_mod
from . import motion, recording, rng, walker
from .observation import measurement_lines
from .scenario import Resolved, ScenarioError, load_scenario, resolve
from .signal import Beacon, SignalSimulator


@dataclass
class Generated:
    recording: str
    layout: str
    world: str
    stem: str
    crowd_dump: Optional[str] = None      # crowd-agents.jsonl text (`--dump-crowd` only)


def build_walk(r: Resolved, seed: int) -> walker.Walk:
    spec = dict(r.scenario["walker"])
    kind = spec.pop("kind")
    g = r.grid
    speed = float(spec.get("speedMps", 1.0))
    plan = [(b.id, b.x, b.y) for b in r.beacons]
    until = spec.get("untilS")
    if kind == "stand":
        return walker.stand(g, tuple(spec["cell"]) if "cell" in spec else "auto", float(spec.get("durationS", 120.0)))
    if kind == "route":
        if "waypoints" not in spec:
            raise ScenarioError("walker kind route needs waypoints", "walker.waypoints")
        return walker.route(g, [tuple(c) for c in spec["waypoints"]], speed)
    if kind == "aisle_traverse":
        return walker.aisle_traverse(g, spec.get("aisleId", "auto"), speed, until_s=until)
    if kind == "aisle_change":
        return walker.aisle_change(g, spec.get("from", "auto"), spec.get("to", "auto"), speed)
    if kind == "u_turn":
        return walker.u_turn(g, spec.get("aisleId", "auto"), speed)
    if kind == "pass_beacon":
        return walker.pass_beacon(g, plan, spec.get("beaconId", "auto"), spec.get("side", "left"), speed)
    if kind == "pause_tour":
        return walker.pause_tour(g, int(spec.get("nStops", 6)), float(spec.get("pauseS", 8.0)), speed)
    if kind == "random_tour":
        return walker.random_tour(g, rng.stream(seed, "walker"), int(spec.get("nStops", 6)), speed,
                                  float(spec.get("pauseS", 4.0)), "random_tour")
    if kind == "sparse_area_walk":
        return walker.sparse_area_walk(g, plan, int(spec.get("maxBeaconsAudible", 2)),
                                       float(spec.get("audibleRadiusM", 10.0)), speed)
    raise ScenarioError(f"unknown walker kind {kind!r}", "walker.kind")


def _beacons(r: Resolved) -> List[Beacon]:
    out = []
    for b in r.beacons:
        dead = tuple((float(e["fromS"]), float(e.get("toS", math.inf))) for e in r.events
                     if e["kind"] == "beacon_dead" and e["beacon"] == b.id)
        flaky = tuple((float(e["fromS"]), float(e.get("toS", math.inf)), float(e["lossProb"])) for e in r.events
                      if e["kind"] == "beacon_flaky" and e["beacon"] == b.id)
        out.append(Beacon(b.id, b.x, b.y, b.minor, dead=dead, flaky=flaky))
    return out


def _dump_crowd(model, duration: float) -> str:
    """Debug output: agent id, t, x, y at 1 Hz, not part of any hash."""
    times = np.arange(0, int(math.floor(duration + 1e-9)) + 1, dtype=float)
    pos = crowd_mod.agent_positions(model.agents, times)
    rows = [recording.canonical({"agent": k, "t": float(t), "x": round(float(pos[k, i, 0]), 3), "y": round(float(pos[k, i, 1]), 3)})
            for k in range(len(model.agents)) for i, t in enumerate(times)]
    return "\n".join(rows) + ("\n" if rows else "")


def run(r: Resolved, seed: int, dump_crowd: bool = False) -> Generated:
    walk = build_walk(r, seed)
    duration = float(r.scenario.get("durationS", walk.duration))
    model = crowd_mod.build_model(r.grid, r.crowd, seed, duration + 1.0) if r.crowd is not None else None
    sim = SignalSimulator(_beacons(r), r.signal, seed, grid=r.grid, crowd=model)
    packets = sim.packets_vec(walk.pose_many, 0.0, duration)
    declared_power = {d["id"]: d["measuredPower"] for d in r.declared}
    lines: List[dict] = measurement_lines(packets, 0.0, r.device["mode"], declared_power, r.obs, r.start_epoch)
    period = 1.0
    steps = int(math.floor(duration / period + 1e-9))
    times = np.arange(0, steps + 1) * period
    xy, _ = walk.pose_many(times)
    for t, (x, y) in zip(times, xy):
        lines.append({"type": "truth", "t": r.start_epoch + float(t), "x": float(x), "y": float(y), "kind": "continuous"})
    if r.scenario["walker"]["kind"] == "pause_tour":
        for k, (t, x, y) in enumerate(walk.stops, 1):
            if t <= duration:
                lines.append({"type": "truth", "t": r.start_epoch + t, "x": x, "y": y, "marker": f"M{k}", "kind": "marker"})
    if r.motion is not None:
        lines += motion.motion_lines(walk, r.motion, seed, duration, r.start_epoch)
    summary = {"kind": r.scenario["walker"]["kind"], "label": walk.label, "durationS": duration,
               "packets": len(packets), "aisleIds": _aisle_sequence(r, xy)}
    stem = f"{r.scenario['id']}-seed{seed}"
    return Generated(recording.recording_text(r, seed, lines), recording.layout_text(r),
                     recording.world_text(r, seed, summary, model), stem,
                     _dump_crowd(model, duration) if (dump_crowd and model is not None) else None)


def _aisle_sequence(r: Resolved, xy: np.ndarray) -> List[str]:
    seq: List[str] = []
    for x, y in xy:
        a = r.grid.aisle_id_at(float(x), float(y))
        if a and (not seq or seq[-1] != a):
            seq.append(a)
    return seq


def generate(ref_or_scenario, seed: int, layout: Optional[str] = None, plan: Optional[str] = None,
             world: Optional[str] = None, motion: Optional[str] = None, crowd: Optional[str] = None,
             carry: Optional[str] = None, dump_crowd: bool = False) -> Generated:
    scenario = load_scenario(ref_or_scenario) if isinstance(ref_or_scenario, str) else ref_or_scenario
    return run(resolve(scenario, layout, plan, world, motion, crowd, carry), seed, dump_crowd)


def write(gen: Generated, out_dir: str | Path) -> List[Path]:
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    paths = [out / f"{gen.stem}.jsonl", out / f"{gen.stem}.layout.json", out / f"{gen.stem}.world.json"]
    texts = [gen.recording, gen.layout, gen.world]
    if gen.crowd_dump is not None:
        paths.append(out / "crowd-agents.jsonl")
        texts.append(gen.crowd_dump)
    for p, text in zip(paths, texts):
        p.write_text(text, encoding="utf-8", newline="\n")
    return paths
