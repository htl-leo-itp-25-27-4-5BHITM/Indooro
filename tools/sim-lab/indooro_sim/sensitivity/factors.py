"""Factor registry (design D2). A factor is a function from a level to scenario overrides.

This module is the only place that knows simulator parameter names: a rename in the parameter registry is fixed here
and `registry_problems` makes the test suite fail loudly until it is.
"""
from __future__ import annotations

import copy
from dataclasses import dataclass
from typing import Callable, Dict, Iterable, List, Optional, Tuple

from .. import params as P


@dataclass(frozen=True)
class Factor:
    id: str
    unit: str
    kind: str                                  # world | plan | declared (declared: also changes `declared`)
    valid_range: Tuple[float, float]           # hard limits that keep the model meaningful
    registry_ref: Optional[str]                # key of the simulator parameter registry (None: design choice)
    description: str
    assumption_note: str
    variants: Tuple[str, ...] = ()
    default_variant: Optional[str] = None
    _apply: Optional[Callable[[dict, float, Optional[str]], None]] = None

    def apply(self, scenario: dict, level: float, variant: Optional[str] = None) -> dict:
        """A copy of `scenario` with the level applied. The input (a catalogue scenario) is never modified."""
        out = copy.deepcopy(scenario)
        self._apply(out, float(level), variant or self.default_variant)
        return out

    def evidence_class(self) -> str:
        """Source class of the varied parameter, read from the registry at run time (never retyped here)."""
        return P.PARAMS[self.registry_ref].source_class if self.registry_ref else "design choice"

    def base_value(self, world: dict) -> Optional[float]:
        """The value of the varied world parameter in `world` (registry default when unset); None for plan factors."""
        if self.kind == "plan" or not self.registry_ref:
            return None
        return float(world.get(self.registry_ref, P.default(self.registry_ref)))

    def effective_value(self, world: dict, level: float) -> Optional[Tuple[str, float]]:
        """(simulator parameter name, effective value) of a level; used for the estimator-default note."""
        if self.id == "txPowerShiftDb":
            return ("p1m_dbm", self.base_value(world) + float(level))
        if self.kind == "world" and self.registry_ref:
            return (self.registry_ref, float(level))
        return None


def _world_setter(key: str) -> Callable[[dict, float, Optional[str]], None]:
    def apply(s: dict, level: float, _variant: Optional[str]) -> None:
        s.setdefault("world", {})[key] = level
    return apply


def _spacing(s: dict, level: float, _variant: Optional[str]) -> None:
    s["beacons"] = {"plan": "grid", "spacingM": level}


def _tx_power(s: dict, level: float, variant: Optional[str]) -> None:
    world = s.setdefault("world", {})
    world["p1m_dbm"] = float(world.get("p1m_dbm", P.default("p1m_dbm"))) + level
    if variant == "stale":
        declared = s.setdefault("declared", {})
        declared.setdefault("measuredPowerDeltaDb", {})["*"] = -level + 0.0


FACTORS: Dict[str, Factor] = {f.id: f for f in (
    Factor("beaconSpacingM", "m", "plan", (3.0, 20.0), None,
           "beacon density: spacing of the grid beacon plan (also reported as beacons per 100 m2 of walkable area)",
           "A synthetic grid plan (plan_beacons_grid), not a deployment plan; ids are index based, so beacons of two "
           "spacings do not share random streams (no common random numbers).", _apply=_spacing),
    Factor("txPowerShiftDb", "dB", "declared", (-20.0, 10.0), "p1m_dbm",
           "transmit power: shift of the world value p1m_dbm",
           "Assumption: 1 dB of RSSI at 1 m per dB of transmit power (datasheet curve in research/beacon-signal/PARAMETERS.md); "
           "a real beacon can differ. Variant `follows`: the declared measured power follows the shift (calibrated "
           "beacons); variant `stale`: it stays at the base value (mis-declared).",
           variants=("follows", "stale"), default_variant="follows", _apply=_tx_power),
    Factor("advIntervalS", "s", "world", (0.1, 2.0), "adv_interval_s", "advertising interval: world value adv_interval_s",
           "The simulator has only loss_base for packet loss: the interval acts through averaging and freshness, collisions "
           "are not modelled.", _apply=_world_setter("adv_interval_s")),
    Factor("sigmaShadowDb", "dB", "world", (0.0, 12.0), "sigma_shadow_db",
           "slow shadowing std (correlated in space): world value sigma_shadow_db", "Slow part of the channel noise.",
           _apply=_world_setter("sigma_shadow_db")),
    Factor("sigmaFastDb", "dB", "world", (0.0, 8.0), "sigma_fast_db",
           "per-packet fading std (independent per packet): world value sigma_fast_db", "Fast part of the channel noise.",
           _apply=_world_setter("sigma_fast_db")),
)}


def known_ids() -> List[str]:
    return sorted(FACTORS)


def registry_problems(registry_keys: Iterable[str]) -> List[str]:
    """One message per factor whose `registry_ref` is missing in the simulator parameter registry."""
    keys = set(registry_keys)
    return [f"factor {f.id}: parameter {f.registry_ref!r} is missing in the simulator parameter registry"
            for f in FACTORS.values() if f.registry_ref and f.registry_ref not in keys]
