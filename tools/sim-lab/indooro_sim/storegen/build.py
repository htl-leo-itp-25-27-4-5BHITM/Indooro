"""Deterministic store generation (design D3).

`draw_candidate(archetype, seed)` returns every drawn parameter and the layout. The layout is built in an abstract
frame (u across the aisles, v along them) and transposed for horizontal stores, so every pattern works in both
orientations. All randomness comes from `indooro_sim.rng` streams keyed by the archetype id; nothing reads the
wall clock, the environment, the global random state or the network.

Nothing here repairs a candidate: `generate` (in `validate`) redraws or fails.
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from typing import Any, Dict, List, Optional, Tuple

from ..rng import stream
from . import EXPORT_DATE, SHOP_PREFIX, SHOP_SUFFIX

ID_BASE = 9_100_000_000
PALETTE = ("#2196F3", "#4CAF50", "#FF9800", "#9C27B0", "#E91E63", "#009688", "#795548", "#607D8B")
NEUTRAL = "#E5E7EB"
CHECKOUT_GAP = 1          # free cells between two checkouts and to the walls
BAND = 2                  # free band between the last shelf row and the checkout row


class NoFit(Exception):
    """One draw could not be completed inside the archetype ranges (counted as a draw)."""


@dataclass
class Intent:
    """An aisle the construction intends: used by the aisle check (design D4 item 3)."""
    kind: str                      # "vertical" | "horizontal" in the output frame
    probe: Tuple[int, int]         # cell (x, y) in the middle of a block segment
    width: int


@dataclass
class Candidate:
    layout: dict
    resolved: Dict[str, Any]
    intents: List[Intent] = field(default_factory=list)


def stream_key(archetype_id: str) -> str:
    return "storegen/" + archetype_id


def _ints(rng, lo: int, hi: int) -> int:
    return int(rng.integers(lo, hi + 1))


def _pick(rng, options: List[int]) -> int:
    return int(options[int(rng.integers(0, len(options)))])


def _zone_values(lo: int, hi: int) -> List[int]:
    return [v for v in range(lo, hi + 1) if v != 1]


def _partitionable(lo: int, hi: int, limit: int, single: bool) -> List[int]:
    """Segment lengths that can be cut into pieces of lo..hi (exactly one piece for islands)."""
    if single:
        return list(range(lo, hi + 1))
    out = []
    for s in range(lo, limit + 1):
        n = -(-s // hi)  # smallest piece count
        if n * lo <= s:
            out.append(s)
    return out


def _sums(options: List[int], count: int) -> List[set]:
    """sums[j] = totals reachable with j segments (each length from options)."""
    sums: List[set] = [{0}]
    for _ in range(count):
        sums.append({a + b for a in sums[-1] for b in options})
    return sums


def _cut(rng, length: int, lo: int, hi: int, single: bool) -> List[int]:
    """Cuts a row segment into shelf pieces of lo..hi metres (one piece for islands)."""
    if single:
        return [length]
    n_lo, n_hi = -(-length // hi), length // lo
    n = _ints(rng, n_lo, n_hi)
    pieces = [lo] * n
    extra = length - n * lo
    while extra > 0:
        room = [i for i, p in enumerate(pieces) if p < hi]
        pieces[_pick(rng, room)] += 1
        extra -= 1
    return pieces


def _distribute(rng, count: int, lo: int, hi: int, total: int) -> List[int]:
    """`count` integers in lo..hi summing to `total`."""
    vals = [lo] * count
    extra = total - count * lo
    while extra > 0:
        room = [i for i, v in enumerate(vals) if v < hi]
        vals[_pick(rng, room)] += 1
        extra -= 1
    return vals


def draw_structure(arch: dict, rng) -> Dict[str, Any]:
    """Draws every structural parameter in the abstract frame. Raises NoFit when the ranges cannot hold a store."""
    pattern = arch["pattern"]
    orient = arch["orientation"]
    if orient == "either":
        orient = "vertical" if _ints(rng, 0, 1) == 0 else "horizontal"
    size = arch["size"]
    across_rng = size["widthM"] if orient == "vertical" else size["heightM"]
    along_rng = size["heightM"] if orient == "vertical" else size["widthM"]

    ws = arch["wallShelving"]
    wall = _ints(rng, *ws["depthM"]) if float(rng.random()) < ws["probability"] else 0
    depth = _ints(rng, *arch["blockDepthM"])
    amin, amax = arch["aisleWidthM"]

    # --- across the aisles: columns and aisle widths
    cols = [c for c in range(1, 200)
            if 2 * wall + c * depth + (c + 1) * amin <= across_rng[1]
            and 2 * wall + c * depth + (c + 1) * amax >= across_rng[0]]
    if not cols:
        raise NoFit("no block column count fits the store width range")
    c = _pick(rng, cols)
    w_min, w_max = 2 * wall + c * depth + (c + 1) * amin, 2 * wall + c * depth + (c + 1) * amax
    across = _ints(rng, max(across_rng[0], w_min), min(across_rng[1], w_max))
    widths = _distribute(rng, c + 1, amin, amax, across - 2 * wall - c * depth)

    # --- along the aisles
    k = _ints(rng, *arch["crossAisles"])
    cws = [_ints(rng, *arch["crossAisleWidthM"]) for _ in range(k)]
    back = _pick(rng, _zone_values(*arch["backZoneDepthM"]))
    front = _ints(rng, *arch["frontZoneDepthM"])
    lo, hi = arch["blockLengthM"]
    single = pattern == "islands"
    seg_opts = _partitionable(lo, hi, along_rng[1], single)
    sums = _sums(seg_opts, k + 1)
    fixed = back + front + sum(cws)
    totals = sorted(t for t in sums[k + 1] if along_rng[0] <= fixed + t <= along_rng[1])
    if not totals:
        raise NoFit("no segment lengths fit the store length range")
    body = _pick(rng, totals)
    segs: List[int] = []
    rest = body
    for i in range(k + 1):
        left = k - i
        cand = [s for s in seg_opts if (rest - s) in sums[left]]
        s = _pick(rng, cand)
        segs.append(s)
        rest -= s
    along = fixed + body

    # --- front zone: entrance and checkout row
    ent = arch["entrance"]
    ew, ed = _ints(rng, *ent["widthM"]), _ints(rng, *ent["depthM"])
    position = ent["position"][_ints(rng, 0, len(ent["position"]) - 1)]
    if ew > across - 4:
        raise NoFit("entrance wider than the store")
    if front < ed:
        raise NoFit("front zone shallower than the entrance")
    e0 = {"left": 0, "right": across - ew, "centre": (across - ew) // 2}[position]
    co = arch["checkouts"]
    cd = _ints(rng, *co["depthM"])
    if front < cd + BAND:
        raise NoFit("front zone too shallow for the checkout row")
    left_span, right_span = (CHECKOUT_GAP, e0 - CHECKOUT_GAP), (e0 + ew + CHECKOUT_GAP, across - CHECKOUT_GAP)
    span = max((left_span, right_span), key=lambda s: (s[1] - s[0], s == right_span))
    room = span[1] - span[0]
    wlo, whi = co["widthM"]
    cap = (room + CHECKOUT_GAP) // (wlo + CHECKOUT_GAP)
    n_lo, n_hi = co["count"][0], min(co["count"][1], cap)
    if n_lo > n_hi:
        raise NoFit("checkout row does not fit beside the entrance")
    n = _ints(rng, n_lo, n_hi)
    avail = room - (n - 1) * CHECKOUT_GAP
    total_w = _ints(rng, n * wlo, min(n * whi, avail))
    cw_list = _distribute(rng, n, wlo, whi, total_w)
    used = total_w + (n - 1) * CHECKOUT_GAP
    start = span[0] + _ints(rng, 0, room - used)

    cols_cut = []   # per column (wall left, blocks, wall right): pieces per segment
    n_cols = c + (2 if wall else 0)
    for _ in range(n_cols):
        cols_cut.append([_cut(rng, s, lo, hi, single) for s in segs])
    return {
        "pattern": pattern, "orientation": orient, "across": across, "along": along, "wallDepthM": wall,
        "blockDepthM": depth, "blockColumns": c, "aisleWidthsM": widths, "crossAisleWidthsM": cws,
        "backZoneDepthM": back, "frontZoneDepthM": front, "segmentLengthsM": segs, "pieces": cols_cut,
        "entrance": {"widthM": ew, "depthM": ed, "position": position, "offsetM": e0},
        "checkoutRow": {"count": n, "depthM": cd, "widthsM": cw_list, "startM": start},
    }


def _rect(orient: str, u: int, v: int, du: int, dv: int) -> Tuple[int, int, int, int]:
    """Abstract (u across, v along) rectangle to output (x, y, width, height)."""
    return (u, v, du, dv) if orient == "vertical" else (v, u, dv, du)


def build_layout(arch: dict, st: Dict[str, Any], seed: int, rng_elem) -> Tuple[dict, List[Intent]]:
    orient = st["orientation"]
    across, along = st["across"], st["along"]
    wall, depth, c = st["wallDepthM"], st["blockDepthM"], st["blockColumns"]
    widths, cws, segs = st["aisleWidthsM"], st["crossAisleWidthsM"], st["segmentLengthsM"]
    back, front = st["backZoneDepthM"], st["frontZoneDepthM"]

    # segment start positions along v
    seg_start, v = [], back
    for i, s in enumerate(segs):
        seg_start.append(v)
        v += s + (cws[i] if i < len(cws) else 0)
    body_end = v

    # column x positions: (u0, du) of every shelf column (wall left, blocks, wall right)
    columns: List[Tuple[int, int]] = []
    aisles_u: List[Tuple[int, int]] = []
    cursor = wall
    if wall:
        columns.append((0, wall))
    for i in range(c):
        aisles_u.append((cursor, widths[i]))
        columns.append((cursor + widths[i], depth))
        cursor += widths[i] + depth
    aisles_u.append((cursor, widths[c]))
    if wall:
        columns.append((across - wall, wall))

    perm = [int(i) for i in rng_elem.permutation(len(PALETTE))]
    shelves = []  # (y, x, rect, dept_index, section)
    for ci, (u0, du) in enumerate(columns):
        section = 0
        for si, pieces in enumerate(st["pieces"][ci]):
            pv = seg_start[si]
            for length in pieces:
                section += 1
                x, y, w, h = _rect(orient, u0, pv, du, length)
                shelves.append((y, x, (x, y, w, h), ci, section))
                pv += length
    shelves.sort(key=lambda t: (t[0], t[1]))

    elements: List[dict] = []
    n = 0
    for _, _, (x, y, w, h), ci, section in shelves:
        n += 1
        elements.append({"id": ID_BASE + n, "type": "shelf", "x": x, "y": y, "width": w, "height": h,
                         "label": f"Regal {n}", "color": PALETTE[perm[ci % len(PALETTE)]],
                         "category": f"{501 + ci}/{section}", "meter": section})
    row = st["checkoutRow"]
    cu = row["startM"]
    boxes = []
    for wd in row["widthsM"]:
        boxes.append(_rect(orient, cu, along - row["depthM"], wd, row["depthM"]))
        cu += wd + CHECKOUT_GAP
    boxes.sort(key=lambda b: (b[0], b[1]))
    for i, (x, y, w, h) in enumerate(boxes, start=1):
        n += 1
        elements.append({"id": ID_BASE + n, "type": "checkout", "x": x, "y": y, "width": w, "height": h,
                         "label": f"Kasse {i}", "color": NEUTRAL})
    ent = st["entrance"]
    x, y, w, h = _rect(orient, ent["offsetM"], along - ent["depthM"], ent["widthM"], ent["depthM"])
    n += 1
    elements.append({"id": ID_BASE + n, "type": "entrance", "x": x, "y": y, "width": w, "height": h,
                     "label": "Eingang", "color": NEUTRAL})

    gw, gh = (across, along) if orient == "vertical" else (along, across)
    layout = {
        "shopName": f"{SHOP_PREFIX} {arch['id']} seed {seed} {SHOP_SUFFIX}",
        "gridSize": {"width": gw, "height": gh},
        "exportDate": EXPORT_DATE,
        "elements": elements,
    }

    # intended aisles, probed in the middle of the first segment (design D4 item 3)
    intents: List[Intent] = []
    mid_v = seg_start[0] + segs[0] // 2
    for (u0, wd) in aisles_u:
        x, y, _, _ = _rect(orient, u0 + wd // 2, mid_v, 1, 1)
        intents.append(Intent(orient, (x, y), wd))
    cross_kind = "horizontal" if orient == "vertical" else "vertical"
    u_mid = columns[1 if wall else 0][0] + depth // 2 if c else 0
    for i, wd in enumerate(cws):
        pv = seg_start[i] + segs[i] + wd // 2
        x, y, _, _ = _rect(orient, u_mid, pv, 1, 1)
        intents.append(Intent(cross_kind, (x, y), wd))
    return layout, intents


def draw_candidate(arch: dict, seed: int, rng_layout, rng_elem) -> Candidate:
    st = draw_structure(arch, rng_layout)
    layout, intents = build_layout(arch, st, seed, rng_elem)
    resolved = {k: v for k, v in st.items() if k != "pieces"}
    resolved["shelfPieces"] = [[len(p) for p in col] for col in st["pieces"]]
    return Candidate(layout, resolved, intents)


def streams(arch: dict, seed: int):
    key = stream_key(arch["id"])
    return stream(seed, "layout", key), stream(seed, "element", key)


def dumps(doc: Any) -> str:
    """The canonical writer: fixed key order (insertion order), two-space indent, one trailing newline."""
    return json.dumps(doc, indent=2, ensure_ascii=False) + "\n"
