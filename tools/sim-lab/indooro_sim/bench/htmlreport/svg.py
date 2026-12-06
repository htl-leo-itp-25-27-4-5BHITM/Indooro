"""Inline SVG builders (standard library only, fixed viewBox, fixed decimals, no randomness, no id from the data).

Every builder takes a `Provenance` and raises `MissingProvenance` without one. Every SVG carries `data-origin`, `<title>`,
`aria-label` and a visible label strip at the bottom of the viewBox, so a copied or exported picture keeps its label.
Colour is never the only code: markers and hatch patterns differ per strategy index. No `xmlns`, so no URL in the markup.
"""
from __future__ import annotations

import math
from dataclasses import dataclass
from typing import List, Optional, Sequence, Tuple

from .provenance import Provenance, esc, require

W = 680
LEFT = 200
RIGHT = 24
PALETTE = ("#1f6fb4", "#c2610c", "#23834f", "#a8307f", "#6b5200", "#4a4ad1", "#8a8a8a", "#0f8a8a")
SHAPES = ("circle", "square", "triangle", "diamond", "cross", "plus", "ring", "bar")
SHARE_NAMES = ("aisleCorrect", "wrongAisle", "aisleUndecided", "aisleFailed")
SHARE_COLORS = ("#23834f", "#c0392b", "#b8860b", "#555555")
INK = "#1a1a1a"
GRID = "#d0d0d0"
LABEL_MAX = 30


def num(x: float) -> str:
    """Fixed two decimals, never '-0.00'."""
    s = f"{float(x):.2f}"
    return "0.00" if s == "-0.00" else s


def short(label: str, limit: int = LABEL_MAX) -> str:
    return label if len(label) <= limit else label[: limit - 1] + "…"


def nice_ticks(lo: float, hi: float, target: int = 5) -> List[float]:
    if hi <= lo:
        hi = lo + 1.0
    raw = (hi - lo) / target
    mag = 10 ** math.floor(math.log10(raw))
    step = next(m * mag for m in (1, 2, 2.5, 5, 10) if m * mag >= raw - 1e-12)
    first = math.ceil(lo / step - 1e-9) * step
    out, k = [], 0
    while first + k * step <= hi + 1e-9 and k < 40:
        out.append(round(first + k * step, 10))
        k += 1
    return out


def tick_label(v: float) -> str:
    s = f"{v:.4f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def _scale(v: float, a: float, b: float, p: float, q: float) -> float:
    return p if b == a else p + (v - a) / (b - a) * (q - p)


def _open(prov: Provenance, title: str, height: int) -> List[str]:
    return [f'<svg viewBox="0 0 {W} {height}" width="{W}" height="{height}" role="img" data-origin="{esc(prov.origin)}" '
            f'aria-label="{esc(title)} ({esc(prov.short_text)})">',
            f"<title>{esc(title)} ({esc(prov.short_text)})</title>",
            f'<rect x="0" y="0" width="{W}" height="{height}" fill="#ffffff"/>']


def _close(prov: Provenance, parts: List[str], height: int) -> str:
    parts.append(f'<rect x="0" y="{height - 20}" width="{W}" height="20" fill="#eeeeee"/>')
    parts.append(f'<text x="8" y="{height - 6}" font-size="12" font-weight="bold" fill="{INK}">{esc(prov.short_text)}</text>')
    parts.append("</svg>")
    return "\n".join(parts)


def _text(x: float, y: float, s: str, size: int = 12, anchor: str = "start", weight: str = "normal", full: Optional[str] = None) -> str:
    inner = esc(s) if full is None else f"<title>{esc(full)}</title>{esc(s)}"
    return (f'<text x="{num(x)}" y="{num(y)}" font-size="{size}" text-anchor="{anchor}" font-weight="{weight}" fill="{INK}">{inner}</text>')


def marker(shape: str, cx: float, cy: float, color: str, hollow: bool = False, r: float = 5.0) -> str:
    fill = "#ffffff" if hollow else color
    st = f'fill="{fill}" stroke="{color}" stroke-width="1.5"'
    x, y = num(cx), num(cy)
    if shape in ("circle", "ring"):
        return f'<circle cx="{x}" cy="{y}" r="{num(r)}" {st}/>'
    if shape == "square":
        return f'<rect x="{num(cx - r)}" y="{num(cy - r)}" width="{num(2 * r)}" height="{num(2 * r)}" {st}/>'
    if shape == "triangle":
        return f'<polygon points="{x},{num(cy - r - 1)} {num(cx + r + 1)},{num(cy + r)} {num(cx - r - 1)},{num(cy + r)}" {st}/>'
    if shape == "diamond":
        return f'<polygon points="{x},{num(cy - r - 1)} {num(cx + r + 1)},{y} {x},{num(cy + r + 1)} {num(cx - r - 1)},{y}" {st}/>'
    if shape == "plus":
        return (f'<path d="M{num(cx - r)},{y} H{num(cx + r)} M{x},{num(cy - r)} V{num(cy + r)}" fill="none" stroke="{color}" stroke-width="2.5"/>')
    if shape == "cross":
        return (f'<path d="M{num(cx - r)},{num(cy - r)} L{num(cx + r)},{num(cy + r)} M{num(cx - r)},{num(cy + r)} L{num(cx + r)},{num(cy - r)}" '
                f'fill="none" stroke="{color}" stroke-width="2.5"/>')
    return f'<rect x="{num(cx - 2)}" y="{num(cy - r)}" width="4" height="{num(2 * r)}" {st}/>'


def style_of(index: int) -> Tuple[str, str]:
    return PALETTE[index % len(PALETTE)], SHAPES[index % len(SHAPES)]


def _legend(entries: Sequence[Tuple[int, str]], y: float) -> List[str]:
    out, x = [], 8.0
    for idx, label in entries:
        color, shape = style_of(idx)
        out.append(marker(shape, x + 6, y - 4, color))
        out.append(_text(x + 16, y, short(label, 22), 11, full=label))
        x += 28 + 6.5 * min(len(label), 22)
    return out


def _defs(uid: str) -> str:
    return (f'<defs><pattern id="{uid}-h1" width="6" height="6" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">'
            f'<rect width="6" height="6" fill="#ffffff"/><rect width="3" height="6" fill="{SHARE_COLORS[1]}"/></pattern>'
            f'<pattern id="{uid}-h2" width="5" height="5" patternUnits="userSpaceOnUse"><rect width="5" height="5" fill="#ffffff"/>'
            f'<circle cx="2.5" cy="2.5" r="1.4" fill="{SHARE_COLORS[2]}"/></pattern>'
            f'<pattern id="{uid}-h3" width="6" height="6" patternUnits="userSpaceOnUse"><rect width="6" height="6" fill="#ffffff"/>'
            f'<path d="M0,0 L6,6 M6,0 L0,6" stroke="{SHARE_COLORS[3]}" stroke-width="1.2"/></pattern></defs>')


def stacked_bar(rows: Sequence[Tuple[str, Optional[Sequence[Optional[float]]], str]], prov: Provenance, title: str, uid: str) -> str:
    """Rows of (label, four shares or None, note). The four shares are always drawn together in the fixed order
    correct, wrong, undecided, failed with fixed fills: solid, diagonal hatch, dots, cross-hatch."""
    require(prov)
    row_h = 30
    top = 52
    height = top + row_h * max(len(rows), 1) + 54
    parts = _open(prov, title, height)
    parts.append(_defs(uid))
    fills = (SHARE_COLORS[0], f"url(#{uid}-h1)", f"url(#{uid}-h2)", f"url(#{uid}-h3)")
    x0, x1 = LEFT, W - RIGHT - 60
    lx = 8.0
    for name, fill, col in zip(SHARE_NAMES, fills, SHARE_COLORS):
        parts.append(f'<rect x="{num(lx)}" y="12" width="14" height="12" fill="{fill}" stroke="{col}"/>')
        parts.append(_text(lx + 18, 22, name, 11))
        lx += 26 + 7 * len(name)
    for k, (label, shares, note) in enumerate(rows):
        y = top + k * row_h
        parts.append(_text(8, y + 15, short(label), 12, full=label))
        if shares is None or any(s is None for s in shares):
            parts.append(_text(x0, y + 15, "no aisle epochs" if shares is None else "incomplete shares", 12))
            continue
        cx = x0
        for s, fill, col in zip(shares, fills, SHARE_COLORS):
            w = max(0.0, min(1.0, float(s))) * (x1 - x0)
            if w > 0:
                parts.append(f'<rect x="{num(cx)}" y="{y + 4}" width="{num(w)}" height="18" fill="{fill}" stroke="{col}" stroke-width="0.8"/>')
            cx += w
        parts.append(_text(x1 + 6, y + 17, note, 11))
    base = top + row_h * max(len(rows), 1)
    parts.append(f'<path d="M{x0},{base} H{x1}" stroke="{INK}" stroke-width="1"/>')
    for t in (0.0, 0.25, 0.5, 0.75, 1.0):
        px = _scale(t, 0, 1, x0, x1)
        parts.append(f'<path d="M{num(px)},{base} v4" stroke="{INK}"/>')
        parts.append(_text(px, base + 16, tick_label(t), 11, "middle"))
    parts.append(_text((x0 + x1) / 2, base + 32, "share of aisle epochs", 11, "middle"))
    return _close(prov, parts, height)


@dataclass(frozen=True)
class Item:
    strategy: int                 # index in the sorted strategy list (marker and colour)
    value: Optional[float]
    lo: Optional[float] = None
    hi: Optional[float] = None
    hollow: bool = False
    note: str = ""                # drawn instead of a marker when value is None, for example "insufficient data (n=12)"


def dot_plot(rows: Sequence[Tuple[str, Sequence[Item]]], prov: Provenance, title: str, uid: str, xlabel: str,
             legend: Sequence[Tuple[int, str]] = (), zero_line: bool = False, xmin: Optional[float] = None) -> str:
    """Rows of (label, items). One marker per item with an optional interval whisker; hollow markers mean "no clear
    difference" or "too few data". No line joins markers of one row (this also serves the percentile markers)."""
    require(prov)
    vals = [v for _, items in rows for it in items for v in (it.value, it.lo, it.hi) if v is not None]
    lo = min(vals + ([0.0] if zero_line else [])) if vals else 0.0
    hi = max(vals + ([0.0] if zero_line else [])) if vals else 1.0
    if xmin is not None:
        lo = min(lo, xmin)
    if hi <= lo:
        hi = lo + 1.0
    pad = (hi - lo) * 0.05
    a, b = (0.0 if (lo >= 0 and not zero_line) else lo - pad), hi + pad
    x0, x1 = LEFT, W - RIGHT
    top = 40
    heights = [10 + 16 * max(1, len(items)) for _, items in rows]
    height = top + sum(heights) + 56
    parts = _open(prov, title, height)
    parts += _legend(legend, 22)
    ticks = nice_ticks(a, b)
    base = top + sum(heights)
    for t in ticks:
        px = _scale(t, a, b, x0, x1)
        parts.append(f'<path d="M{num(px)},{top} V{base}" stroke="{GRID}" stroke-width="0.8"/>')
        parts.append(_text(px, base + 16, tick_label(t), 11, "middle"))
    if zero_line and a < 0 < b:
        parts.append(f'<path d="M{num(_scale(0, a, b, x0, x1))},{top} V{base}" stroke="{INK}" stroke-width="1.4"/>')
    y = float(top)
    for (label, items), h in zip(rows, heights):
        parts.append(_text(8, y + 15, short(label), 12, full=label))
        for j, it in enumerate(items):
            cy = y + 8 + 16 * j
            color, shape = style_of(it.strategy)
            if it.value is None:
                parts.append(_text(x0 + 4, cy + 4, it.note or "no value", 11))
                continue
            if it.lo is not None and it.hi is not None:
                l, r = _scale(it.lo, a, b, x0, x1), _scale(it.hi, a, b, x0, x1)
                parts.append(f'<path d="M{num(l)},{num(cy)} H{num(r)} M{num(l)},{num(cy - 4)} v8 M{num(r)},{num(cy - 4)} v8" stroke="{color}" stroke-width="1.5"/>')
            parts.append(marker(shape, _scale(it.value, a, b, x0, x1), cy, color, it.hollow, 4.5))
            if it.note:
                parts.append(_text(x1 - 2, cy + 4, it.note, 10, "end"))
        y += h
    parts.append(f'<path d="M{x0},{base} H{x1}" stroke="{INK}" stroke-width="1"/>')
    parts.append(_text((x0 + x1) / 2, base + 32, xlabel, 11, "middle"))
    return _close(prov, parts, height)


def step_curve(series: Sequence[Tuple[str, int, Sequence[Tuple[float, float]]]], prov: Provenance, title: str, uid: str,
               xlabel: str, xmax: float) -> str:
    """Cumulative curves (x metres, y fraction 0..1); one line per strategy, distinct dash and end marker per index."""
    require(prov)
    height = 340
    x0, x1, y0, y1 = 56, W - RIGHT, 40, 270
    parts = _open(prov, title, height)
    parts += _legend([(i, l) for l, i, _ in series], 22)
    xmax = xmax if xmax > 0 else 1.0
    for t in (0.0, 0.25, 0.5, 0.75, 1.0):
        py = _scale(t, 0, 1, y1, y0)
        parts.append(f'<path d="M{x0},{num(py)} H{x1}" stroke="{GRID}" stroke-width="0.8"/>')
        parts.append(_text(x0 - 6, py + 4, tick_label(t), 11, "end"))
    for t in nice_ticks(0, xmax):
        px = _scale(t, 0, xmax, x0, x1)
        parts.append(f'<path d="M{num(px)},{y1} v4" stroke="{INK}"/>')
        parts.append(_text(px, y1 + 18, tick_label(t), 11, "middle"))
    dashes = ("", "6 3", "2 3", "8 3 2 3")
    for label, idx, pts in series:
        color, shape = style_of(idx)
        if not pts:
            continue
        d = []
        px_prev = py_prev = None
        for x, yv in pts:
            px, py = _scale(min(x, xmax), 0, xmax, x0, x1), _scale(yv, 0, 1, y1, y0)
            d.append(f"M{num(px)},{num(py)}" if px_prev is None else f"H{num(px)} V{num(py)}")
            px_prev, py_prev = px, py
        dash = f' stroke-dasharray="{dashes[idx % len(dashes)]}"' if dashes[idx % len(dashes)] else ""
        parts.append(f'<path d="{" ".join(d)}" fill="none" stroke="{color}" stroke-width="2"{dash}><title>{esc(label)}</title></path>')
        parts.append(marker(shape, px_prev, py_prev, color, False, 4))
    parts.append(f'<path d="M{x0},{y1} H{x1} M{x0},{y0} V{y1}" stroke="{INK}" stroke-width="1"/>')
    parts.append(_text((x0 + x1) / 2, y1 + 36, xlabel, 11, "middle"))
    parts.append(_text(14, (y0 + y1) / 2, "share of epochs", 11, "middle"))
    return _close(prov, parts, height)


def reliability(series: Sequence[Tuple[str, int, Sequence[Tuple[float, float, int]]]], prov: Provenance, title: str, uid: str,
                min_n: int = 30) -> str:
    """Mean reported probability (x) against observed correctness (y) per bin; hollow markers for bins with n below `min_n`."""
    require(prov)
    height = 380
    x0, x1, y0, y1 = 56, 56 + 300, 40, 310
    parts = _open(prov, title, height)
    parts += _legend([(i, l) for l, i, _ in series], 22)
    for t in (0.0, 0.25, 0.5, 0.75, 1.0):
        px, py = _scale(t, 0, 1, x0, x1), _scale(t, 0, 1, y1, y0)
        parts.append(f'<path d="M{num(px)},{y0} V{y1} M{x0},{num(py)} H{x1}" stroke="{GRID}" stroke-width="0.8"/>')
        parts.append(_text(px, y1 + 16, tick_label(t), 11, "middle"))
        parts.append(_text(x0 - 6, py + 4, tick_label(t), 11, "end"))
    parts.append(f'<path d="M{x0},{y1} L{x1},{y0}" stroke="{INK}" stroke-width="1" stroke-dasharray="4 4"><title>ideal calibration</title></path>')
    for label, idx, bins in series:
        color, shape = style_of(idx)
        for p, obs, n in bins:
            parts.append(marker(shape, _scale(p, 0, 1, x0, x1), _scale(obs, 0, 1, y1, y0), color, n < min_n, 4.5))
    parts.append(_text((x0 + x1) / 2, y1 + 34, "mean reported probability", 11, "middle"))
    parts.append(_text(x1 + 14, (y0 + y1) / 2, "observed share correct", 11))
    parts.append(_text(x1 + 14, (y0 + y1) / 2 + 16, f"hollow: fewer than {min_n} epochs", 11))
    return _close(prov, parts, height)
