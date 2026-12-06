"""Family selection (design D5): stores that differ structurally by at least a minimum distance."""
from __future__ import annotations

import hashlib
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Sequence

from . import GENERATOR_NAME, LABEL, STOREGEN_VERSION, archetype as A, fingerprint
from .build import dumps
from .store import Store, make_store
from .validate import StoreGenError

DEFAULT_MIN_DISTANCE = 0.12   # provisional, see docs/STOREGEN.md "Choosing the default distance"
DEFAULT_MAX_TRIES = 500


class FamilyExhausted(Exception):
    """`--count` stores were not found within `--max-tries` candidates (CLI exit code 4)."""

    def __init__(self, message: str, result: "FamilyResult") -> None:
        super().__init__(f"E_FAMILY_EXHAUSTED: {message}")
        self.result = result


@dataclass
class FamilyResult:
    id: str
    manifest: dict
    manifest_text: str
    stores: List[Store] = field(default_factory=list)

    @property
    def file_name(self) -> str:
        return f"family-{self.id}.json"


def family_id(archetypes: Sequence[dict], count: int, base_seed: int, min_distance: float, max_tries: int) -> str:
    request = {"archetypes": [A.sha256(a) for a in archetypes], "count": count, "baseSeed": base_seed,
               "minDistance": min_distance, "maxTries": max_tries}
    digest = hashlib.sha256(A.canonical_json(request)).hexdigest()[:8]
    name = archetypes[0]["id"] if len(archetypes) == 1 else "mixed"
    return f"{name}-n{count}-b{base_seed}-{digest}"


def build_family(archetypes: Sequence[dict], count: int, base_seed: int, min_distance: float = DEFAULT_MIN_DISTANCE,
                 max_tries: int = DEFAULT_MAX_TRIES) -> FamilyResult:
    """Greedy: seeds base, base+1, ... (all archetypes in the given order for each seed); a candidate is kept when its
    distance to every kept store is at least `min_distance`. Deterministic. Raises FamilyExhausted."""
    kept: List[Store] = []
    kept_rows: List[dict] = []
    skipped: List[dict] = []
    tries = 0
    seed = base_seed
    exhausted = False
    while len(kept) < count and not exhausted:
        for arch in archetypes:
            if len(kept) >= count:
                break
            if tries >= max_tries:
                exhausted = True
                break
            tries += 1
            try:
                store = make_store(arch, seed)
            except StoreGenError as e:
                skipped.append({"archetype": arch["id"], "seed": seed, "reason": "NO_FIT",
                                "nearestKeptDistance": None, "nearestSeed": None, "nearestArchetype": None,
                                "detail": str(e)[:300]})
                continue
            nearest: Optional[float] = None
            near: Optional[Store] = None
            for k in kept:
                d = fingerprint.distance(store.fingerprint, k.fingerprint)
                if nearest is None or d < nearest:
                    nearest, near = d, k
            if nearest is not None and nearest < min_distance:
                skipped.append({"archetype": arch["id"], "seed": seed, "reason": "NEAR_EXISTING",
                                "nearestKeptDistance": nearest, "nearestSeed": near.seed,
                                "nearestArchetype": near.archetype_id})
                continue
            kept.append(store)
            kept_rows.append({"archetype": arch["id"], "seed": seed, "layout": store.layout_name,
                              "manifest": store.manifest_name, "layoutSha256": store.layout_sha256,
                              "nearestKeptDistance": nearest})
        seed += 1
    fid = family_id(archetypes, count, base_seed, min_distance, max_tries)
    matrix = [[0.0 if i == j else fingerprint.distance(a.fingerprint, b.fingerprint)
               for j, b in enumerate(kept)] for i, a in enumerate(kept)]
    seen: Dict[str, str] = {}
    for a in archetypes:
        seen.setdefault(a["id"], A.sha256(a))
    manifest = {
        "schema": "indooro-storegen-family/1",
        "origin": "synthetic",
        "label": LABEL,
        "id": fid,
        "generator": {"name": GENERATOR_NAME, "version": STOREGEN_VERSION},
        "request": {"archetypes": [a["id"] for a in archetypes], "count": count, "baseSeed": base_seed,
                    "minDistance": min_distance, "maxTries": max_tries},
        "archetypes": [{"id": k, "sha256": v} for k, v in seen.items()],
        "kept": kept_rows,
        "skipped": skipped,
        "distanceMatrix": matrix,
        "complete": len(kept) == count,
    }
    result = FamilyResult(fid, manifest, dumps(manifest), kept)
    if len(kept) < count:
        raise FamilyExhausted(f"found {len(kept)} of {count} stores with distance >= {min_distance} in "
                              f"{tries} tries", result)
    return result
