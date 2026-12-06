"""Number and cell formatting rules of the report tables (fixed decimals, "no clear difference", "insufficient data")."""
from __future__ import annotations

from typing import Optional, Sequence

from .provenance import Provenance, table

MIN_ZONE_EPOCHS = 30
NO_CLEAR = "no clear difference"
CLEAR = "interval excludes zero"


def share(x: Optional[float]) -> str:
    return "n/a" if x is None else f"{x:.4f}"


def metres(x: Optional[float]) -> str:
    return "n/a" if x is None else f"{x:.2f}"


def stat_text(s: Optional[dict], fmt=share) -> str:
    """`value [lo, hi] (n=seeds)`, `n/a` when the statistic is missing."""
    if not s or s.get("value") is None:
        return "n/a"
    lo, hi = s.get("ci95", (None, None))
    return f"{fmt(s['value'])} [{fmt(lo)}, {fmt(hi)}] (n={s.get('n', 0)})"


def interval_contains_zero(s: Optional[dict]) -> bool:
    if not s or s.get("value") is None:
        return True
    lo, hi = s["ci95"]
    return lo is None or hi is None or lo <= 0.0 <= hi


def difference_rule(s: Optional[dict]) -> str:
    return NO_CLEAR if interval_contains_zero(s) else CLEAR


def insufficient(n: int) -> str:
    return f"insufficient data (n={n})"


def data_table(caption: str, header: Sequence[str], rows: Sequence[Sequence[object]], prov: Provenance, table_id: str = "") -> str:
    return table(caption, header, rows, prov, table_id)
