"""Wrong-aisle hot spots per 1 m cell with a minimum-sample rule (design D5)."""
from __future__ import annotations

from typing import Dict, List, Sequence, Tuple

from .. import spatial
from . import ADVISORY, LABEL, LABEL_EN, ORIGIN
from . import svg

Cell = Tuple[int, int]


def accumulate(runs: Sequence[dict], strategy: str) -> Dict[Cell, List[int]]:
    """{cell: [n, correct, wrong, failed]} over all kept epochs whose truth cell has an aisle label."""
    acc: Dict[Cell, List[int]] = {}
    for r in runs:
        for x, y, code in r["strategies"][strategy]["cells"]:
            c = acc.setdefault((int(x), int(y)), [0, 0, 0, 0])
            c[0] += 1
            if code == "c":
                c[1] += 1
            elif code == "w":
                c[2] += 1
            elif code == "f":
                c[3] += 1
    return acc


def _share(a: int, n: int) -> float:
    return round(a / n, 6)


def build_grid(acc: Dict[Cell, List[int]], model: spatial.SpatialModel, min_samples: int) -> List[dict]:
    """Every cell with an aisle label, row-major. Cells with fewer than `min_samples` epochs are `insufficient`
    and carry no share values (never zero)."""
    cells: List[dict] = []
    ys, xs = (model.aisle_index > 0).nonzero()
    for y, x in sorted(zip(ys.tolist(), xs.tolist())):
        n, ok, wrong, failed = acc.get((x, y), [0, 0, 0, 0])
        insufficient = n < min_samples
        cells.append({"x": x, "y": y, "aisle": model.aisle_ids[int(model.aisle_index[y, x]) - 1], "n": n, "insufficient": insufficient,
                      "aisleCorrectShare": None if insufficient else _share(ok, n),
                      "wrongAisleShare": None if insufficient else _share(wrong, n),
                      "failedShare": None if insufficient else _share(failed, n)})
    return cells


def top_cells(cells: Sequence[dict], limit: int = 10) -> List[dict]:
    ok = [c for c in cells if not c["insufficient"]]
    return sorted(ok, key=lambda c: (-c["wrongAisleShare"], -c["n"], c["y"], c["x"]))[:limit]


def top_aisles(cells: Sequence[dict], acc: Dict[Cell, List[int]], min_samples: int, limit: int = 10) -> List[dict]:
    """Aisle segments by wrong-aisle share over their sufficient cells (epochs pooled)."""
    per: Dict[str, List[int]] = {}
    for c in cells:
        if c["insufficient"]:
            continue
        n, _, wrong, _ = acc[(c["x"], c["y"])]
        a = per.setdefault(c["aisle"], [0, 0, 0])
        a[0] += n
        a[1] += wrong
        a[2] += 1
    rows = [{"aisle": k, "n": v[0], "cells": v[2], "wrongAisleShare": _share(v[1], v[0])} for k, v in per.items() if v[0] >= min_samples]
    return sorted(rows, key=lambda r: (-r["wrongAisleShare"], -r["n"], r["aisle"]))[:limit]


def hotspot_count(cells: Sequence[dict], share_threshold: float) -> int:
    return sum(1 for c in cells if not c["insufficient"] and c["wrongAisleShare"] > share_threshold)


def hotspot_doc(plan_id: str, strategy: str, cells: Sequence[dict], acc: Dict[Cell, List[int]], cfg: dict) -> dict:
    min_samples, threshold = int(cfg["minSamples"]), float(cfg["wrongAisleShare"])
    return {"schema": "indooro-plan-hotspots/1", "origin": ORIGIN, "advisory": ADVISORY, "label": LABEL, "labelEn": LABEL_EN,
            "plan": plan_id, "strategy": strategy, "minSamples": min_samples, "hotspotShare": threshold,
            "hotspotCells": hotspot_count(cells, threshold), "insufficientCells": sum(1 for c in cells if c["insufficient"]),
            "topCells": top_cells(cells), "topAisles": top_aisles(cells, acc, min_samples), "cells": list(cells)}


def hotspot_svg(plan_id: str, strategy: str, cells: Sequence[dict], model: spatial.SpatialModel,
                beacons: Sequence[Tuple[int, float, float]], cfg: dict) -> str:
    fills = {(c["x"], c["y"]): (svg.GREY if c["insufficient"] else svg.ramp(c["wrongAisleShare"])) for c in cells}
    blocked = (~model.walkable).tolist()
    return svg.render(model.cols, model.rows, blocked, fills, beacons,
                      f"Falsche-Gang-Karte {plan_id} / {strategy}",
                      f"{LABEL}. Anteil falscher Gaenge je Zelle; grau = weniger als {int(cfg['minSamples'])} Epochen (nicht null).",
                      "hellgelb = 0, dunkelrot = 1 (Modell, nicht gemessen)")
