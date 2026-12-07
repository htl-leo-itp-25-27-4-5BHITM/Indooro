"""Validation of generated stores (design D4) and the redraw loop.

`check` never repairs anything: it returns findings. `generate` redraws a candidate from the same seeded stream
at most `MAX_DRAWS` times in total and then fails with the findings of the last attempt.

Finding codes: E_OVERLAP, E_OUTSIDE_GRID, E_UNREACHABLE_SHELF, E_POCKET, E_AISLE_WIDTH, E_BACKEND_RULE, E_RANGE
(E_STOREGEN_NO_FIT is the failure of `generate`, not a finding of a layout).
"""
from __future__ import annotations

import json
import re
import unicodedata
from collections import deque
from dataclasses import dataclass, field
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

from .. import spatial
from . import SHOP_PREFIX, SHOP_SUFFIX
from .build import Candidate, Intent, NoFit, draw_candidate, streams

MAX_DRAWS = 50
ALLOWED_TYPES = ("shelf", "checkout", "entrance")
FORBIDDEN_KEYS = ("layoutCode", "productPositions", "boundary")
MIN_ISOLATED_REGION_CELLS = 9   # EP-12 `minIsolatedRegionCells` (readiness/reachability-rule.json)

# Backend rules mirrored from backend/indooro_server/src/main/java/at/htl/service/LayoutDocumentValidator.java
MAX_DOCUMENT_BYTES = 1_048_576      # MAX_DOCUMENT_BYTES (validate)
MAX_ELEMENTS = 5_000                # MAX_ELEMENTS (validate)
MAX_TEXT_LENGTH = 200               # MAX_TEXT_LENGTH (validateText)
MAX_GRID_DIMENSION = 1_000          # MAX_GRID_DIMENSION (validate)
MAX_MOBILE_ELEMENT_ID = 9_007_199_254_740_991   # MAX_MOBILE_ELEMENT_ID (validateMobileElementIds)
MAX_INT = 2_147_483_647             # Java int range of meter (validateMeter)
CATEGORY_RE = re.compile(r"[1-9][0-9]{0,3}/[1-9][0-9]{0,2}")   # validatePublishedShelfRouting (ASCII digits)
LAYOUT_CODE_RE = re.compile(r"[0-9]{1,4}/[0-9]{1,3}/[0-9]{1,2}/[0-9]{1,2}")   # validatePublishedShelfRouting


@dataclass(frozen=True)
class Finding:
    code: str
    message: str
    element_ids: Tuple[int, ...] = ()

    def as_json(self) -> dict:
        d: Dict[str, Any] = {"code": self.code, "message": self.message}
        if self.element_ids:
            d["elementIds"] = list(self.element_ids)
        return d

    def __str__(self) -> str:
        ids = f" (elements {', '.join(map(str, self.element_ids))})" if self.element_ids else ""
        return f"{self.code}: {self.message}{ids}"


class StoreGenError(Exception):
    """Generation failed (CLI exit code 3). `findings` are those of the last attempt."""

    def __init__(self, code: str, message: str, findings: Sequence[Finding] = ()) -> None:
        super().__init__(f"{code}: {message}")
        self.code = code
        self.findings = list(findings)


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def _eid(e: dict) -> int:
    v = e.get("id")
    return v if _is_int(v) else -1


# ------------------------------------------------------------------ backend document rules

def _java_trim(s: str) -> str:
    """Java String.trim: removes characters up to U+0020 only (not Unicode white space)."""
    return s.strip("".join(chr(i) for i in range(0x21)))


_JAVA_NOT_WS = {"\u00a0", "\u2007", "\u202f"}


def _java_is_blank(s: str) -> bool:
    """Java String.isBlank (Character.isWhitespace): Unicode separators except no-break spaces, and C0 separators."""
    return all(c in "\t\n\x0b\x0c\r\x1c\x1d\x1e\x1f"
               or (unicodedata.category(c) in ("Zs", "Zl", "Zp") and c not in _JAVA_NOT_WS) for c in s)


def _utf16_len(s: str) -> int:
    """Java String.length: UTF-16 code units."""
    return len(s.encode("utf-16-le")) // 2


def _java_as_text(v: Any) -> str:
    """Java JsonNode.asText(""): empty for null and containers, the literal text for scalars."""
    if v is None or isinstance(v, (dict, list)):
        return ""
    if isinstance(v, bool):
        return "true" if v else "false"
    return v if isinstance(v, str) else repr(v)


def validate_backend_rules(layout: dict) -> List[Finding]:
    """Python re-check of LayoutDocumentValidator (validate, validateMobileElementIds,
    validatePublishedShelfRouting). A copy, not a link: it is pinned to the backend by the shared cases and the
    message inventory of storegen/parity/layout-document-parity.json (tests/storegen/test_layout_parity.py);
    the registered divergences (beacons, anchors, geometry) are listed in docs/STOREGEN.md."""
    out: List[Finding] = []

    def rule(msg: str, *ids: int) -> None:
        out.append(Finding("E_BACKEND_RULE", msg, tuple(i for i in ids if i >= 0)))

    if not isinstance(layout, dict):
        rule("layout must be a JSON object (validate)")
        return out
    if len(json.dumps(layout, separators=(",", ":"), ensure_ascii=False).encode("utf-8")) > MAX_DOCUMENT_BYTES:
        rule("document larger than 1 MiB (validate)")
    grid = layout.get("gridSize")
    if not isinstance(grid, dict):
        rule("gridSize must be an object (validate)")
        return out
    for key in ("width", "height"):
        v = grid.get(key)
        if isinstance(v, bool) or not isinstance(v, (int, float)) or not 0 < v <= MAX_GRID_DIMENSION:
            rule(f"gridSize.{key} must be > 0 and at most {MAX_GRID_DIMENSION} (validate)")
    elements = layout.get("elements")
    if not isinstance(elements, list):
        rule("elements must be a list (validate)")
        return out
    if len(elements) > MAX_ELEMENTS:
        rule(f"more than {MAX_ELEMENTS} elements (validate)")
    ids_seen: Dict[int, int] = {}
    categories: Dict[str, int] = {}
    for index, e in enumerate(elements):
        if not isinstance(e, dict):
            rule(f"elements[{index}] must be an object (validate)")
            continue
        etype = e.get("type")
        if not isinstance(etype, str) or _java_is_blank(etype):
            rule(f"elements[{index}].type is required (validate)")
        elif _utf16_len(etype) > MAX_TEXT_LENGTH:
            rule(f"elements[{index}].type is too long (validate)")
        eid = e.get("id")
        if not _is_int(eid) or eid <= 0 or eid > MAX_MOBILE_ELEMENT_ID:
            rule(f"elements[{index}].id must be a positive safe integer (validateMobileElementIds)")
        elif eid in ids_seen:
            rule(f"elements[{index}].id duplicates elements[{ids_seen[eid]}] (validateId)", eid)
        else:
            ids_seen[eid] = index
        for field in ("label", "category"):
            v = e.get(field)
            if v is not None and (not isinstance(v, str) or _utf16_len(v) > MAX_TEXT_LENGTH):
                rule(f"elements[{index}].{field} must be text of at most 200 characters (validateText)", _eid(e))
        meter = e.get("meter")
        if meter is not None and (not _is_int(meter) or not 0 <= meter <= MAX_INT):
            rule(f"elements[{index}].meter must be a whole number or null (validateMeter)", _eid(e))
        if e.get("type") != "shelf":
            continue
        cat = e.get("category")
        cat = _java_trim(cat) if isinstance(cat, str) else ""
        code = _java_trim(_java_as_text(e.get("layoutCode")))
        positions = e.get("productPositions")
        if not cat:
            if code or (isinstance(positions, list) and positions):
                rule(f"elements[{index}] needs a shelf category and section for product targets "
                     "(validatePublishedShelfRouting)", _eid(e))
            continue
        if not CATEGORY_RE.fullmatch(cat):
            rule(f"elements[{index}].category {cat!r} is not a valid shelf section (validatePublishedShelfRouting)",
                 _eid(e))
            continue
        if cat in categories:
            first = elements[categories[cat]]
            rule(f"category {cat} is assigned to two shelves (validatePublishedShelfRouting)", _eid(first), _eid(e))
        else:
            categories[cat] = index
        if meter is not None and _is_int(meter) and meter != int(cat.split("/")[1]):
            rule(f"elements[{index}].meter must equal the section of {cat} (validatePublishedShelfRouting)", _eid(e))
        if code and (not LAYOUT_CODE_RE.fullmatch(code) or not code.startswith(cat + "/")):
            rule(f"elements[{index}].layoutCode must match its category (validatePublishedShelfRouting)", _eid(e))
    return out


# ------------------------------------------------------------------ geometry

def _rects(layout: dict) -> Tuple[Optional[Tuple[int, int]], List[Tuple[dict, int, int, int, int]], List[Finding]]:
    out: List[Finding] = []
    grid = layout.get("gridSize") if isinstance(layout, dict) else None
    gw = grid.get("width") if isinstance(grid, dict) else None
    gh = grid.get("height") if isinstance(grid, dict) else None
    if not (_is_int(gw) and _is_int(gh) and gw >= 1 and gh >= 1):
        return None, [], [Finding("E_RANGE", "gridSize must hold positive integers (whole metres)")]
    rects: List[Tuple[dict, int, int, int, int]] = []
    elements = layout.get("elements")
    for index, e in enumerate(elements if isinstance(elements, list) else []):
        vals = [e.get(k) for k in ("x", "y", "width", "height")] if isinstance(e, dict) else []
        if not (vals and all(_is_int(v) for v in vals) and vals[2] >= 1 and vals[3] >= 1):
            out.append(Finding("E_RANGE", f"elements[{index}] needs integer x, y and positive integer width, height",
                               (_eid(e) if isinstance(e, dict) else -1,)))
            continue
        rects.append((e, *vals))
    return (gw, gh), rects, out


def _geometry(layout: dict) -> Tuple[List[Finding], Optional[Tuple[int, int]], List[Tuple[dict, int, int, int, int]]]:
    size, rects, out = _rects(layout)
    if size is None:
        return out, None, []
    gw, gh = size
    for e, x, y, w, h in rects:
        if x < 0 or y < 0 or x + w > gw or y + h > gh:
            out.append(Finding("E_OUTSIDE_GRID", f"element {e.get('type')} at ({x}, {y}) size {w} x {h} leaves the "
                               f"{gw} x {gh} grid", (_eid(e),)))
    owner: Dict[Tuple[int, int], int] = {}
    reported = set()
    for i, (e, x, y, w, h) in enumerate(rects):
        if e.get("type") in spatial.NON_BLOCKING_TYPES:
            continue
        for cx in range(max(x, 0), min(x + w, gw)):
            for cy in range(max(y, 0), min(y + h, gh)):
                j = owner.setdefault((cx, cy), i)
                if j != i and (j, i) not in reported:
                    reported.add((j, i))
                    out.append(Finding("E_OVERLAP", f"elements overlap at cell ({cx}, {cy})",
                                       (_eid(rects[j][0]), _eid(e))))
    return out, size, rects


# ------------------------------------------------------------------ reachability (EP-02 model and EP-12 rules)

def _spatial_findings(layout: dict, model: dict, require_entrance: bool) -> List[Finding]:
    out: List[Finding] = []
    elements = layout["elements"]
    comps = model["components"]
    if len(comps) != 1:
        out.append(Finding("E_POCKET", f"walkable cells form {len(comps)} components (sizes "
                           f"{', '.join(str(c['size']) for c in comps[:8])}); expected exactly one"))
    entrances = model["entrances"]
    if require_entrance and not entrances:
        out.append(Finding("E_POCKET", "layout has no entrance"))
    for en in entrances:
        if en["cell"] is None:
            out.append(Finding("E_POCKET", "entrance has no walkable cell", (_eid(elements[en["index"]]),)))
        elif en["componentId"] != "k0" or len(comps) != 1:
            out.append(Finding("E_POCKET", "entrance cell is not in the single component",
                               (_eid(elements[en["index"]]),)))
    for t in model["targets"]:
        if not t["reachable"] or t["accessCell"] is None:
            out.append(Finding("E_UNREACHABLE_SHELF", "target element is not reachable from the entrance",
                               (_eid(elements[t["index"]]),)))
    return out


def ep12_findings(layout: dict, size: Tuple[int, int], rects: List[Tuple[dict, int, int, int, int]]) -> List[Finding]:
    """Independent re-implementation of the EP-12 reachability rules (LayoutReachabilityAnalyzer) on integer
    layouts: reference set = components touching the entrance footprint expanded by one cell (largest component
    without entrance); SHELF_UNREACHABLE and CHECKOUT_NOT_CONNECTED (no ring cell in the reference set),
    WALKABLE_DISCONNECTED for regions of at least 9 cells (here every region, the generator allows none),
    ENTRANCE_NOT_CONNECTED. Mapped onto E_UNREACHABLE_SHELF and E_POCKET."""
    gw, gh = size
    blocked = [[False] * gw for _ in range(gh)]
    for e, x, y, w, h in rects:
        if e.get("type") not in spatial.NON_BLOCKING_TYPES:
            for cy in range(max(y, 0), min(y + h, gh)):
                for cx in range(max(x, 0), min(x + w, gw)):
                    blocked[cy][cx] = True
    comp = [[-1] * gw for _ in range(gh)]
    sizes: List[int] = []
    for sy in range(gh):
        for sx in range(gw):
            if blocked[sy][sx] or comp[sy][sx] >= 0:
                continue
            n = len(sizes)
            comp[sy][sx] = n
            q, count = deque([(sx, sy)]), 0
            while q:
                cx, cy = q.popleft()
                count += 1
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if 0 <= nx < gw and 0 <= ny < gh and not blocked[ny][nx] and comp[ny][nx] < 0:
                        comp[ny][nx] = n
                        q.append((nx, ny))
            sizes.append(count)
    out: List[Finding] = []
    if not sizes:
        return [Finding("E_POCKET", "layout has no walkable cell")]
    ref: set = set()
    entrances = [r for r in rects if r[0].get("type") == "entrance"]
    for e, x, y, w, h in entrances:
        own = {comp[cy][cx] for cy in range(max(y - 1, 0), min(y + h + 1, gh))
               for cx in range(max(x - 1, 0), min(x + w + 1, gw)) if comp[cy][cx] >= 0}
        if not own:
            out.append(Finding("E_POCKET", "ENTRANCE_NOT_CONNECTED: no walkable cell next to the entrance", (_eid(e),)))
        ref |= own
    if not entrances:
        ref.add(max(range(len(sizes)), key=lambda i: (sizes[i], -i)))
    for e, x, y, w, h in rects:
        t = e.get("type")
        if t not in ("shelf", "checkout"):
            continue
        ring = {comp[cy][cx]
                for cx in range(x - 1, x + w + 1) for cy in range(y - 1, y + h + 1)
                if 0 <= cx < gw and 0 <= cy < gh and not blocked[cy][cx]
                and (x <= cx < x + w) != (y <= cy < y + h)}   # edge-adjacent cells only (no corners)
        if not (ring & ref):
            name = "SHELF_UNREACHABLE" if t == "shelf" else "CHECKOUT_NOT_CONNECTED"
            out.append(Finding("E_UNREACHABLE_SHELF", f"{name}: no adjacent walkable cell in the entrance component",
                               (_eid(e),)))
    for i, s in enumerate(sizes):
        if i not in ref and s >= MIN_ISOLATED_REGION_CELLS:
            out.append(Finding("E_POCKET", f"WALKABLE_DISCONNECTED: isolated region of {s} cells"))
    return out


def _aisle_findings(model: dict, intents: Iterable[Intent]) -> List[Finding]:
    by_id = {a["id"]: a for a in model["aisles"]}
    out: List[Finding] = []
    for it in intents:
        x, y = it.probe
        aid = spatial.aisle_at(model, x + 0.5, y + 0.5)
        a = by_id.get(aid) if aid else None
        if a is None:
            out.append(Finding("E_AISLE_WIDTH", f"no derived aisle at probe cell ({x}, {y}); intended {it.kind} "
                               f"aisle of {it.width} m"))
        elif a["orientation"] != it.kind or not a["minWidth"] <= it.width <= a["maxWidth"]:
            out.append(Finding("E_AISLE_WIDTH", f"derived aisle {aid} is {a['orientation']} with width "
                               f"{a['minWidth']}..{a['maxWidth']}; intended {it.kind} {it.width} m"))
    return out


# ------------------------------------------------------------------ plausibility ranges

def _in(v: int, rng: Sequence[int]) -> bool:
    return rng[0] <= v <= rng[1]


def _range_findings(layout: dict, arch: dict, rects: List[Tuple[dict, int, int, int, int]]) -> List[Finding]:
    out: List[Finding] = []
    grid = layout["gridSize"]
    w, h = grid["width"], grid["height"]
    sz = arch["size"]
    if not (_in(w, sz["widthM"]) and _in(h, sz["heightM"])):
        out.append(Finding("E_RANGE", f"size {w} x {h} m outside {sz['widthM']} x {sz['heightM']}"))
    shelves = [r for r in rects if r[0].get("type") == "shelf"]
    checkouts = [r for r in rects if r[0].get("type") == "checkout"]
    if not _in(len(shelves), arch["shelfCount"]):
        out.append(Finding("E_RANGE", f"{len(shelves)} shelves outside {arch['shelfCount']}"))
    if not _in(len(checkouts), arch["checkouts"]["count"]):
        out.append(Finding("E_RANGE", f"{len(checkouts)} checkouts outside {arch['checkouts']['count']}"))
    for e, x, y, ew, eh in rects:
        if e.get("type") == "entrance" and not (min(ew, eh) >= 1):
            out.append(Finding("E_RANGE", "entrance has no size", (_eid(e),)))
    return out


def _format_findings(layout: dict) -> List[Finding]:
    out: List[Finding] = []
    name = layout.get("shopName")
    if not (isinstance(name, str) and name.startswith(SHOP_PREFIX) and name.endswith(SHOP_SUFFIX)):
        out.append(Finding("E_RANGE", f"shopName must start with {SHOP_PREFIX} and end with {SHOP_SUFFIX}"))
    for k in FORBIDDEN_KEYS + ("beacons", "anchors"):
        if k in layout:
            out.append(Finding("E_RANGE", f"generated layouts must not contain {k}"))
    for e in layout.get("elements", []):
        if isinstance(e, dict):
            if e.get("type") not in ALLOWED_TYPES:
                out.append(Finding("E_RANGE", f"element type {e.get('type')!r} is not shelf, checkout or entrance",
                                   (_eid(e),)))
            for k in FORBIDDEN_KEYS:
                if k in e:
                    out.append(Finding("E_RANGE", f"generated elements must not contain {k}", (_eid(e),)))
    return out


def check(layout: dict, archetype: Optional[dict] = None, intents: Sequence[Intent] = (),
          backend_rules: bool = True) -> List[Finding]:
    """All findings of a layout. With an archetype the generated-store rules (types, label, ranges) apply too."""
    if not isinstance(layout, dict):
        return [Finding("E_RANGE", "layout must be a JSON object")]
    findings, size, rects = _geometry(layout)
    if backend_rules:
        findings += validate_backend_rules(layout)
    if archetype is not None:
        findings += _format_findings(layout)
    if size is None:
        return findings
    model = spatial.derive(layout)
    findings += _spatial_findings(layout, model, require_entrance=archetype is not None)
    seen = {(f.code, f.element_ids) for f in findings}
    for f in ep12_findings(layout, size, rects):
        if (f.code, f.element_ids) not in seen or not f.element_ids:
            findings.append(f)
    findings += _aisle_findings(model, intents)
    if archetype is not None:
        findings += _range_findings(layout, archetype, rects)
    return findings


# ------------------------------------------------------------------ generate

@dataclass
class Generated:
    layout: dict
    resolved: Dict[str, Any]
    draws: int
    model: dict
    intents: List[Intent] = field(default_factory=list)


def generate(archetype: dict, seed: int) -> Generated:
    """Draws candidates from the seeded streams until one has no finding; at most MAX_DRAWS draws in total."""
    rng_layout, rng_elem = streams(archetype, seed)
    last: List[Finding] = []
    last_msg = "no candidate"
    for draw in range(1, MAX_DRAWS + 1):
        try:
            cand: Candidate = draw_candidate(archetype, seed, rng_layout, rng_elem)
        except NoFit as e:
            last, last_msg = [], str(e)
            continue
        found = check(cand.layout, archetype, cand.intents)
        if not found:
            return Generated(cand.layout, cand.resolved, draw, spatial.derive(cand.layout), cand.intents)
        last, last_msg = found, "; ".join(str(f) for f in found[:3])
    raise StoreGenError("E_STOREGEN_NO_FIT", f"no valid store in {MAX_DRAWS} draws for archetype "
                        f"{archetype['id']!r}, seed {seed}; last attempt: {last_msg}", last)
