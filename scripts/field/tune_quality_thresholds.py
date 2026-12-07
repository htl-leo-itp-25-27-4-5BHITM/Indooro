#!/usr/bin/env python3
"""Reliability table for the navigation quality thresholds (use-aisle-confidence-in-navigation, D8 step 2).

Reads the quality CSV of the replay (`NavigationReplay.qualityCSV`, header
`t,confidence,spread_m,state,true_aisle,est_aisle`, empty field = no value) and prints, per confidence bin of
0.1 and per spread bin of 1 m, the number of ticks, their share, and the empirical correct-aisle rate
(estimated aisle equals true aisle among the ticks that have both). Only the standard library; the output is
deterministic: the same input gives the same bytes.

It chooses nothing. The target reliability `P_target` and the acceptable degraded share are team decisions
(design D8, AD-1); the table is the evidence for them. Replay output of simulated recordings is `simulated`.

Usage (repo root):
    python3 -I scripts/field/tune_quality_thresholds.py replay-quality.csv [--state tracking]

Exit: 0 ok, 2 unreadable or malformed input.
"""

from __future__ import annotations

import argparse
import csv
import math
import sys
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

HEADER = ["t", "confidence", "spread_m", "state", "true_aisle", "est_aisle"]
STATES = ("tracking", "degraded", "unknown")


class InputError(Exception):
    pass


Tick = Tuple[Optional[float], Optional[float], str, Optional[int], Optional[int]]


def _float(text: str, field: str, line: int) -> Optional[float]:
    if text == "":
        return None
    try:
        value = float(text)
    except ValueError:
        raise InputError(f"line {line}: {field} is not a number: {text!r}")
    if not math.isfinite(value):
        raise InputError(f"line {line}: {field} is not finite: {text!r}")
    return value


def _int(text: str, field: str, line: int) -> Optional[int]:
    if text == "":
        return None
    try:
        return int(text)
    except ValueError:
        raise InputError(f"line {line}: {field} is not an integer: {text!r}")


def read_ticks(path: Path) -> List[Tick]:
    """(confidence, spread, state, true aisle, estimated aisle) per tick."""
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as error:
        raise InputError(f"cannot read {path}: {error}")
    reader = csv.reader(text.splitlines())
    rows = list(reader)
    if not rows or rows[0] != HEADER:
        raise InputError(f"header must be {','.join(HEADER)}")
    ticks: List[Tick] = []
    for number, row in enumerate(rows[1:], start=2):
        if len(row) != len(HEADER):
            raise InputError(f"line {number}: expected {len(HEADER)} fields, got {len(row)}")
        state = row[3]
        if state not in STATES:
            raise InputError(f"line {number}: unknown state {state!r}")
        ticks.append((
            _float(row[1], "confidence", number),
            _float(row[2], "spread_m", number),
            state,
            _int(row[4], "true_aisle", number),
            _int(row[5], "est_aisle", number),
        ))
    return ticks


def _bin_index(value: float, width: float) -> int:
    # A tiny epsilon keeps decimal values such as 0.3 (stored as 0.29999...) in their printed bin.
    return int(math.floor(value / width + 1e-9))


def _table(
    ticks: Sequence[Tick], pick: int, width: float, label: str, unit: str
) -> List[str]:
    bins: Dict[int, List[int]] = {}
    total = 0
    for tick in ticks:
        value = tick[pick]
        if value is None:
            continue
        total += 1
        slot = bins.setdefault(_bin_index(value, width), [0, 0, 0])
        slot[0] += 1
        if tick[3] is not None and tick[4] is not None:
            slot[1] += 1
            if tick[3] == tick[4]:
                slot[2] += 1
    lines = [f"| {label} | ticks | share | scored | correct | correct-aisle rate |", "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for index in sorted(bins):
        count, scored, correct = bins[index]
        low = index * width
        name = f"{low:.1f}-{low + width:.1f}{unit}" if width < 1 else f"{low:.0f}-{low + width:.0f}{unit}"
        rate = f"{correct / scored:.3f}" if scored else "-"
        lines.append(f"| {name} | {count} | {count / total:.3f} | {scored} | {correct} | {rate} |")
    if not bins:
        lines.append("| (no ticks) | 0 | - | 0 | 0 | - |")
    return lines


def build_report(ticks: Sequence[Tick], state: Optional[str] = None) -> str:
    selected = [tick for tick in ticks if state is None or tick[2] == state]
    shares = {name: sum(1 for tick in ticks if tick[2] == name) for name in STATES}
    out = [
        "# Reliability table (replay output, simulated unless the input is a real recording)",
        "",
        f"ticks: {len(ticks)}; in state tracking {shares['tracking']}, degraded {shares['degraded']}, unknown {shares['unknown']}",
        f"filter: state = {state if state else 'all'}; selected ticks: {len(selected)}",
        "",
        "## By confidence (bins of 0.1)",
        "",
        *_table(selected, 0, 0.1, "confidence", ""),
        "",
        "## By spread (bins of 1 m)",
        "",
        *_table(selected, 1, 1.0, "spread", " m"),
        "",
    ]
    return "\n".join(out)


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("csv", type=Path)
    parser.add_argument("--state", choices=STATES, default=None)
    args = parser.parse_args(argv)
    try:
        ticks = read_ticks(args.csv)
    except InputError as error:
        print(f"error: {error}", file=sys.stderr)
        return 2
    sys.stdout.write(build_report(ticks, args.state))
    return 0


if __name__ == "__main__":
    sys.exit(main())
