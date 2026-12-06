"""Parameter registry: every model parameter has a value, unit, plausible range, source class and references.

Source classes (exactly these three): `literature` (a number from a publication or datasheet), `external_data`
(computed by us from a public dataset, never measured by the Indooro team), `assumption` (no evidence; replace by
own measurements). Reference ids: `lit:[n]` is the numbered reference of docs/engineering/research/ble-signal-literature.md,
`ds:<id>` a dataset of docs/engineering/research/ble-datasets.md, `none found` marks an assumption.
Classification follows docs/engineering/research/beacon-signal/PARAMETERS.md; defaults were re-checked against
ble-signal-literature.md sections 1 and 3 (see docs/MODEL.md changelog).

`SignalParams` and `ObservationParams` are built from this registry only (`build`).
"""
from __future__ import annotations

from dataclasses import dataclass, fields, replace
from typing import Any, Dict, Optional, Sequence, Tuple

SOURCE_CLASSES = ("literature", "external_data", "assumption")


@dataclass(frozen=True)
class ParamSpec:
    name: str
    value: Any
    unit: str
    low: Any                      # plausible range (world sets `optimistic`/`pessimistic` use the ends)
    high: Any
    source_class: str
    refs: Tuple[str, ...]
    note: str = ""
    cited: Tuple[Tuple[float, float], ...] = ()   # ranges cited in the literature note (literature class only)
    bad_end: Optional[str] = None                 # "low" or "high": the end that makes positioning harder
    sprint: str = "fixed"         # use in experiments/sprint_beacon_signal.py: swept | fixed
    uji: str = "not used"         # use in experiments/uji_library.py: fitted | not used


def _p(*a, **k) -> ParamSpec:
    return ParamSpec(*a, **k)


PARAMS: Dict[str, ParamSpec] = {s.name: s for s in [
    _p("p1m_dbm", -66.0, "dBm", -72.0, -60.0, "literature", ("lit:[1]",),
       "iBKS105 datasheet: TX -12 dBm gives -66 to -68 dBm at 1 m, 0 dBm gives -56 to -59 dBm; installed TX power unknown. "
       "Default moved from -65 to the edge of the cited -12 dBm range.",
       cited=((-68.0, -66.0), (-59.0, -56.0)), bad_end="low", uji="fitted"),
    _p("path_loss_n", 2.3, "1", 2.0, 2.6, "literature", ("lit:[1]", "lit:[2]", "lit:[3]"),
       "Open aisles 2.0 to 2.4, corridor 2.2 to 2.6.", cited=((2.0, 2.4), (2.2, 2.6)), bad_end="high",
       sprint="swept", uji="fitted"),
    _p("d0_m", 0.3, "m", 0.1, 0.5, "assumption", ("none found",), "Near-field clamp, avoids the singularity at d = 0."),
    _p("sigma_shadow_db", 5.0, "dB", 3.0, 7.0, "external_data", ("ds:uji-ble-db", "lit:[3]"),
       "Slow part of the UJI library total residual 6.1 to 6.5 dB: sqrt(5.0^2 + 3.5^2) = 6.1. The split slow/fast is an assumption.",
       bad_end="high", sprint="swept", uji="fitted"),
    _p("d_corr_m", 3.0, "m", 1.0, 5.0, "assumption", ("none found",),
       "Gudmundson decorrelation distance; typical indoor values 1 to 5 m, no BLE supermarket value found.", bad_end="low"),
    _p("sigma_fast_db", 3.5, "dB", 2.0, 5.0, "literature", ("lit:[6]", "ds:uji-ble-db"),
       "Composite channel std 3 to 6 dB (lit:[6]); UJI static std median 3.8 dB.", cited=((3.0, 6.0),), bad_end="high"),
    _p("obstacle_model", "per_metre", "enum", "none", "count", "assumption", ("none found",),
       "per_metre (loss per metre inside shelving), count (loss per crossed element), none."),
    _p("shelf_loss_db_per_m", 2.0, "dB/m", 0.0, 4.0, "assumption", ("none found",),
       "No measurement for filled supermarket shelves found; UJI library stacks give about 1 dB per shelf (CI 0.9 to 1.4).",
       bad_end="high", sprint="swept", uji="fitted"),
    _p("shelf_loss_db", 6.0, "dB", 3.0, 9.0, "assumption", ("none found",), "Obstacle model `count`: loss per crossed element."),
    _p("max_shelf_loss_db", 24.0, "dB", 12.0, 36.0, "assumption", ("none found",),
       "Cap: diffraction over and around shelves limits the loss."),
    _p("shelf_loss_var_db", 1.5, "dB", 0.0, 3.0, "assumption", ("none found",),
       "Std of a constant extra loss per crossed element (stock differs)."),
    _p("body_loss_db", 10.0, "dB", 5.0, 15.0, "literature", ("lit:[9]", "lit:[3]"),
       "Body in the path 10 to 20 dB; low end used (only a back-loss function, no carrying position).",
       cited=((10.0, 20.0),), bad_end="high"),
    _p("device_offset_db", 0.0, "dB", -6.5, 6.5, "assumption", ("none found",),
       "Android spread 13 dB (lit:[4]); no iPhone value found.", sprint="swept", uji="fitted"),
    _p("beacon_offset_sigma_db", 1.5, "dB", 0.0, 3.0, "assumption", ("none found",),
       "Same-model units differ by up to 5 dB median (lit:[3]); the std is an assumption.", bad_end="high"),
    _p("adv_interval_s", 0.5, "s", 0.1, 0.9, "assumption", ("none found",),
       "Project start value 500 ms, dry-run not confirmed; installed hardware unknown.", bad_end="high", sprint="swept"),
    _p("loss_base", 0.1, "1", 0.0, 0.2, "assumption", ("none found",),
       "Literature values (lit:[12]) come from other hardware and reach 0.6 (scan range 0 to 0.6 as a stress parameter).", bad_end="high", sprint="swept"),
    _p("sensitivity_dbm", -95.0, "dBm", -99.0, -91.0, "assumption", ("none found",),
       "Datasheet shows reception to -99 dBm; phone sensitivity unknown.", bad_end="high"),
    _p("ranging_period_s", 1.0, "s", 1.0, 1.0, "literature", ("lit:[17]",),
       "Apple sample code comment (AirLocate), not guaranteed.", cited=((1.0, 1.0),)),
    _p("sigma_people_db", 0.0, "dB", 0.0, 6.0, "assumption", ("none found",),
       "AR(1) temporal term std; off by default (scenario crowd-body).", bad_end="high"),
    _p("tau_people_s", 10.0, "s", 5.0, 30.0, "assumption", ("none found",), "AR(1) time constant, 5 to 30 s is an assumption."),
    _p("acc_a", 0.89976, "1", 0.72, 1.08, "assumption", ("none found",),
       "Community approximation of CoreLocation accuracy (ratio >= 1): a * ratio^b + c. Not Apple's documented algorithm."),
    _p("acc_b", 7.7095, "1", 6.2, 9.3, "assumption", ("none found",), "Exponent of the community accuracy formula."),
    _p("acc_c", 0.111, "m", 0.09, 0.13, "assumption", ("none found",), "Offset of the community accuracy formula."),
    _p("acc_near_exp", 10.0, "1", 8.0, 12.0, "assumption", ("none found",), "Exponent for ratio < 1: accuracy = ratio^acc_near_exp."),
    _p("acc_floor", 0.01, "m", 0.001, 0.1, "assumption", ("none found",),
       "Smallest accuracy written, so that the pipeline accepts the line (accuracy > 0)."),
    _p("prox_immediate_m", 0.5, "m", 0.3, 0.7, "assumption", ("none found",), "proximity immediate if accuracy < this."),
    _p("prox_near_m", 3.0, "m", 2.0, 4.0, "assumption", ("none found",), "proximity near if accuracy < this, else far."),
]}

SIGNAL_FIELDS = ("p1m_dbm", "path_loss_n", "d0_m", "sigma_shadow_db", "d_corr_m", "sigma_fast_db", "obstacle_model",
                 "shelf_loss_db_per_m", "shelf_loss_db", "max_shelf_loss_db", "shelf_loss_var_db", "body_loss_db",
                 "device_offset_db", "beacon_offset_sigma_db", "adv_interval_s", "loss_base", "sensitivity_dbm",
                 "sigma_people_db", "tau_people_s")
OBSERVATION_FIELDS = ("ranging_period_s", "acc_a", "acc_b", "acc_c", "acc_near_exp", "acc_floor", "prox_immediate_m",
                      "prox_near_m")


def default(name: str):
    return PARAMS[name].value


@dataclass(frozen=True)
class SignalParams:
    p1m_dbm: float = default("p1m_dbm")
    path_loss_n: float = default("path_loss_n")
    d0_m: float = default("d0_m")
    sigma_shadow_db: float = default("sigma_shadow_db")
    d_corr_m: float = default("d_corr_m")
    sigma_fast_db: float = default("sigma_fast_db")
    obstacle_model: str = default("obstacle_model")
    shelf_loss_db_per_m: float = default("shelf_loss_db_per_m")
    shelf_loss_db: float = default("shelf_loss_db")
    max_shelf_loss_db: float = default("max_shelf_loss_db")
    shelf_loss_var_db: float = default("shelf_loss_var_db")
    body_loss_db: float = default("body_loss_db")
    device_offset_db: float = default("device_offset_db")
    beacon_offset_sigma_db: float = default("beacon_offset_sigma_db")
    adv_interval_s: float = default("adv_interval_s")
    loss_base: float = default("loss_base")
    sensitivity_dbm: float = default("sensitivity_dbm")
    sigma_people_db: float = default("sigma_people_db")
    tau_people_s: float = default("tau_people_s")

    def with_(self, **kw) -> "SignalParams":
        return replace(self, **kw)


@dataclass(frozen=True)
class ObservationParams:
    ranging_period_s: float = default("ranging_period_s")
    acc_a: float = default("acc_a")
    acc_b: float = default("acc_b")
    acc_c: float = default("acc_c")
    acc_near_exp: float = default("acc_near_exp")
    acc_floor: float = default("acc_floor")
    prox_immediate_m: float = default("prox_immediate_m")
    prox_near_m: float = default("prox_near_m")

    def with_(self, **kw) -> "ObservationParams":
        return replace(self, **kw)


def check_registry() -> list[str]:
    """Self-check. Returns problems (empty = ok): class, refs, range, literature default inside a cited range."""
    problems = []
    for s in PARAMS.values():
        if s.source_class not in SOURCE_CLASSES:
            problems.append(f"{s.name}: source class {s.source_class!r} not in {SOURCE_CLASSES}")
        if not s.refs or not all(isinstance(r, str) and r for r in s.refs):
            problems.append(f"{s.name}: no reference")
        if s.source_class == "assumption" and s.refs != ("none found",):
            problems.append(f"{s.name}: an assumption must have the single reference 'none found'")
        if s.source_class != "assumption" and "none found" in s.refs:
            problems.append(f"{s.name}: class {s.source_class} cannot cite 'none found'")
        if not isinstance(s.value, str) and not (s.low <= s.value <= s.high):
            problems.append(f"{s.name}: default {s.value} outside the plausible range [{s.low}, {s.high}]")
        if s.source_class == "literature":
            if not s.cited or not any(lo <= s.value <= hi for lo, hi in s.cited):
                problems.append(f"{s.name}: literature default {s.value} lies outside every cited range {list(s.cited)}")
    grouped = set(SIGNAL_FIELDS) | set(OBSERVATION_FIELDS)
    if grouped != set(PARAMS):
        problems.append(f"registry and parameter dataclasses differ: {sorted(grouped ^ set(PARAMS))}")
    return problems


def build(cls, overrides: Optional[dict] = None):
    """Build SignalParams or ObservationParams from the registry; unknown or foreign keys are an error."""
    allowed = {f.name for f in fields(cls)}
    overrides = dict(overrides or {})
    unknown = sorted(set(overrides) - allowed)
    if unknown:
        raise KeyError(f"unknown parameter(s) for {cls.__name__}: {unknown}")
    return cls(**overrides)


def registry_json() -> list[dict]:
    out = []
    for s in PARAMS.values():
        out.append({"name": s.name, "value": s.value, "unit": s.unit, "low": s.low, "high": s.high,
                    "sourceClass": s.source_class, "refs": list(s.refs), "note": s.note,
                    "sprintExperiment": s.sprint, "ujiExperiment": s.uji})
    return out


def markdown_table() -> str:
    """Parameter table of docs/MODEL.md (generated; tests/test_model_doc.py detects drift)."""
    lines = ["| Parameter | Default | Unit | Range | Class | Refs | Sprint experiment | UJI experiment | Note |",
             "|---|---|---|---|---|---|---|---|---|"]
    for s in PARAMS.values():
        rng = f"{s.low} .. {s.high}"
        lines.append(f"| `{s.name}` | {s.value} | {s.unit} | {rng} | {s.source_class} | {', '.join(s.refs)} | "
                     f"{s.sprint} | {s.uji} | {s.note.replace('|', '/')} |")
    return "\n".join(lines) + "\n"
