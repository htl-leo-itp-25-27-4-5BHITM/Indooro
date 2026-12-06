"""Study file `indooro-sensitivity-study/1`: load, validate (every violation at once), hash (design D3)."""
from __future__ import annotations

import hashlib
import json
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

from .. import scenario as sc
from ..bench import corpus as C
from . import DEFAULT_BOOTSTRAP_SEED, SEED_MAX, SEED_MIN, STUDY_SCHEMA
from . import factors as F

TOP_KEYS = {"schema", "id", "description", "base", "seeds", "strategies", "factors", "design", "bootstrapSeed", "thresholds", "notes"}
BASE_KEYS = {"layouts", "scenarios", "world", "device"}
FACTOR_KEYS = {"id", "levels", "baseLevel", "variant"}
THRESHOLD_OPS = (">=", "<=", ">", "<")
MIN_LEVELS, MAX_LEVELS, MAX_SEEDS = 3, 9, 30


class StudyError(ValueError):
    """Invalid study (exit 2). `problems` lists every violation found."""

    def __init__(self, problems: Sequence[str]):
        self.problems = list(problems)
        super().__init__("; ".join(self.problems))


@dataclass(frozen=True)
class FactorSpec:
    id: str
    levels: Tuple[float, ...]
    base_level: float
    variant: Optional[str]

    @property
    def factor(self) -> F.Factor:
        return F.FACTORS[self.id]


@dataclass
class Study:
    doc: dict
    path: Optional[Path]
    base_dir: Path
    id: str
    description: str
    layouts: Tuple[str, ...]
    scenarios: Tuple[str, ...]
    world: str
    device: dict
    seeds: Tuple[int, ...]
    strategies: Tuple[str, ...]
    factors: Tuple[FactorSpec, ...]
    design_kind: str
    grid_factors: Tuple[str, ...]
    thresholds: Tuple[dict, ...]
    bootstrap_seed: int
    sha256: str

    def factor(self, fid: str) -> FactorSpec:
        return next(f for f in self.factors if f.id == fid)

    # -- references to simulator inputs
    def layout_ref(self, layout: str) -> str:
        if layout.startswith("builtin:"):
            return layout
        return str(_resolve(layout, self.base_dir))

    def world_file(self) -> Path:
        named = sc.SCENARIO_DIR / "worlds" / f"{self.world}.json"
        return named if named.is_file() else _resolve(self.world, self.base_dir)

    def world_params(self) -> dict:
        return dict(json.loads(self.world_file().read_text(encoding="utf-8"))["params"])

    def corpus_hash(self) -> str:
        """SHA-256 of the canonical study plus the bytes of every layout, world and scenario file it uses."""
        h = hashlib.sha256()
        h.update(C.canonical(self.doc).encode("utf-8"))
        files: Dict[str, Path] = {}
        for l in self.layouts:
            files[f"layout/{l}"] = sc.BUILTIN_LAYOUTS[l[len("builtin:"):]] if l.startswith("builtin:") else _resolve(l, self.base_dir)
        files[f"world/{self.world}"] = self.world_file()
        for s in self.scenarios:
            files[f"scenario/{s}"] = sc.SCENARIO_DIR / f"{s}.json"
        for key in sorted(files):
            data = files[key].read_bytes()
            h.update(f"\n{key}\n{len(data)}\n".encode("utf-8"))
            h.update(data)
        return h.hexdigest()


def _resolve(ref: str, base_dir: Path) -> Path:
    p = Path(ref)
    return p if p.is_absolute() else (base_dir / p)


def _is_num(v: Any) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def _unknown_keys(obj: dict, allowed: set, path: str) -> List[str]:
    return [f"{path}.{k}: unknown key" for k in sorted(set(obj) - allowed)]


def canonical_hash(doc: dict) -> str:
    return hashlib.sha256(C.canonical(doc).encode("utf-8")).hexdigest()


def validate_doc(doc: Any, base_dir: Optional[Path] = None) -> List[str]:
    """Every violation of a study document, as `path: message` strings (empty list: valid)."""
    base_dir = Path(base_dir) if base_dir else Path.cwd()
    if not isinstance(doc, dict):
        return ["$: a study must be a JSON object"]
    errs: List[str] = _unknown_keys(doc, TOP_KEYS, "$")
    if doc.get("schema") != STUDY_SCHEMA:
        errs.append(f"$.schema: must be {STUDY_SCHEMA!r}")
    for key in ("id", "description"):
        if not isinstance(doc.get(key), str) or not doc.get(key):
            errs.append(f"$.{key}: required, a non-empty string")
    # base
    base = doc.get("base")
    if not isinstance(base, dict):
        errs.append("$.base: required object with layouts, scenarios and world")
        base = {}
    else:
        errs += _unknown_keys(base, BASE_KEYS, "$.base")
    layouts = base.get("layouts")
    if not isinstance(layouts, list) or not layouts or not all(isinstance(x, str) and x for x in layouts):
        errs.append("$.base.layouts: required, a non-empty list of layout references")
    else:
        for i, l in enumerate(layouts):
            if l.startswith("builtin:"):
                if l[len("builtin:"):] not in sc.BUILTIN_LAYOUTS:
                    errs.append(f"$.base.layouts[{i}]: unknown built-in layout {l!r}; available: "
                                + ", ".join(f"builtin:{n}" for n in sc.BUILTIN_LAYOUTS))
            elif not _resolve(l, base_dir).is_file():
                errs.append(f"$.base.layouts[{i}]: layout file {l!r} not found")
        if len(set(layouts)) != len(layouts):
            errs.append("$.base.layouts: duplicate layout")
    scen = base.get("scenarios")
    if not isinstance(scen, list) or not scen or not all(isinstance(x, str) for x in scen):
        errs.append("$.base.scenarios: required, a non-empty list of catalogue scenario ids")
    else:
        for i, s in enumerate(scen):
            if s not in sc.catalogue_ids():
                errs.append(f"$.base.scenarios[{i}]: unknown scenario {s!r}; available: {', '.join(sc.catalogue_ids())}")
        if len(set(scen)) != len(scen):
            errs.append("$.base.scenarios: duplicate scenario")
    world = base.get("world")
    if not isinstance(world, str) or not world:
        errs.append("$.base.world: required, a named world or a world file")
    elif world not in sc.world_names() and not _resolve(world, base_dir).is_file():
        errs.append(f"$.base.world: unknown world {world!r}; available: {', '.join(sc.world_names())} or a world file")
    if "device" in base and not isinstance(base["device"], dict):
        errs.append("$.base.device: must be an object")
    # seeds
    seeds = doc.get("seeds")
    if not isinstance(seeds, list) or not seeds:
        errs.append(f"$.seeds: required, 1 to {MAX_SEEDS} integers in the reserved range {SEED_MIN} to {SEED_MAX}")
    else:
        if len(seeds) > MAX_SEEDS:
            errs.append(f"$.seeds: at most {MAX_SEEDS} seeds")
        for i, s in enumerate(seeds):
            if not _is_int(s) or not (SEED_MIN <= s <= SEED_MAX):
                errs.append(f"$.seeds[{i}]: {s!r} is outside the reserved study seed range {SEED_MIN} to {SEED_MAX} "
                            "(the benchmark uses 1 to 10 and 1001 to 1010)")
        if len(set(map(repr, seeds))) != len(seeds):
            errs.append("$.seeds: duplicate seed")
    strategies = doc.get("strategies")
    if not isinstance(strategies, list) or not strategies or not all(isinstance(x, str) and x for x in strategies):
        errs.append("$.strategies: required, a non-empty list of strategy ids")
    elif len(set(strategies)) != len(strategies):
        errs.append("$.strategies: duplicate strategy id")
    if "bootstrapSeed" in doc and (not _is_int(doc["bootstrapSeed"]) or doc["bootstrapSeed"] < 0):
        errs.append("$.bootstrapSeed: must be a non-negative integer")
    # factors
    fids: List[str] = []
    factors = doc.get("factors")
    if not isinstance(factors, list) or not factors:
        errs.append("$.factors: required, a non-empty list of factors")
        factors = []
    for i, f in enumerate(factors):
        p = f"$.factors[{i}]"
        if not isinstance(f, dict):
            errs.append(f"{p}: must be an object")
            continue
        errs += _unknown_keys(f, FACTOR_KEYS, p)
        fid = f.get("id")
        fac = F.FACTORS.get(fid) if isinstance(fid, str) else None
        if fac is None:
            errs.append(f"{p}.id: unknown factor {fid!r}; known factors: {', '.join(F.known_ids())}")
        else:
            if fid in fids:
                errs.append(f"{p}.id: factor {fid} listed twice")
            fids.append(fid)
        levels = f.get("levels")
        if not isinstance(levels, list) or not all(_is_num(x) for x in levels):
            errs.append(f"{p}.levels: required, a list of numbers")
            continue
        if not (MIN_LEVELS <= len(levels) <= MAX_LEVELS):
            errs.append(f"{p}.levels: {len(levels)} levels; a factor needs {MIN_LEVELS} to {MAX_LEVELS}")
        if any(b <= a for a, b in zip(levels, levels[1:])):
            errs.append(f"{p}.levels: levels must be strictly increasing, got {levels}")
        if fac is not None:
            lo, hi = fac.valid_range
            bad = [x for x in levels if not (lo <= x <= hi)]
            if bad:
                errs.append(f"{p}.levels: {bad} outside the valid range {lo} to {hi} {fac.unit} of {fid}")
        bl = f.get("baseLevel")
        if not _is_num(bl):
            errs.append(f"{p}.baseLevel: required, a number")
        elif bl not in levels:
            errs.append(f"{p}.baseLevel: {bl} is not one of the levels {levels}")
        if "variant" in f:
            if fac is not None and f["variant"] not in fac.variants:
                allowed = ", ".join(fac.variants) if fac.variants else "none (this factor has no variants)"
                errs.append(f"{p}.variant: {f['variant']!r} is not a variant of {fid}; allowed: {allowed}")
    # design
    design = doc.get("design")
    if not isinstance(design, dict) or design.get("kind") not in ("oat", "grid"):
        errs.append("$.design.kind: required, 'oat' or 'grid'")
    elif design["kind"] == "oat":
        errs += _unknown_keys(design, {"kind"}, "$.design")
    else:
        errs += _unknown_keys(design, {"kind", "factors"}, "$.design")
        gf = design.get("factors")
        if not isinstance(gf, list) or len(gf) != 2:
            n = len(gf) if isinstance(gf, list) else 0
            errs.append(f"$.design.factors: a grid takes exactly two factors, got {n}; use design kind 'oat' (one-at-a-time) "
                        "to vary more factors (a full factorial over many factors explodes and 10 seeds cannot resolve the interactions)")
        else:
            for g in gf:
                if g not in fids:
                    errs.append(f"$.design.factors: {g!r} is not listed in $.factors")
            if gf[0] == gf[1]:
                errs.append("$.design.factors: the two grid factors must differ")
            elif set(gf) <= set(fids) and set(fids) != set(gf):
                errs.append("$.factors: a grid study lists exactly its two grid factors; other factors belong in a one-at-a-time study")
    # thresholds
    th = doc.get("thresholds", [])
    if not isinstance(th, list):
        errs.append("$.thresholds: must be a list")
    else:
        for i, t in enumerate(th):
            if not isinstance(t, dict) or set(t) != {"metric", "op", "value"} or not isinstance(t.get("metric"), str) \
                    or t.get("op") not in THRESHOLD_OPS or not _is_num(t.get("value")):
                errs.append(f"$.thresholds[{i}]: needs metric (string), op (one of {', '.join(THRESHOLD_OPS)}) and value (number)")
    if "notes" in doc and not isinstance(doc["notes"], str):
        errs.append("$.notes: must be a string")
    return errs


def load_study(path: str | Path) -> Study:
    p = Path(path)
    try:
        doc = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise StudyError([f"cannot read {p}: {e}"]) from e
    return from_doc(doc, p)


def from_doc(doc: dict, path: Optional[Path] = None) -> Study:
    base_dir = Path(path).resolve().parent if path else Path.cwd()
    errs = validate_doc(doc, base_dir)
    if errs:
        raise StudyError(errs)
    base = doc["base"]
    specs = tuple(FactorSpec(f["id"], tuple(float(x) for x in f["levels"]), float(f["baseLevel"]),
                             f.get("variant") or F.FACTORS[f["id"]].default_variant) for f in doc["factors"])
    design = doc["design"]
    return Study(doc=doc, path=Path(path) if path else None, base_dir=base_dir, id=doc["id"], description=doc["description"],
                 layouts=tuple(base["layouts"]), scenarios=tuple(base["scenarios"]), world=base["world"],
                 device=dict(base.get("device", {})), seeds=tuple(int(s) for s in doc["seeds"]),
                 strategies=tuple(doc["strategies"]), factors=specs, design_kind=design["kind"],
                 grid_factors=tuple(design.get("factors", ())), thresholds=tuple(doc.get("thresholds", ())),
                 bootstrap_seed=int(doc.get("bootstrapSeed", DEFAULT_BOOTSTRAP_SEED)), sha256=canonical_hash(doc))
