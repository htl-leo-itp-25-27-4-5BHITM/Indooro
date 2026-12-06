"""Shared helpers for the motion tests: hand-built walks (no layout needed) and spec construction."""
from __future__ import annotations

import numpy as np

from indooro_sim import motion as M
from indooro_sim import params as P
from indooro_sim.walker import Walk


def line_walk(length_m: float = 100.0, speed: float = 1.0, direction=(1.0, 0.0)) -> Walk:
    d = np.array(direction, dtype=float)
    return Walk(np.array([0.0, length_m / speed]), np.array([[10.0, 10.0], 10.0 + d * length_m]))


def standing_walk(duration: float = 120.0) -> Walk:
    return Walk(np.array([0.0, duration]), np.array([[10.0, 10.0], [10.0, 10.0]]))


def spec(profile: str = "nominal", unchecked=None, **kw) -> M.MotionSpec:
    """MotionSpec from a named profile plus range-checked overrides; `unchecked` bypasses the range (edge tests)."""
    from indooro_sim import scenario as sc
    flags = {k: kw.pop(k) for k in ("cart", "zones", "reset_times_s", "facing_bearing_deg") if k in kw}
    params = P.build_motion({**sc.load_motion_profile(profile), **kw})
    if unchecked:
        params = params.with_(**unchecked)
    return M.MotionSpec(profile, params, **flags)
