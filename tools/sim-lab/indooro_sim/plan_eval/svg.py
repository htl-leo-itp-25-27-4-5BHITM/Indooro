"""Deterministic SVG helper: fixed number formats, no timestamps, no absolute paths (design D5)."""
from __future__ import annotations

from typing import Dict, Iterable, List, Optional, Sequence, Tuple

SCALE = 10


def escape(text: str) -> str:
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
HEADER = 44
FOOTER = 34


def _hex(r: float, g: float, b: float) -> str:
    return "#%02x%02x%02x" % (int(round(r)), int(round(g)), int(round(b)))


def ramp(share: float) -> str:
    """0 -> light yellow, 1 -> dark red (wrong-aisle share and similar)."""
    s = min(1.0, max(0.0, share))
    return _hex(255 - 85 * s, 245 - 215 * s, 200 - 170 * s)


def green_ramp(share: float) -> str:
    """0 -> light red, 1 -> green (coverage sums relative to the required count)."""
    s = min(1.0, max(0.0, share))
    return _hex(235 - 175 * s, 120 + 90 * s, 100 - 20 * s)


GREY = "#c8c8c8"
SHELF = "#6b6b6b"
FREE = "#f4f4f4"


def render(cols: int, rows: int, blocked: Sequence[Sequence[bool]], fills: Dict[Tuple[int, int], str],
           beacons: Iterable[Tuple[int, float, float]], title: str, footer: str, legend: Optional[str] = None) -> str:
    """`blocked[y][x]` True for non-walkable cells. `fills` colours walkable cells (others stay `FREE`)."""
    w, h = cols * SCALE, rows * SCALE + HEADER + FOOTER
    out: List[str] = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" font-family="sans-serif">',
                      f'<rect x="0" y="0" width="{w}" height="{h}" fill="#ffffff"/>',
                      f'<text x="4" y="16" font-size="12" font-weight="bold">{escape(title)}</text>']
    if legend:
        out.append(f'<text x="4" y="32" font-size="10">{escape(legend)}</text>')
    top = HEADER
    out.append(f'<rect x="0" y="{top}" width="{cols * SCALE}" height="{rows * SCALE}" fill="{FREE}"/>')
    for (x, y), colour in sorted(fills.items(), key=lambda kv: (kv[0][1], kv[0][0])):
        out.append(f'<rect x="{x * SCALE}" y="{top + y * SCALE}" width="{SCALE}" height="{SCALE}" fill="{colour}"/>')
    for y in range(rows):
        x = 0
        while x < cols:
            if blocked[y][x]:
                x0 = x
                while x < cols and blocked[y][x]:
                    x += 1
                out.append(f'<rect x="{x0 * SCALE}" y="{top + y * SCALE}" width="{(x - x0) * SCALE}" height="{SCALE}" fill="{SHELF}"/>')
            else:
                x += 1
    for minor, bx, by in beacons:
        cx, cy = bx * SCALE, top + by * SCALE
        out.append(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="3.5" fill="#1f4e9c" stroke="#ffffff" stroke-width="0.8"/>')
        out.append(f'<text x="{cx + 4:.1f}" y="{cy - 4:.1f}" font-size="7" fill="#102a54">{minor}</text>')
    out.append(f'<text x="4" y="{top + rows * SCALE + 14}" font-size="10">{escape(footer)}</text>')
    out.append("</svg>")
    return "\n".join(out) + "\n"
