"""Per-epoch data (error CDF, error per zone) from the files of `simlab benchmark run --keep-replay`.

Knows how a result run maps to its kept files: base name `RunSpec.base` of the cell (EP-09 runner), files
`<base>.jsonl` (original recording with truth), `<base>.layout.json` and `<base>.comparison.json` (all strategies).
The metrics are recomputed with EP-09's `compute_run_metrics` and checked against the result (rounded to 6 decimals like
the result file, then within 1e-9); a mismatch is an error, never a silent difference between picture and table.
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Sequence

from .. import corpus as C, replay_adapter as R, runner as RN
from ..metrics import compute_run_metrics, percentile7
from ... import spatial
from .load import InputError
from .tables import MIN_ZONE_EPOCHS

OPEN_AREA = "open area"
CHECKED = ("aisleCorrect", "wrongAisle", "failureRate", "p90")
TOLERANCE = 1e-9


class ConsistencyError(InputError):
    """Recomputed run metrics differ from the result (exit 2)."""


@dataclass
class ZoneStat:
    n: int                      # epochs with an estimate in this zone
    failed: int                 # epochs without an estimate in this zone
    median: Optional[float]
    p90: Optional[float]
    insufficient: bool


@dataclass
class EpochData:
    errors: Dict[str, List[float]] = field(default_factory=dict)      # pooled errors of epochs with an estimate
    total: Dict[str, int] = field(default_factory=dict)               # all epochs per strategy
    failed: Dict[str, int] = field(default_factory=dict)              # epochs without an estimate per strategy
    zones: Dict[str, Dict[str, Dict[str, ZoneStat]]] = field(default_factory=dict)   # layout -> zone -> strategy
    runs_used: int = 0
    runs_total: int = 0


def zone_stats(records: Sequence[dict]) -> Dict[str, ZoneStat]:
    """Statistics per zone (truth aisle id, `OPEN_AREA` when there is none) of per-epoch records."""
    errs: Dict[str, List[float]] = {}
    failed: Dict[str, int] = {}
    for r in records:
        z = r["truthAisle"] or OPEN_AREA
        errs.setdefault(z, [])
        failed.setdefault(z, 0)
        if r["error"] is None:
            failed[z] += 1
        else:
            errs[z].append(float(r["error"]))
    out = {}
    for z, e in errs.items():
        out[z] = ZoneStat(len(e), failed[z], percentile7(e, 50.0), percentile7(e, 90.0), len(e) < MIN_ZONE_EPOCHS)
    return out


def _same(a: Optional[float], b: Optional[float]) -> bool:
    if a is None or b is None:
        return a is None and b is None
    return abs(round(float(a), 6) - round(float(b), 6)) <= TOLERANCE


def _runs_by_base(result: dict) -> Dict[str, Dict[str, tuple]]:
    runs: Dict[str, Dict[str, tuple]] = {}
    for c in result["cells"]:
        spec = C.RunSpec(c["suite"], c["layout"], c["scenario"], c["world"], 0, c["family"])
        for r in c["runs"]:
            s = C.RunSpec(spec.suite, spec.layout, spec.scenario, spec.world, int(r["seed"]), spec.family)
            runs.setdefault(s.base, {})[c["strategy"]] = (s, r)
    return runs


def collect(result: dict, replay_dir: Path, manifest: dict):
    """(EpochData or None, warnings). None means: more than half of the runs have no files, use the percentile markers."""
    replay_dir = Path(replay_dir)
    if not replay_dir.is_dir():
        raise InputError(f"replay directory not found: {replay_dir}")
    bases = _runs_by_base(result)
    warnings: List[str] = []
    present = {b: all((replay_dir / f"{b}{ext}").is_file() for ext in (".jsonl", ".layout.json", ".comparison.json")) for b in bases}
    missing = sorted(b for b, ok in present.items() if not ok)
    if missing:
        warnings.append(f"{len(missing)} of {len(bases)} runs have no kept replay files and are left out of the epoch-level figures: "
                        + ", ".join(missing[:5]) + (" ..." if len(missing) > 5 else ""))
    if len(missing) * 2 > len(bases):
        warnings.append("more than half of the runs have no kept replay files: the error CDF and the zone view are replaced by percentile markers")
        return None, warnings
    cfg = RN.metric_config(manifest)
    models: Dict[str, object] = {}
    data = EpochData(runs_total=len(bases))
    records: Dict[tuple, List[dict]] = {}
    for base in sorted(bases):
        if not present[base]:
            continue
        try:
            truth, heard, start = RN.parse_recording((replay_dir / f"{base}.jsonl").read_text(encoding="utf-8"))
            layout_doc = json.loads((replay_dir / f"{base}.layout.json").read_text(encoding="utf-8"))
            comparison = json.loads((replay_dir / f"{base}.comparison.json").read_text(encoding="utf-8"))
            spec0 = next(iter(bases[base].values()))[0]
            if spec0.layout not in models:
                models[spec0.layout] = spatial.build(layout_doc)
            end = RN.event_end(C.resolved_scenario(manifest, spec0), start)
        except (OSError, ValueError, KeyError, C.CorpusError) as e:
            raise InputError(f"cannot read the kept replay files of {base}: {e}") from e
        for sid, (spec, run) in sorted(bases[base].items()):
            try:
                ticks = R.parse_comparison(comparison, [sid], base)[sid]
            except R.ReplayError as e:
                raise InputError(str(e)) from e
            rm = compute_run_metrics(models[spec.layout], truth, ticks, heard=heard, cfg=cfg,
                                     t_start=(heard[0] if heard else None), event_end=end)
            for key in CHECKED:
                if not _same(rm.metrics.get(key), run["metrics"].get(key)):
                    raise ConsistencyError(f"run {base} strategy {sid}: {key} recomputed from the kept replay files is "
                                           f"{rm.metrics.get(key)!r} but the result says {run['metrics'].get(key)!r}")
            data.errors.setdefault(sid, []).extend(rm.errors)
            data.total[sid] = data.total.get(sid, 0) + len(rm.epochs)
            data.failed[sid] = data.failed.get(sid, 0) + sum(1 for e in rm.epochs if e["error"] is None)
            records.setdefault((spec.layout, sid), []).extend(rm.epochs)
        data.runs_used += 1
    for (layout, sid), recs in sorted(records.items()):
        for zone, stat in zone_stats(recs).items():
            data.zones.setdefault(layout, {}).setdefault(zone, {})[sid] = stat
    return data, warnings
