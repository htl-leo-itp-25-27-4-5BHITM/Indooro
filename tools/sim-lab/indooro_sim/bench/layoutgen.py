"""Deterministic generator of Indooro layout JSON for the benchmark's scoring layouts (design D5).

`simlab layoutgen --seed S --aisles N --aisle-width-m W --shelf-depth-m "3-5" --cross-aisles K --size WxH` writes a
layout (`shopName`, `gridSize`, `elements[]` of `shelf`, `checkout`, `entrance`) that is *synthetic*: it is not a real
store. The result is validated with the derived spatial model (`indooro_sim.spatial`): every shelf access cell and the
entrance must lie in one connected component, otherwise generation fails (exit 3) and names the shelf.

Geometry is on the 1 m raster of the spatial model: the aisle width is floored to whole metres (a 1.6 m request gives
1 m), depths and positions are integers. Vertical aisles run north-south; cross aisles (2 m) split every shelf block.
"""
from __future__ import annotations

import json
import re
from typing import Dict, List, Optional, Tuple

import numpy as np

from .. import spatial

CROSS_AISLE_M = 2
LABEL = "SYNTHETIC: generated layout, not a real store."


class LayoutGenError(ValueError):
    """Invalid parameters (exit 2) or an invalid result (exit 3, `unreachable` lists the shelf labels)."""

    def __init__(self, message: str, exit_code: int = 2, unreachable: Optional[List[str]] = None):
        super().__init__(message)
        self.exit_code = exit_code
        self.unreachable = unreachable or []


def parse_size(text: str) -> Tuple[int, int]:
    m = re.fullmatch(r"(\d+)x(\d+)", text.strip())
    if not m:
        raise LayoutGenError(f"--size must look like 40x60, got {text!r}")
    return int(m.group(1)), int(m.group(2))


def parse_depth(text: str) -> Tuple[int, int]:
    m = re.fullmatch(r"(\d+)(?:-(\d+))?", text.strip())
    if not m:
        raise LayoutGenError(f"--shelf-depth-m must look like 3-5, got {text!r}")
    lo = int(m.group(1))
    hi = int(m.group(2) or lo)
    if lo < 1 or hi < lo:
        raise LayoutGenError(f"--shelf-depth-m range invalid: {text!r}")
    return lo, hi


def _split(total: int, parts: int, rng: np.random.Generator) -> List[int]:
    """`parts` positive integers summing to `total`, as even as possible with a seeded +-1 jitter."""
    base, extra = divmod(total, parts)
    sizes = [base] * parts
    for i in rng.permutation(parts)[:extra]:
        sizes[int(i)] += 1
    for _ in range(parts):
        a, b = (int(v) for v in rng.integers(0, parts, size=2))
        if a != b and sizes[a] > 2 and sizes[b] > 0:
            sizes[a] -= 1
            sizes[b] += 1
    return sizes


def generate(seed: int, aisles: int, aisle_width_m: float, shelf_depth: Tuple[int, int], cross_aisles: int,
             size: Tuple[int, int], name: Optional[str] = None, side_margin: int = 1, top_margin: int = 2,
             front_m: int = 7, enclose_shelf: bool = False) -> dict:
    cols, rows = size
    aw = int(aisle_width_m)
    if aisles < 1 or cross_aisles < 0 or aw < 0 or cols < 4 or rows < 8:
        raise LayoutGenError("aisles >= 1, cross aisles >= 0, aisle width >= 0 and a size of at least 4x8 are required")
    lo, hi = shelf_depth
    rng = np.random.default_rng([int(seed) & 0xFFFFFFFF, 0x1A70])
    depths = [int(v) for v in rng.integers(lo, hi + 1, size=aisles + 1)]
    free = cols - 2 * side_margin - sum(depths) - aisles * aw
    while free < 0 and any(d > lo for d in depths):      # too wide: narrow random blocks down to the minimum depth
        i = int(rng.integers(0, len(depths)))
        if depths[i] > lo:
            depths[i] -= 1
            free += 1
    if free < 0:
        raise LayoutGenError(f"size {cols}x{rows} is too small for {aisles} aisles of {aw} m and shelf depth {lo}-{hi} m "
                             f"(needs {cols - free})")
    while free > 0 and any(d < hi for d in depths):
        i = int(rng.integers(0, len(depths)))
        if depths[i] < hi:
            depths[i] += 1
            free -= 1
    left = side_margin + free // 2
    y0, y1 = top_margin, rows - front_m
    length = y1 - y0
    segments_n = cross_aisles + 1
    if length - cross_aisles * CROSS_AISLE_M < segments_n:
        raise LayoutGenError(f"height {rows} is too small for {cross_aisles} cross aisles")
    seg = _split(length - cross_aisles * CROSS_AISLE_M, segments_n, rng)
    elements: List[dict] = []

    def add(kind: str, x: int, y: int, w: int, h: int, label: str, **extra) -> None:
        elements.append({"id": len(elements) + 1, "type": kind, "x": x, "y": y, "width": w, "height": h,
                         "label": label, **extra})

    x = left
    n_shelf = 0
    for b, depth in enumerate(depths):
        y = y0
        for s, length_s in enumerate(seg):
            n_shelf += 1
            add("shelf", x, y, depth, length_s, f"Regal {b + 1}.{s + 1}", category=f"G{n_shelf:02d}")
            y += length_s + CROSS_AISLE_M
        x += depth + aw
    if enclose_shelf:     # negative-test input: wall one inner shelf in with a closed ring (it cannot be reached)
        inner = next(e for e in elements if e["type"] == "shelf" and e["x"] > left)
        ix, iy, iw, ih = inner["x"], inner["y"], inner["width"], inner["height"]
        for k, (rx, ry, rw, rh) in enumerate(((ix - 1, iy - 1, iw + 2, 1), (ix - 1, iy + ih, iw + 2, 1),
                                              (ix - 1, iy, 1, ih), (ix + iw, iy, 1, ih)), 1):
            add("shelf", rx, ry, rw, rh, f"Ring {k}")
    # front zone: checkouts on the left (gaps of 2 m between them), entrance in the middle of the bottom edge
    cx = side_margin
    for i in range(3):
        if cx + 3 > cols - side_margin:
            break
        add("checkout", cx, rows - front_m + 2, 3, 2, f"Kasse {i + 1}")
        cx += 5
    add("entrance", max(0, cols // 2 - 3), rows - 2, min(6, cols), 2, "Eingang")
    return {"shopName": name or f"gen-seed{seed}", "gridSize": {"width": cols, "height": rows}, "elements": elements}


def unreachable_shelves(layout: dict) -> List[str]:
    """Labels of shelves whose access cell is missing or outside the component of the entrance, plus a note when the
    entrance itself is not on the walkable grid."""
    derived = spatial.derive(layout)
    comps = {c["id"]: c["size"] for c in derived["components"]}
    entrance_comps = {e["componentId"] for e in derived["entrances"] if e["componentId"]}
    if not entrance_comps:
        return ["entrance"]
    main = max(entrance_comps, key=lambda c: comps[c])
    elements = layout["elements"]
    bad = []
    for t in derived["targets"]:
        if not t["reachable"] or t["accessComponentId"] != main:
            bad.append(str(elements[t["index"]].get("label", t["index"])))
    return bad


def generate_valid(*args, **kwargs) -> dict:
    layout = generate(*args, **kwargs)
    bad = unreachable_shelves(layout)
    if bad:
        raise LayoutGenError("unreachable: " + ", ".join(bad), exit_code=3, unreachable=bad)
    return layout


def dumps(layout: dict) -> str:
    return json.dumps(layout, sort_keys=True, indent=1, ensure_ascii=False) + "\n"


def register(sub) -> None:
    """`simlab layoutgen` (exit codes: 0 ok, 2 invalid input, 3 invalid result, e.g. an unreachable shelf)."""
    g = sub.add_parser("layoutgen", help="generate a deterministic synthetic Indooro layout (benchmark scoring layouts)")
    g.add_argument("--seed", type=int, required=True)
    g.add_argument("--aisles", type=int, default=6)
    g.add_argument("--aisle-width-m", type=float, default=2.0, dest="aisle_width")
    g.add_argument("--shelf-depth-m", default="3-5", dest="depth")
    g.add_argument("--cross-aisles", type=int, default=1, dest="cross")
    g.add_argument("--size", default="44x52")
    g.add_argument("--name", default=None)
    g.add_argument("--out", required=True, help="layout JSON file to write")
    g.add_argument("--enclose-shelf", action="store_true", dest="enclose",
                   help="negative-test input: wall one shelf in (generation must fail with exit 3)")
    g.set_defaults(fn=_cmd)


def _cmd(a) -> int:
    import sys
    from pathlib import Path
    try:
        layout = generate_valid(a.seed, a.aisles, a.aisle_width, parse_depth(a.depth), a.cross, parse_size(a.size),
                                name=a.name, enclose_shelf=a.enclose)
    except LayoutGenError as e:
        print(f"error: {e}", file=sys.stderr)
        return e.exit_code
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text(dumps(layout), encoding="utf-8", newline="\n")
    print(Path(a.out).name)
    return 0
