"""Corpus manifest `benchmark/corpus.json`: suites, expansion to runs, corpus hash (design D2).

The corpus hash is the SHA-256 of the canonical JSON of the manifest plus the bytes of every referenced layout, plan,
world and scenario file. A baseline is valid only for the corpus hash it records.
"""
from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from .. import scenario as sc
from . import BENCH_ROOT

SUITES = ("smoke", "tuning", "scoring")
SWEPT_PARAMS = ("p1m_dbm", "path_loss_n", "shelf_loss_db_per_m", "device.offsetDb")
FAMILIES = ("matched", "mismatched")
EXCLUSION_REASONS = ("NO_CROSS_AISLE", "FEWER_THAN_TWO_AISLES", "NOT_GENERATABLE")   # closed set (EP-83 design D4)


class CorpusError(ValueError):
    """Invalid manifest or reference (exit 2)."""


@dataclass(frozen=True)
class RunSpec:
    """One recording of a suite; every strategy of the suite is replayed on it."""
    suite: str
    layout: str
    scenario: str
    world: str
    seed: int
    family: str

    @property
    def base(self) -> str:
        return f"{self.suite}__{self.layout}__{self.scenario}__{self.world}__s{self.seed}"


def canonical(obj) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=True)


def load_manifest(path: Optional[Path] = None) -> dict:
    p = Path(path) if path else BENCH_ROOT / "corpus.json"
    try:
        m = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise CorpusError(f"cannot read corpus manifest {p}: {e}") from e
    validate(m)
    m["_root"] = str(p.resolve().parent)
    return m


def validate(m: dict) -> None:
    for key in ("corpusVersion", "bootstrapSeed", "warmupS", "freshnessSeconds", "layouts", "worlds", "families", "suites"):
        if key not in m:
            raise CorpusError(f"corpus manifest lacks {key!r}")
    for lid, spec in m["layouts"].items():
        for e in spec.get("excludeScenarios", []):
            if e.get("id") not in sc.catalogue_ids():
                raise CorpusError(f"layout {lid!r}: exclusion of unknown scenario {e.get('id')!r}")
            if e.get("reason") not in EXCLUSION_REASONS:
                raise CorpusError(f"layout {lid!r}: exclusion reason {e.get('reason')!r} of {e['id']} is not one of {', '.join(EXCLUSION_REASONS)}")
            if not isinstance(e.get("note"), str) or not e["note"].strip():
                raise CorpusError(f"layout {lid!r}: exclusion of {e['id']} needs a note")
    for name, suite in m["suites"].items():
        for key in ("layouts", "scenarios", "worlds", "seeds", "strategies"):
            if not suite.get(key):
                raise CorpusError(f"suite {name!r} lacks {key!r}")
        for l in suite["layouts"]:
            if l not in m["layouts"]:
                raise CorpusError(f"suite {name!r}: unknown layout {l!r}")
        for w in suite["worlds"]:
            if w not in m["worlds"]:
                raise CorpusError(f"suite {name!r}: unknown world {w!r}")
        for s in suite["scenarios"]:
            if s not in sc.catalogue_ids():
                raise CorpusError(f"suite {name!r}: unknown scenario {s!r}")
            if m["families"].get(s) not in FAMILIES:
                raise CorpusError(f"scenario {s!r} has no family matched|mismatched")


def root(m: dict) -> Path:
    return Path(m.get("_root", BENCH_ROOT))


def layout_path(m: dict, layout_id: str) -> Path:
    spec = m["layouts"][layout_id]
    if "builtin" in spec:
        return sc.BUILTIN_LAYOUTS[spec["builtin"]]
    return root(m) / spec["file"]


def plan_path(m: dict, layout_id: str) -> Optional[Path]:
    p = m["layouts"][layout_id].get("plan")
    return root(m) / p if p else None


def layout_ref(m: dict, layout_id: str) -> str:
    """The `--layout` argument of the simulator for this layout id."""
    spec = m["layouts"][layout_id]
    return f"builtin:{spec['builtin']}" if "builtin" in spec else str(layout_path(m, layout_id))


def world_file(m: dict, world: str) -> Path:
    return (root(m) / m["worlds"][world]["file"]).resolve()


def load_world(m: dict, world: str) -> Tuple[dict, float]:
    """(params, deviceOffsetDb) of a world file. `deviceOffsetDb` is an additive receiver offset (0 when absent)."""
    doc = json.loads(world_file(m, world).read_text(encoding="utf-8"))
    return dict(doc["params"]), float(doc.get("deviceOffsetDb", 0.0))


def referenced_files(m: dict) -> Dict[str, Path]:
    files: Dict[str, Path] = {}
    used = {x for s in m["suites"].values() for x in s["layouts"]}
    for l in sorted(used):
        files[f"layout/{l}"] = layout_path(m, l)
        if plan_path(m, l):
            files[f"plan/{l}"] = plan_path(m, l)
        if m["layouts"][l].get("manifest"):
            files[f"layout-manifest/{l}"] = root(m) / m["layouts"][l]["manifest"]
    for name, suite in sorted(m["suites"].items()):
        if suite.get("familyManifest"):
            files[f"family-manifest/{name}"] = root(m) / suite["familyManifest"]
    for w in sorted({x for s in m["suites"].values() for x in s["worlds"]}):
        files[f"world/{w}"] = world_file(m, w)
    for s in sorted({x for s in m["suites"].values() for x in s["scenarios"]}):
        files[f"scenario/{s}"] = sc.SCENARIO_DIR / f"{s}.json"
    return files


def corpus_hash(m: dict) -> str:
    h = hashlib.sha256()
    clean = {k: v for k, v in m.items() if not k.startswith("_")}
    h.update(canonical(clean).encode("utf-8"))
    for key, path in referenced_files(m).items():
        data = path.read_bytes()
        h.update(f"\n{key}\n{len(data)}\n".encode("utf-8"))
        h.update(data)
    return h.hexdigest()


def expand(m: dict, suite: str, seeds_limit: Optional[int] = None) -> List[RunSpec]:
    if suite not in m["suites"]:
        raise CorpusError(f"unknown suite {suite!r}; available: {', '.join(m['suites'])}")
    s = m["suites"][suite]
    seeds = list(s["seeds"])[:seeds_limit] if seeds_limit else list(s["seeds"])
    excluded = {l: {e["id"] for e in m["layouts"][l].get("excludeScenarios", [])} for l in s["layouts"]}
    return [RunSpec(suite, l, sc_id, w, int(seed), m["families"][sc_id])
            for l in s["layouts"] for sc_id in s["scenarios"] if sc_id not in excluded[l] for w in s["worlds"] for seed in seeds]


def resolved_scenario(m: dict, spec: RunSpec) -> dict:
    """Scenario dict with the world applied: the world file's parameters sit under the scenario's own `world` block
    (the scenario wins, as for `simlab generate --world`) and the world's `deviceOffsetDb` is added to the scenario's
    device offset. The simulator is not modified."""
    doc = json.loads(json.dumps(sc.load_scenario(spec.scenario)))
    params, offset = load_world(m, spec.world)
    doc["world"] = {**params, **doc.get("world", {})}
    device = doc.setdefault("device", {})
    device["offsetDb"] = float(device.get("offsetDb", 0.0)) + offset
    return doc


def effective_values(m: dict, scenario_id: str, world: str) -> dict:
    """The effective values of the swept parameters and the declared mismatch of one (scenario, world) cell."""
    doc = resolved_scenario(m, RunSpec("x", "x", scenario_id, world, 0, m["families"][scenario_id]))
    declared = doc.get("declared", {})
    offsets = [max(abs(float(v[0])), abs(float(v[1]))) for v in declared.get("positionOffsetsM", {}).values()]
    deltas = [abs(float(v)) for v in declared.get("measuredPowerDeltaDb", {}).values()]
    w = doc["world"]
    reg = {k: sc.P.default(k) for k in ("p1m_dbm", "path_loss_n", "shelf_loss_db_per_m")}
    return {"p1m_dbm": float(w.get("p1m_dbm", reg["p1m_dbm"])), "path_loss_n": float(w.get("path_loss_n", reg["path_loss_n"])),
            "shelf_loss_db_per_m": float(w.get("shelf_loss_db_per_m", reg["shelf_loss_db_per_m"])),
            "device.offsetDb": float(doc["device"]["offsetDb"]),
            "positionOffsetM": max(offsets) if offsets else 0.0, "measuredPowerShiftDb": max(deltas) if deltas else 0.0}
