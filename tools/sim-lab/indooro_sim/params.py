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
    group: str = "signal"         # signal | motion (EP-27) | crowd (EP-59)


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


def _m(name, value, unit, low, high, note, bad_end=None) -> ParamSpec:
    """Motion parameter (EP-27 add-motion-simulation-for-pdr): always `assumption`, no sprint or UJI use."""
    return ParamSpec(name, value, unit, low, high, "assumption", ("none found",), note, bad_end=bad_end,
                     sprint="not used", uji="not used", group="motion")


MOTION_PARAMS: Dict[str, ParamSpec] = {s.name: s for s in [
    _m("step_length_m", 0.72, "m", 0.55, 0.85,
       "Mean true step length of a person. Differs from the app's stepLengthMeters 0.7 on purpose (no shared constants)."),
    _m("step_length_person_sd", 0.06, "relative", 0.0, 0.15, "Std of the per-run step length factor (people differ).", "high"),
    _m("step_length_within_sd", 0.05, "relative", 0.0, 0.15, "Std of the per-step length factor within a run.", "high"),
    _m("p_miss", 0.03, "prob", 0.0, 0.15, "Probability that the pedometer does not count a true step.", "high"),
    _m("cart_p_miss", 0.20, "prob", 0.05, 0.50, "p_miss when the scenario flag motion.cart is true (arm rests on a shopping cart).", "high"),
    _m("false_step_rate_hz", 0.0, "1/s", 0.0, 0.1, "Poisson rate of counted steps while standing (hand movement); off by default.", "high"),
    _m("step_latency_s", 0.8, "s", 0.2, 2.0, "Delay between a true step and the pedometer update that shows it; not documented by Apple.", "high"),
    _m("step_latency_sd", 0.2, "s", 0.0, 0.5, "Jitter of the step latency.", "high"),
    _m("step_report_period_s", 1.0, "s", 0.5, 3.0, "Pedometer updates are batched on this period (per-run phase).", "high"),
    _m("distance_bias", 0.0, "relative", -0.2, 0.2, "Relative error of the pedometer distance; positive = too long.", "high"),
    _m("heading_rate_hz", 5.0, "Hz", 1.0, 10.0, "Compass update rate.", "low"),
    _m("heading_lag_s", 0.5, "s", 0.1, 2.0, "Time constant of the circular first-order lag of the device heading.", "high"),
    _m("heading_bias_sd_deg", 8.0, "deg", 0.0, 25.0, "Std of the per-run compass bias (calibration, carrying).", "high"),
    _m("heading_drift_sd_deg", 4.0, "deg", 0.0, 10.0, "Std of the bounded Ornstein-Uhlenbeck heading drift.", "high"),
    _m("heading_drift_tau_s", 30.0, "s", 5.0, 120.0, "Time constant of the heading drift; longer means a more persistent error.", "high"),
    _m("heading_noise_sd_deg", 3.0, "deg", 0.5, 8.0, "Std of white heading noise per sample.", "high"),
    _m("heading_accuracy_base_deg", 10.0, "deg", 5.0, 25.0,
       "Reported accuracy outside disturbance zones; does not depend on the actual error (as for a real compass).", "high"),
    _m("heading_dropout_prob", 0.0, "prob", 0.0, 0.2, "Probability that a heading sample is not delivered.", "high"),
    _m("north_offset_deg", 0.0, "deg", 0.0, 360.0,
       "True bearing of the layout's up direction; 0 equals the app's implicit assumption (no north offset)."),
]}
_LIT = ("lit:[9]", "lit:[3]", "lit:[10]")
_LIT_NOTE = ("Source: ble-signal-literature.md sections 1.3 and 3a (row Koerper/Tasche: [9], [3], secondary snippets). Only the lower bound "
             "(more than 10 dB, hand versus trouser pocket, [9]) is a read value; the upper end 20 dB rests on secondary snippets and is "
             "not a default. [10] confirms qualitatively that body shadowing hits all three advertising channels, no dB figure.")


def _c(name, value, unit, low, high, note, bad_end=None) -> ParamSpec:
    """Crowd parameter (EP-59): `assumption` unless stated, no sprint or UJI use."""
    return ParamSpec(name, value, unit, low, high, "assumption", ("none found",), note, bad_end=bad_end,
                     sprint="not used", uji="not used", group="crowd")


CROWD_PARAMS: Dict[str, ParamSpec] = {s.name: s for s in [
    _c("crowd_density_per_100m2", 0.0, "1/100 m2", 0.0, 6.0,
       "Bystanders per 100 m2 of walkable area; 0 = off. No density value found in the research notes; profiles light 0.5, normal 1.5, "
       "busy 3.0 are placeholders, not claims about real stores.", "high"),
    ParamSpec("crowd_loss_db", 10.0, "dB", 10.0, 20.0, "literature", _LIT,
              "Loss of one body on the link. " + _LIT_NOTE + " Low end used, as for body_loss_db.",
              cited=((10.0, 20.0),), bad_end="high", sprint="not used", uji="not used", group="crowd"),
    _c("crowd_loss_cap_db", 20.0, "dB", 10.0, 30.0,
       "Cap of the sum over bodies; upper end of the single-body range used as a cap (assumption).", "high"),
    _c("crowd_body_radius_m", 0.25, "m", 0.15, 0.35, "Half of a shoulder width of about 0.5 m; not in the research notes.", "high"),
    _c("crowd_edge_m", 0.25, "m", 0.1, 0.5,
       "Width of the soft edge, order of the first Fresnel zone radius at 2.4 GHz (about 0.2 to 0.4 m for 2 to 10 m links); physics, not a fit."),
    _c("crowd_exclude_radius_m", 0.4, "m", 0.2, 0.8,
       "Agents closer to the receiver are ignored (the user's own body, L_body, covers that space); personal space, assumption."),
    _c("crowd_speed_mean_mps", 0.9, "m/s", 0.5, 1.4,
       "Mean walking speed of a bystander; shoppers are assumed slower than free-walking pedestrians. No source read."),
    _c("crowd_speed_sd_mps", 0.2, "m/s", 0.05, 0.4, "Std of the per-agent speed."),
    _c("crowd_speed_min_mps", 0.4, "m/s", 0.2, 0.8, "Lower clip of the drawn speed."),
    _c("crowd_speed_max_mps", 1.5, "m/s", 1.0, 2.0, "Upper clip of the drawn speed; no agent moves faster."),
    _c("crowd_pause_min_s", 3.0, "s", 0.0, 60.0, "Shortest pause at a stop (shelf); no data."),
    _c("crowd_pause_max_s", 20.0, "s", 0.0, 60.0, "Longest pause at a stop; no data."),
    _c("carry_mode", "hand", "enum", "hand", "pocket",
       "Phone carrying: hand (0 dB, default) or pocket (constant extra loss pocket_loss_db). A usage mode, not a device property."),
    ParamSpec("pocket_loss_db", 10.0, "dB", 10.0, 20.0, "literature", _LIT,
              "Extra loss with the phone in a trouser pocket, all beacons alike. " + _LIT_NOTE + " Only an offset: no antenna pattern change.",
              cited=((10.0, 20.0),), bad_end="high", sprint="not used", uji="not used", group="crowd"),
]}

# `PARAMS` keeps the BLE parameters (scenario `world` keys, EP-08 contract); `all_params()` adds the motion group.


def all_params() -> Dict[str, ParamSpec]:
    return {**PARAMS, **MOTION_PARAMS, **CROWD_PARAMS}

MOTION_FIELDS = tuple(MOTION_PARAMS)
CROWD_FIELDS = tuple(CROWD_PARAMS)

SIGNAL_FIELDS = ("p1m_dbm", "path_loss_n", "d0_m", "sigma_shadow_db", "d_corr_m", "sigma_fast_db", "obstacle_model",
                 "shelf_loss_db_per_m", "shelf_loss_db", "max_shelf_loss_db", "shelf_loss_var_db", "body_loss_db",
                 "device_offset_db", "beacon_offset_sigma_db", "adv_interval_s", "loss_base", "sensitivity_dbm",
                 "sigma_people_db", "tau_people_s")
OBSERVATION_FIELDS = ("ranging_period_s", "acc_a", "acc_b", "acc_c", "acc_near_exp", "acc_floor", "prox_immediate_m",
                      "prox_near_m")


def default(name: str):
    return all_params()[name].value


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


@dataclass(frozen=True)
class MotionParams:
    step_length_m: float = default("step_length_m")
    step_length_person_sd: float = default("step_length_person_sd")
    step_length_within_sd: float = default("step_length_within_sd")
    p_miss: float = default("p_miss")
    cart_p_miss: float = default("cart_p_miss")
    false_step_rate_hz: float = default("false_step_rate_hz")
    step_latency_s: float = default("step_latency_s")
    step_latency_sd: float = default("step_latency_sd")
    step_report_period_s: float = default("step_report_period_s")
    distance_bias: float = default("distance_bias")
    heading_rate_hz: float = default("heading_rate_hz")
    heading_lag_s: float = default("heading_lag_s")
    heading_bias_sd_deg: float = default("heading_bias_sd_deg")
    heading_drift_sd_deg: float = default("heading_drift_sd_deg")
    heading_drift_tau_s: float = default("heading_drift_tau_s")
    heading_noise_sd_deg: float = default("heading_noise_sd_deg")
    heading_accuracy_base_deg: float = default("heading_accuracy_base_deg")
    heading_dropout_prob: float = default("heading_dropout_prob")
    north_offset_deg: float = default("north_offset_deg")

    def with_(self, **kw) -> "MotionParams":
        return replace(self, **kw)


@dataclass(frozen=True)
class CrowdParams:
    crowd_density_per_100m2: float = default("crowd_density_per_100m2")
    crowd_loss_db: float = default("crowd_loss_db")
    crowd_loss_cap_db: float = default("crowd_loss_cap_db")
    crowd_body_radius_m: float = default("crowd_body_radius_m")
    crowd_edge_m: float = default("crowd_edge_m")
    crowd_exclude_radius_m: float = default("crowd_exclude_radius_m")
    crowd_speed_mean_mps: float = default("crowd_speed_mean_mps")
    crowd_speed_sd_mps: float = default("crowd_speed_sd_mps")
    crowd_speed_min_mps: float = default("crowd_speed_min_mps")
    crowd_speed_max_mps: float = default("crowd_speed_max_mps")
    crowd_pause_min_s: float = default("crowd_pause_min_s")
    crowd_pause_max_s: float = default("crowd_pause_max_s")
    carry_mode: str = default("carry_mode")
    pocket_loss_db: float = default("pocket_loss_db")

    def with_(self, **kw) -> "CrowdParams":
        return replace(self, **kw)

    @property
    def carry_loss_db(self) -> float:
        return self.pocket_loss_db if self.carry_mode == "pocket" else 0.0


def check_range(name: str, value) -> None:
    """Raise ValueError naming the parameter and its range when `value` lies outside the registry range."""
    s = all_params()[name]
    if name == "carry_mode":
        if value not in ("hand", "pocket"):
            raise ValueError(f"parameter carry_mode={value!r} is not allowed; allowed values: hand, pocket")
        return
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not (s.low <= value <= s.high):
        raise ValueError(f"parameter {name}={value!r} is outside its range [{s.low}, {s.high}] {s.unit}")


def build_motion(values: Optional[dict] = None) -> "MotionParams":
    """MotionParams from registry defaults plus `values`; unknown names and out-of-range values raise ValueError."""
    values = dict(values or {})
    unknown = sorted(set(values) - set(MOTION_FIELDS))
    if unknown:
        raise ValueError(f"unknown motion parameter(s): {unknown}")
    for k, v in values.items():
        check_range(k, v)
    return MotionParams(**{k: float(v) for k, v in values.items()})


def build_crowd(values: Optional[dict] = None) -> "CrowdParams":
    """CrowdParams from registry defaults plus `values`; unknown names and out-of-range values raise ValueError."""
    values = dict(values or {})
    unknown = sorted(set(values) - set(CROWD_FIELDS))
    if unknown:
        raise ValueError(f"unknown crowd parameter(s): {unknown}")
    for k, v in values.items():
        check_range(k, v)
    cp = CrowdParams(**{k: (v if k == "carry_mode" else float(v)) for k, v in values.items()})
    if cp.crowd_speed_min_mps > cp.crowd_speed_max_mps or cp.crowd_pause_min_s > cp.crowd_pause_max_s:
        raise ValueError("crowd speed or pause minimum exceeds its maximum")
    return cp


def check_registry() -> list[str]:
    """Self-check. Returns problems (empty = ok): class, refs, range, literature default inside a cited range."""
    problems = []
    for s in all_params().values():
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
    grouped = set(SIGNAL_FIELDS) | set(OBSERVATION_FIELDS) | set(MOTION_FIELDS) | set(CROWD_FIELDS)
    if grouped != set(all_params()):
        problems.append(f"registry and parameter dataclasses differ: {sorted(grouped ^ set(all_params()))}")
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
    for s in all_params().values():
        out.append({"name": s.name, "value": s.value, "unit": s.unit, "low": s.low, "high": s.high,
                    "group": s.group, "sourceClass": s.source_class, "refs": list(s.refs), "note": s.note,
                    "sprintExperiment": s.sprint, "ujiExperiment": s.uji})
    return out


def markdown_table() -> str:
    """Parameter table of docs/MODEL.md (generated; tests/test_model_doc.py detects drift)."""
    lines = ["| Parameter | Default | Unit | Range | Class | Refs | Sprint experiment | UJI experiment | Note |",
             "|---|---|---|---|---|---|---|---|---|"]
    for s in all_params().values():
        rng = f"{s.low} .. {s.high}"
        lines.append(f"| `{s.name}` | {s.value} | {s.unit} | {rng} | {s.source_class} | {', '.join(s.refs)} | "
                     f"{s.sprint} | {s.uji} | {s.note.replace('|', '/')} |")
    return "\n".join(lines) + "\n"
