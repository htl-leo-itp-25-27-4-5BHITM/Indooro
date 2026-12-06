"""Derived spatial model of a store layout (OpenSpec capability `spatial-store-model`).

Port of the reference implementation `spatial/reference/spatial_model.py` into the simulator package (adoption
change `add-simulation-lab-core`, task 2.2). `derive(layout, params)` returns exactly the `expected` shape of the
conformance vectors `spatial/vectors/*.json` (tests/test_spatial_vectors.py compares them); `build(layout)` adds the
numpy arrays the simulator needs (blocked cells, the element that blocks a cell, aisle id per cell).

Frame: 1 unit = 1 m, origin top left, x right, y down, cell (i, j) covers [i, i+1) x [j, j+1), node id j * cols + i.
Pure function of the layout: no global state, no randomness, no clock.
"""
from __future__ import annotations

import math
from collections import deque
from dataclasses import dataclass
from typing import Any, Optional

import numpy as np

DEFAULT_PARAMS = {"aisleReach": 3, "entranceSnapMaxMeters": 2.0}
NON_BLOCKING_TYPES = frozenset({"beacon", "entrance", "anchor", "poi"})
OVERLAP_EPSILON = 1e-6  # metres, linear tolerance of the rotated overlap test
SNAP_TOLERANCE = 1e-9  # slack for "distance does not exceed entranceSnapMaxMeters"

Cell = tuple[int, int]


def _number(value: Any) -> Optional[float]:
    """JSON number as float, None for anything else (bool, string, null, non-finite)."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return None
    return float(value) if math.isfinite(value) else None


class _Element:
    """One layout element after validation (requirement: Blocking depends on the element type)."""

    __slots__ = ("index", "id", "type", "x", "y", "w", "h", "rotation", "access_angle", "category", "valid")

    def __init__(self, index: int, node: Any) -> None:
        node = node if isinstance(node, dict) else {}
        self.index = index
        self.id = node.get("id")
        raw_type = node.get("type")
        self.type = raw_type if isinstance(raw_type, str) else ""
        x, y = _number(node.get("x")), _number(node.get("y"))
        self.x = x if x is not None else math.nan
        self.y = y if y is not None else math.nan
        valid = x is not None and y is not None
        size = []
        for key in ("width", "height"):
            raw = node.get(key)
            if raw is None:
                size.append(1.0)  # missing size counts as 1
                continue
            number = _number(raw)
            if number is None or number <= 0:
                valid = False  # present but unusable: element is ignored
                size.append(1.0)
            else:
                size.append(number)
        self.w, self.h = size
        rotation = _number(node.get("rotation"))
        self.rotation = rotation if rotation is not None else 0.0  # non-numeric rotation counts as absent
        self.access_angle = _number(node.get("accessAngle"))
        category = node.get("category")
        self.category = category if isinstance(category, str) else ""
        self.valid = valid

    @property
    def blocks(self) -> bool:
        return self.valid and self.type not in NON_BLOCKING_TYPES

    @property
    def centre(self) -> tuple[float, float]:
        return self.x + self.w / 2, self.y + self.h / 2


# ------------------------------------------------------------------ footprint

def _rotated_corners(e: _Element) -> list[tuple[float, float]]:
    cx, cy = e.centre
    hw, hh = e.w / 2, e.h / 2
    radians = math.radians(e.rotation)
    cos, sin = math.cos(radians), math.sin(radians)
    local = ((-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh))
    return [(cx + px * cos - py * sin, cy + px * sin + py * cos) for px, py in local]


def _project(points: list[tuple[float, float]], axis: tuple[float, float]) -> tuple[float, float]:
    values = [px * axis[0] + py * axis[1] for px, py in points]
    return min(values), max(values)


def _overlaps(i: int, j: int, corners: list[tuple[float, float]], axes: list[tuple[float, float]]) -> bool:
    """Requirement "Footprint of an element": overlap strictly greater than 1e-6 m on all four axes."""
    cell = [(float(i), float(j)), (i + 1.0, float(j)), (i + 1.0, j + 1.0), (float(i), j + 1.0)]
    for axis in axes:
        c_lo, c_hi = _project(cell, axis)
        r_lo, r_hi = _project(corners, axis)
        if min(c_hi, r_hi) - max(c_lo, r_lo) <= OVERLAP_EPSILON:
            return False
    return True


def _footprint(e: _Element, cols: int, rows: int) -> set[Cell]:
    cells: set[Cell] = set()
    if cols < 1 or rows < 1:
        return cells
    if math.fmod(e.rotation, 360.0) == 0.0:
        x0, y0 = math.floor(e.x), math.floor(e.y)
        x1 = x0 + max(1, math.ceil(e.w))
        y1 = y0 + max(1, math.ceil(e.h))
        for j in range(max(0, y0), min(rows, y1)):
            for i in range(max(0, x0), min(cols, x1)):
                cells.add((i, j))
        return cells
    corners = _rotated_corners(e)
    edge_a = (corners[1][0] - corners[0][0], corners[1][1] - corners[0][1])
    edge_b = (corners[3][0] - corners[0][0], corners[3][1] - corners[0][1])
    len_a, len_b = math.hypot(*edge_a), math.hypot(*edge_b)
    if not (len_a > 0 and len_b > 0):
        return cells
    axes = [(1.0, 0.0), (0.0, 1.0), (edge_a[0] / len_a, edge_a[1] / len_a), (edge_b[0] / len_b, edge_b[1] / len_b)]
    xs, ys = [c[0] for c in corners], [c[1] for c in corners]
    x0, x1 = max(0, math.floor(min(xs))), min(cols, math.ceil(max(xs)))
    y0, y1 = max(0, math.floor(min(ys))), min(rows, math.ceil(max(ys)))
    for j in range(y0, y1):
        for i in range(x0, x1):
            if _overlaps(i, j, corners, axes):
                cells.add((i, j))
    return cells


# -------------------------------------------------------------------- outline

def _boundary(layout: dict) -> Optional[list[tuple[float, float]]]:
    raw = layout.get("boundary")
    if not isinstance(raw, list) or len(raw) < 3:
        return None
    points = []
    for vertex in raw:
        if not isinstance(vertex, list) or len(vertex) != 2:
            return None
        x, y = _number(vertex[0]), _number(vertex[1])
        if x is None or y is None:
            return None
        points.append((x, y))
    return points


def _in_polygon(px: float, py: float, poly: list[tuple[float, float]]) -> bool:
    """Point inside or on the polygon (ray casting; boundary counts as inside)."""
    inside = False
    n = len(poly)
    for k in range(n):
        ax, ay = poly[k]
        bx, by = poly[(k + 1) % n]
        cross = (bx - ax) * (py - ay) - (by - ay) * (px - ax)
        if (abs(cross) <= 1e-9 and min(ax, bx) - 1e-9 <= px <= max(ax, bx) + 1e-9
                and min(ay, by) - 1e-9 <= py <= max(ay, by) + 1e-9):
            return True
        if (ay > py) != (by > py) and px < (bx - ax) * (py - ay) / (by - ay) + ax:
            inside = not inside
    return inside


# ---------------------------------------------------------------------- derive

def _grid_dimension(value: Any) -> int:
    number = _number(value)
    return int(math.floor(number)) if number is not None and number >= 1 else 0


def derive(layout: dict, params: Optional[dict] = None) -> dict:
    """Derives the spatial model (the ``expected`` shape of the conformance vectors). Does not mutate the input."""
    return _derive(layout, params)[0]


def _derive(layout: dict, params: Optional[dict] = None) -> tuple[dict, dict[int, set[Cell]]]:
    p = dict(DEFAULT_PARAMS)
    p.update(params or {})
    reach = int(p["aisleReach"])
    snap_max = float(p["entranceSnapMaxMeters"])

    grid = layout.get("gridSize") if isinstance(layout, dict) else None
    grid = grid if isinstance(grid, dict) else {}
    cols, rows = _grid_dimension(grid.get("width")), _grid_dimension(grid.get("height"))
    if cols < 1 or rows < 1:
        cols = rows = 0
    raw_elements = layout.get("elements") if isinstance(layout, dict) else None
    elements = [_Element(i, node) for i, node in enumerate(raw_elements if isinstance(raw_elements, list) else [])]

    # Blocking and outline (requirements: Blocking depends on the element type; Walkable cells and graph).
    footprints: dict[int, set[Cell]] = {}
    blocked_by_element: set[Cell] = set()
    for e in elements:
        if e.blocks:
            footprints[e.index] = _footprint(e, cols, rows)
            blocked_by_element |= footprints[e.index]
    polygon = _boundary(layout) if isinstance(layout, dict) else None
    walkable: set[Cell] = set()
    for j in range(rows):
        for i in range(cols):
            if (i, j) in blocked_by_element:
                continue
            if polygon is not None and not _in_polygon(i + 0.5, j + 0.5, polygon):
                continue
            walkable.add((i, j))
    blocked_rows = ["".join("." if (i, j) in walkable else "#" for i in range(cols)) for j in range(rows)]

    # Connected components, ids by first cell in row-major order (requirement: Connected components).
    component_of: dict[Cell, int] = {}
    components: list[dict] = []
    for j in range(rows):
        for i in range(cols):
            if (i, j) not in walkable or (i, j) in component_of:
                continue
            number = len(components)
            component_of[(i, j)] = number
            queue, size = deque([(i, j)]), 0
            while queue:
                cx, cy = queue.popleft()
                size += 1
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if (nx, ny) in walkable and (nx, ny) not in component_of:
                        component_of[(nx, ny)] = number
                        queue.append((nx, ny))
            components.append({"id": f"k{number}", "size": size, "firstCell": [i, j]})

    def comp_id(cell: Cell) -> str:
        return f"k{component_of[cell]}"

    # Entrance cells (requirement: Entrance cells).
    entrances: list[dict] = []
    entrance_components: set[int] = set()
    for e in elements:
        if e.type != "entrance":
            continue
        cell = _nearest_walkable(e, walkable, cols, snap_max) if e.valid else None
        if cell is None:
            entrances.append({"index": e.index, "cell": None, "componentId": None})
        else:
            entrance_components.add(component_of[cell])
            entrances.append({"index": e.index, "cell": [cell[0], cell[1]], "componentId": comp_id(cell)})

    # Targets and access cells (requirement: Target elements and shelf access cells).
    targets: list[dict] = []
    for e in elements:
        if not e.blocks or not _is_target(e):
            continue
        targets.append(_access(e, footprints[e.index], walkable, cols, component_of, entrance_components))

    aisles = _aisles(walkable, blocked_by_element, cols, rows, reach, component_of)
    model = {
        "grid": {"cols": cols, "rows": rows, "cellSize": 1},
        "blockedRows": blocked_rows,
        "components": components,
        "entrances": entrances,
        "targets": targets,
        "aisles": aisles,
    }
    return model, footprints


def _nearest_walkable(e: _Element, walkable: set[Cell], cols: int, snap_max: float) -> Optional[Cell]:
    px, py = e.centre
    best: Optional[tuple[float, int, Cell]] = None
    for (i, j) in walkable:
        d = math.hypot(i + 0.5 - px, j + 0.5 - py)
        key = (d, j * cols + i, (i, j))
        if best is None or key[:2] < best[:2]:
            best = key
    if best is None or best[0] > snap_max + SNAP_TOLERANCE:
        return None
    return best[2]


def _is_target(e: _Element) -> bool:
    if e.type == "shelf":
        return True
    # Deviation from Java ShelfMatching.categoryBase (first non-empty segment): the spec says the part before
    # the first "/", so "/dairy" is not a target here.
    return e.type != "wall" and e.category.split("/", 1)[0].strip() != ""


def _access(e: _Element, footprint: set[Cell], walkable: set[Cell], cols: int, component_of: dict[Cell, int],
            entrance_components: set[int]) -> dict:
    ring = {
        (cx + dx, cy + dy)
        for (cx, cy) in footprint
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
        if (cx + dx, cy + dy) in walkable and (cx + dx, cy + dy) not in footprint
    }
    reachable = any(component_of[c] in entrance_components for c in ring)
    in_entrance = {c for c in ring if component_of[c] in entrance_components}
    pool = in_entrance if in_entrance else ring
    preferred: set[Cell] = set()
    if pool:
        if e.access_angle is not None:
            side = int(math.floor((e.access_angle % 360.0) / 90.0 + 0.5)) % 4  # 0 top, 1 right, 2 bottom, 3 left
            preferred = _side_cells(side, footprint, pool)
        if not preferred:
            xs = [c[0] for c in footprint]
            ys = [c[1] for c in footprint]
            fw, fh = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
            sides = (0, 2) if fw >= fh else (1, 3)
            if fw == fh:
                sides = (0, 1, 2, 3)
            for side in sides:
                preferred |= _side_cells(side, footprint, pool)
        if not preferred:
            preferred = set(pool)
    result: dict[str, Any] = {"index": e.index, "reachable": reachable, "accessCell": None,
                              "accessComponentId": None, "candidateCount": len(preferred)}
    if preferred:
        ex, ey = e.centre
        best = min(preferred, key=lambda c: (math.hypot(c[0] + 0.5 - ex, c[1] + 0.5 - ey), c[1] * cols + c[0]))
        result["accessCell"] = [best[0], best[1]]
        result["accessComponentId"] = f"k{component_of[best]}"
    return result


_SIDE_STEP = {0: (0, 1), 1: (-1, 0), 2: (0, -1), 3: (1, 0)}  # offset from the ring cell back to the footprint


def _side_cells(side: int, footprint: set[Cell], pool: set[Cell]) -> set[Cell]:
    dx, dy = _SIDE_STEP[side]
    return {c for c in pool if (c[0] + dx, c[1] + dy) in footprint}


# ---------------------------------------------------------------------- aisles

def _aisles(walkable: set[Cell], blocked_by_element: set[Cell], cols: int, rows: int, reach: int,
            component_of: dict[Cell, int]) -> list[dict]:
    """Requirement "Aisle segments". Port of ``_aisle_labels`` (tools/sim-lab/indooro_sim/layout.py) with the
    differences: aisleReach is a parameter, "wall" also covers cells outside the outline (not only the grid),
    and the ids are stable (orientation letter plus first cell) instead of running numbers."""

    def solid(x: int, y: int) -> bool:  # outside the outline or blocked
        return (x, y) not in walkable

    def blocked(x: int, y: int) -> bool:  # blocked by an element, not merely outside the outline
        return (x, y) in blocked_by_element

    def ray(x: int, y: int, dx: int, dy: int) -> Optional[int]:
        return next((k for k in range(1, reach + 1) if solid(x + dx * k, y + dy * k)), None)

    kind: dict[Cell, str] = {}
    width: dict[Cell, int] = {}
    for j in range(rows):
        for i in range(cols):
            if (i, j) not in walkable:
                continue
            l, r, u, d = ray(i, j, -1, 0), ray(i, j, 1, 0), ray(i, j, 0, -1), ray(i, j, 0, 1)
            lr = l is not None and r is not None and (blocked(i - l, j) or blocked(i + r, j))
            ud = u is not None and d is not None and (blocked(i, j - u) or blocked(i, j + d))
            if lr and not ud:
                k = "V"
            elif ud and not lr:
                k = "H"
            elif lr and ud:
                k = "V" if l + r <= u + d else "H"
            else:
                continue
            kind[(i, j)] = k
            width[(i, j)] = (l + r - 1) if k == "V" else (u + d - 1)

    seen: set[Cell] = set()
    aisles: list[dict] = []
    for j in range(rows):
        for i in range(cols):
            if (i, j) not in kind or (i, j) in seen:
                continue
            k = kind[(i, j)]
            members = [(i, j)]
            seen.add((i, j))
            queue = deque([(i, j)])
            while queue:
                cx, cy = queue.popleft()
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if kind.get((nx, ny)) == k and (nx, ny) not in seen:
                        seen.add((nx, ny))
                        members.append((nx, ny))
                        queue.append((nx, ny))
            runs: list[list[int]] = []
            for (x, y) in sorted(members, key=lambda c: (c[1], c[0])):
                if runs and runs[-1][0] == y and runs[-1][2] == x - 1:
                    runs[-1][2] = x
                else:
                    runs.append([y, x, x])
            widths = [width[c] for c in members]
            aisles.append({
                "id": f"{k}{i}_{j}",
                "orientation": "vertical" if k == "V" else "horizontal",
                "cellCount": len(members),
                "minWidth": min(widths),
                "maxWidth": max(widths),
                "componentId": f"k{component_of[(i, j)]}",
                "runs": runs,
            })
    return aisles  # discovery order = row-major order of each aisle's first cell


def aisle_at(model: dict, x: float, y: float) -> Optional[str]:
    """Id of the aisle containing the cell of the point (x, y) in metres, else None."""
    cx, cy = int(math.floor(x)), int(math.floor(y))
    for aisle in model["aisles"]:
        for run_y, x0, x1 in aisle["runs"]:
            if run_y == cy and x0 <= cx <= x1:
                return aisle["id"]
    return None


# ----------------------------------------------------------------------- simulator view

@dataclass(frozen=True)
class SpatialModel:
    """The derived model plus numpy arrays for the simulator (all indexed [row, col] = [y, x])."""
    cols: int
    rows: int
    model: dict
    walkable: np.ndarray       # bool: cell is walkable (not blocked, inside the outline)
    obstacle_id: np.ndarray    # int32: layout element index that blocks the cell, -1 when no element blocks it
    aisle_index: np.ndarray    # int32: 0 = no aisle, k = k-th aisle of model["aisles"] (1-based)
    aisle_ids: tuple[str, ...]
    component: np.ndarray      # int32: component number, -1 for blocked cells
    elements: tuple[dict, ...]

    def aisle_id(self, x: float, y: float) -> Optional[str]:
        cx, cy = int(math.floor(x)), int(math.floor(y))
        if not (0 <= cx < self.cols and 0 <= cy < self.rows):
            return None
        k = int(self.aisle_index[cy, cx])
        return self.aisle_ids[k - 1] if k else None


def build(layout: dict, params: Optional[dict] = None) -> SpatialModel:
    model, footprints = _derive(layout, params)
    cols, rows = model["grid"]["cols"], model["grid"]["rows"]
    walkable = np.zeros((rows, cols), dtype=bool)
    for j, row in enumerate(model["blockedRows"]):
        for i, ch in enumerate(row):
            walkable[j, i] = ch == "."
    obstacle = -np.ones((rows, cols), dtype=np.int32)
    for index in sorted(footprints):  # ascending, so the highest element index wins an overlap (deterministic)
        for (i, j) in footprints[index]:
            obstacle[j, i] = index
    aisle_index = np.zeros((rows, cols), dtype=np.int32)
    for k, aisle in enumerate(model["aisles"], start=1):
        for (y, x0, x1) in aisle["runs"]:
            aisle_index[y, x0:x1 + 1] = k
    component = -np.ones((rows, cols), dtype=np.int32)
    order = {c["id"]: n for n, c in enumerate(model["components"])}
    # component membership is not part of the expected shape per cell: recompute by flood fill on the grid
    seen = np.zeros((rows, cols), dtype=bool)
    number = 0
    for j in range(rows):
        for i in range(cols):
            if walkable[j, i] and not seen[j, i]:
                stack = [(i, j)]
                seen[j, i] = True
                while stack:
                    cx, cy = stack.pop()
                    component[cy, cx] = number
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if 0 <= nx < cols and 0 <= ny < rows and walkable[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            stack.append((nx, ny))
                number += 1
    assert len(order) == number
    raw = layout.get("elements") if isinstance(layout, dict) else None
    elements = tuple(e if isinstance(e, dict) else {} for e in (raw if isinstance(raw, list) else []))
    return SpatialModel(cols, rows, model, walkable, obstacle, aisle_index,
                        tuple(a["id"] for a in model["aisles"]), component, elements)
