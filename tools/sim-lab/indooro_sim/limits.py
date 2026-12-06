"""What the simulator cannot represent (design D13). Printed by `simlab describe limits`, mirrored in docs/MODEL.md."""
from __future__ import annotations

TITLE = "What the simulator cannot represent"

LIMITS = [
    ("ray tracing and per-material propagation", "Shelf loss is a line-integral assumption; there is no ray tracing and no per-material propagation."),
    ("measured supermarket shelf attenuation", "No measured supermarket shelf attenuation exists in the model; the default is an assumption (UJI library stacks give about 1 dB per shelf)."),
    ("per-channel (37/38/39) effects", "Only composite fast fading; the literature reports channel offsets of at least 5 dB."),
    ("Apple's real accuracy and aggregation algorithm", "CoreLocation `accuracy`, `proximity` and the 1 s aggregation are emulated with a community formula, not Apple's algorithm."),
    ("iPhone-model offsets", "No iPhone-model offsets are known; one device offset per run."),
    ("phone orientation and carrying position", "A back-loss function of the walking direction and, opt-in, a constant pocket offset (`carry_mode`); no antenna pattern, no change of the body-loss shape with the carrying position."),
    ("crowd dynamics beyond an AR(1) term", "Without the opt-in crowd, people are one optional AR(1) term per beacon. With the opt-in crowd (EP-59) the bystanders are independent random tours: no avoidance of each other or of the shopper, no queues, flows or clusters at promotions."),
    ("crowd geometry (planar model)", "The crowd model is planar (2D): no beacon height (mount height; a ceiling beacon is blocked less often than a shelf beacon, so the crowd result is an upper bound for ceiling mounts), no reflection or diffraction around bodies, one geometric blocking test per link. Every crowd parameter except the single-body loss is an assumption; the crowd density profiles are placeholders, not claims about real stores."),
    ("interference", "No Wi-Fi or other 2.4 GHz interference."),
    ("moving metal", "No carts or other moving metal; bystanders do not carry phones that interfere."),
    ("battery and temperature drift", "Beacon power is constant over a run."),
    ("real shopper behaviour", "Stops and speeds are scripted, not observed."),
    ("multi-floor", "One floor only."),
    ("clock error", "Perfect timestamps; no clock drift between phone and reference."),
    ("raw IMU and gait physics (motion streams)", "Motion output is only `step` and `heading` lines: no accelerometer or gyroscope signal, no gait model, no turning-in-place steps, no step counting on stairs."),
    ("real CMPedometer algorithm", "Step counts are a thinned (`p_miss`), delayed and batched version of true steps; update latency and batching of real devices are not documented and all motion parameters are assumptions."),
    ("magnetic field and phone orientation (motion streams)", "No magnetic field map (disturbance zones are hand-placed rectangles), no carrying modes except the cart flag, and the heading error does not correlate with BLE noise."),
    ("iOS scan throttling", "iOS scan throttling and background behaviour are not modelled."),
]


def markdown() -> str:
    lines = [f"## {TITLE}", ""]
    lines += [f"- **{name}**: {text}" for name, text in LIMITS]
    lines += ["", "Therefore simulated results rank estimators under stated assumptions and are never an accuracy claim.", ""]
    return "\n".join(lines)


def as_json() -> list:
    return [{"item": n, "text": t} for n, t in LIMITS]
