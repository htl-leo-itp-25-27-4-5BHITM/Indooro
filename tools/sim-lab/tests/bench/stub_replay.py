#!/usr/bin/env python3
"""Stand-in for `indooro-replay` in the Python tests (stdlib only; design Test Strategy).

Mimics the command line and the output file `<name>-comparison.json` (`indooro-position-comparison/2`) of the real
tool and estimates a position from the measurements alone: `trilateration` = centroid of the three strongest beacons,
`weightedCentroid` = RSSI weighted centroid. It logs which line types it read, so tests can prove that no `truth` line
arrives. Environment switches (tests only):
  STUB_LOG=<file>          append one JSON line {recording, lineTypes} per call
  STUB_CRASH_CALLS=<n,..|all>  exit 1 on these 1-based call numbers (file names are neutral on purpose, so a call is
                           identified by its number; needs STUB_COUNT=<file>, serial runs only)
  STUB_DROP=<strategy>     leave the strategy out of the output
  STUB_BIAS=<id>:<metres>  shift every estimate of the strategy east by this amount (a deliberately worse strategy)
  STUB_EXTRA=<id,...>      additional known strategy ids
  STUB_VERSION_LINE=<line> answer `--version` with this one line (exit 0); unset = an old binary: `--version` is an unknown option (exit 2)
"""
import hashlib
import json
import math
import os
import sys
from pathlib import Path

KNOWN = ["trilateration", "weightedCentroid"] + [s for s in os.environ.get("STUB_EXTRA", "").split(",") if s]
USAGE = "Usage: indooro-replay <recording.jsonl> --layout <layout.json> ...\n  --strategies ...; known: " + ", ".join(KNOWN) + "\n"


def main(argv):
    if not argv or "--help" in argv:
        print(USAGE)
        return 0 if argv else 2
    if "--version" in argv:
        if os.environ.get("STUB_VERSION_LINE") is not None:
            print(os.environ["STUB_VERSION_LINE"])
            return 0
        sys.stderr.write("Unknown option --version\n")
        return 2
    rec = layout = out = name = None
    strategies = ["trilateration"]
    it = iter(argv)
    for a in it:
        if a == "--layout":
            layout = next(it)
        elif a == "--out":
            out = next(it)
        elif a == "--name":
            name = next(it)
        elif a in ("--strategies", "--strategy"):
            strategies = next(it).split(",")
        elif a == "--warmup":
            next(it)
        else:
            rec = a
    if rec is None or layout is None:
        sys.stderr.write("No recording or layout given\n")
        return 2
    crash = os.environ.get("STUB_CRASH_CALLS")
    if crash:
        counter = Path(os.environ["STUB_COUNT"])
        n = (int(counter.read_text()) if counter.exists() else 0) + 1
        counter.write_text(str(n))
        if crash == "all" or str(n) in crash.split(","):
            sys.stderr.write("stub: simulated crash\n")
            return 1
    for s in strategies:
        if s not in KNOWN:
            sys.stderr.write(f"Unknown strategy {s}. Known strategies: {', '.join(KNOWN)}\n")
            return 2
    text = Path(rec).read_text(encoding="utf-8")
    lines = [json.loads(l) for l in text.splitlines() if l.strip()]
    types = {}
    for l in lines:
        types[l["type"]] = types.get(l["type"], 0) + 1
    if os.environ.get("STUB_LOG"):
        with open(os.environ["STUB_LOG"], "a", encoding="utf-8") as fh:
            fh.write(json.dumps({"recording": Path(rec).name, "layoutName": Path(layout).name, "outName": name, "lineTypes": types}) + "\n")
    lay = json.loads(Path(layout).read_text(encoding="utf-8"))
    lay = lay.get("layout", lay)
    pos = {e["beaconId"]: (e["x"], e["y"]) for e in lay["elements"] if e.get("type") == "beacon"}
    meas = [l for l in lines if l["type"] == "measurement" and l["beacon"] in pos]
    bias = {}
    if os.environ.get("STUB_BIAS"):
        sid, metres = os.environ["STUB_BIAS"].split(":")
        bias[sid] = float(metres)
    drop = os.environ.get("STUB_DROP")
    rows = []
    if meas:
        t = meas[0]["t"] + 1.2
        end = meas[-1]["t"]
        while t <= end + 1e-9:
            recent = {}
            for m in meas:
                if t - 2.0 <= m["t"] <= t:
                    recent[m["beacon"]] = m["rssi"]
            est = {}
            for sid in strategies:
                if sid == drop:
                    continue
                point = None
                if len(recent) >= 3:
                    ranked = sorted(recent.items(), key=lambda kv: -kv[1])
                    if sid == "weightedCentroid":
                        w = [(10 ** (r / 20.0), pos[b]) for b, r in ranked]
                    else:
                        w = [(1.0, pos[b]) for b, r in ranked[:3]]
                    s = sum(x for x, _ in w)
                    point = {"x": sum(x * p[0] for x, p in w) / s + bias.get(sid, 0.0), "y": sum(x * p[1] for x, p in w) / s}
                est[sid] = {"position": point, "raw": point, "confidence": 0.8 if point else 0.0, "beacons": len(recent),
                            "trusted": point is not None, "spreadMeters": None, "aisleID": None, "aisleProbability": None}
            rows.append({"t": round(t, 6), "truth": None, "estimates": est})
            t += 0.35
    doc = {"schema": "indooro-position-comparison/2", "origin": "unknown", "unit": "m",
           "recording": {"name": Path(rec).name, "lines": len(lines), "sha256": hashlib.sha256(text.encode()).hexdigest()},
           "session": None, "layout": {"shopName": lay.get("shopName", ""), "gridWidth": 0, "gridHeight": 0},
           "config": {"updateIntervalSeconds": 0.35, "warmupSeconds": 1.2, "lowConfidenceThreshold": 0.3, "motionAided": False},
           "strategies": [{"id": s, "label": s} for s in strategies if s != drop], "epochs": rows, "summary": {}, "warnings": []}
    if out:
        d = Path(out)
        d.mkdir(parents=True, exist_ok=True)
        (d / f"{name or Path(rec).stem}-comparison.json").write_text(json.dumps(doc, sort_keys=True) + "\n", encoding="utf-8")
    return 3 if "truth" not in types else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
