"""Observation chain of the iOS receiver (design D4), emulated.

1. `aggregate`: per beacon and 1 s window, the mean RSSI of the window's packets, rounded to an integer; a window
   without packets yields no line (like CoreLocation ranging).
2. `accuracy`: metres from the aggregated RSSI r and the beacon's declared measured power m, `ratio = r / m`;
   `ratio^acc_near_exp` for ratio < 1, else `acc_a * ratio^acc_b + acc_c`. This is the widely used community
   approximation, NOT Apple's documented algorithm (class assumption, parameters `acc_*`).
3. `proximity`: immediate / near / far from `accuracy` (parameters `prox_*`, class assumption).
4. Receiver mode `rssi_packets`: one `source: rssi` line per received packet, no accuracy.

Everything here is simulated; nothing is a measurement.
"""
from __future__ import annotations

import math
from typing import Dict, Iterable, List, Sequence, Tuple

import numpy as np

from .params import ObservationParams

RECEIVER_MODES = ("ranging", "rssi_packets")


def round_half_up(x: float) -> int:
    return int(math.floor(x + 0.5))


def aggregate(packets: Iterable[Tuple[float, str, float]], t0: float, period_s: float = 1.0
              ) -> List[Tuple[float, str, int, int]]:
    """[(window end time, beacon, integer rssi, packet count)] sorted by (time, beacon). No line for empty windows."""
    buckets: Dict[Tuple[int, str], List[float]] = {}
    for t, name, rssi in packets:
        buckets.setdefault((int(math.floor((t - t0) / period_s)), name), []).append(rssi)
    out = [(t0 + (k + 1) * period_s, name, min(-1, round_half_up(float(np.mean(v)))), len(v))
           for (k, name), v in buckets.items()]
    out.sort(key=lambda s: (s[0], s[1]))
    return out


def accuracy(rssi: float, measured_power: float, obs: ObservationParams) -> float:
    """Emulated CLBeacon.accuracy in metres; always finite and > 0."""
    if not (measured_power < 0 and rssi < 0):
        raise ValueError("rssi and measured power must be negative dBm values")
    ratio = rssi / measured_power
    acc = ratio ** obs.acc_near_exp if ratio < 1.0 else obs.acc_a * ratio ** obs.acc_b + obs.acc_c
    return float(max(obs.acc_floor, min(acc, 1e6)))


def proximity(acc: float, obs: ObservationParams) -> str:
    if acc < obs.prox_immediate_m:
        return "immediate"
    return "near" if acc < obs.prox_near_m else "far"


def measurement_lines(packets: Sequence[Tuple[float, str, float]], t0: float, mode: str,
                      measured_power: Dict[str, float], obs: ObservationParams, epoch: float) -> List[dict]:
    """Recording `measurement` lines (t in epoch seconds). `measured_power` is what the beacon DECLARES."""
    if mode not in RECEIVER_MODES:
        raise ValueError(f"unknown receiver mode {mode!r}")
    lines: List[dict] = []
    if mode == "rssi_packets":
        for t, name, rssi in packets:
            lines.append({"type": "measurement", "t": epoch + t, "source": "rssi", "beacon": name,
                          "rssi": min(-1, round_half_up(rssi))})
        return lines
    for t, name, rssi, _n in aggregate(packets, t0, obs.ranging_period_s):
        acc = accuracy(rssi, measured_power[name], obs)
        lines.append({"type": "measurement", "t": epoch + t, "source": "ranging", "beacon": name, "rssi": rssi,
                      "accuracy": acc, "proximity": proximity(acc, obs)})
    return lines
