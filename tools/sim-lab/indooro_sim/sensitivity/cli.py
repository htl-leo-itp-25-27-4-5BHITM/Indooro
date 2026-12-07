"""`simlab sensitivity list|validate|run|report` (design D1).

Exit codes: 0 ok, 2 invalid input (study, unknown factor or strategy, budget exceeded, seeds outside the reserved range,
non-simulated recording, missing replay binary without `--no-replay`), 3 a generation or replay run failed.
Everything written here is labelled SIMULATED.
"""
from __future__ import annotations

import json
import platform
import sys
import time
from pathlib import Path
from typing import List, Optional

from ..bench import replay_adapter as R
from . import DEFAULT_MAX_RUNS, RESULT_SCHEMA, STUDIES_ROOT, aggregate as AG, design as D, factors as F, report as RP, runner as RN
from .study import Study, StudyError, load_study

EXIT_OK, EXIT_INVALID, EXIT_FAILED = 0, 2, 3
RESULT_SCHEMA_FILE = STUDIES_ROOT / "schema" / "indooro-sensitivity-result-1.schema.json"


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def dumps(doc: dict) -> str:
    return json.dumps(doc, sort_keys=True, indent=1, ensure_ascii=True) + "\n"


def _write(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8", newline="\n")


def validate_result(doc: dict) -> List[str]:
    """Schema problems of a result document ([] when `jsonschema` (dev extra) is not installed)."""
    try:
        import jsonschema
    except ImportError:
        return []
    schema = json.loads(RESULT_SCHEMA_FILE.read_text(encoding="utf-8"))
    return [f"{'/'.join(str(p) for p in e.absolute_path) or '$'}: {e.message}" for e in jsonschema.Draft202012Validator(schema).iter_errors(doc)]


def study_files() -> List[Path]:
    return sorted(STUDIES_ROOT.glob("*.json"))


def cmd_list(a) -> int:
    for p in study_files():
        try:
            s = load_study(p)
        except StudyError as e:
            print(f"{p.stem}\tINVALID: {e}")
            continue
        print(f"{s.id}\t{s.description}")
    return EXIT_OK


def _load(path: str) -> Optional[Study]:
    try:
        return load_study(path)
    except StudyError as e:
        for p in e.problems:
            _err(f"{path}: {p}")
        return None


def cmd_validate(a) -> int:
    rc = EXIT_OK
    for path in a.study:
        study = _load(path)
        if study is None:
            rc = EXIT_INVALID
        else:
            print(f"ok {path} ({D.count(study)} recordings)")
    return rc


def cmd_run(a) -> int:
    study = _load(a.study)
    if study is None:
        return EXIT_INVALID
    strategies = tuple(a.strategy) if a.strategy else study.strategies
    n = D.count(study)
    try:
        D.check_budget(n, a.max_runs)
    except D.BudgetError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    binary: Optional[Path] = None
    identity = None
    if a.no_replay:
        strategies = ()
    else:
        try:
            binary = R.discover(a.replay_bin)
        except R.ReplayUsageError as e:
            _err(f"error: {e}; pass --replay-bin PATH, set INDOORO_REPLAY_BIN, or use --no-replay for the radio-only metrics")
            return EXIT_INVALID
        try:
            provenance = R.verify(binary, a.replay_provenance)
            known = R.known_strategies(binary)
        except R.ReplayUsageError as e:
            _err(f"error: {e}")
            return EXIT_INVALID
        unknown = [s for s in strategies if s not in known]
        if unknown:
            _err(f"error: unknown strategy {', '.join(unknown)}; the replay binary knows: {', '.join(known)}")
            return EXIT_INVALID
        identity = R.attach_provenance(R.identity(binary), provenance)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    progress = (lambda i, total: print(f"\r{i}/{total} recordings", end="", file=sys.stderr, flush=True)) if a.verbose else None
    t0 = time.perf_counter()
    try:
        results, failures = RN.run_points(study, D.expand(study), binary, strategies, jobs=a.jobs,
                                          work=Path(a.work) if a.work else None, keep_going=a.keep_going, progress=progress)
    except RN.RunRefused as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    if a.verbose:
        print(file=sys.stderr)
    if failures:
        for f in failures:
            _err(f"error: {f}")
        return EXIT_FAILED
    result = AG.assemble(study, results, strategies, identity, resamples=a.resamples)
    problems = validate_result(result)
    if problems:
        _err("error: result does not conform to the schema: " + "; ".join(problems[:5]))
        return EXIT_INVALID
    _write(out / "result.json", dumps(result))
    _write(out / "levels.csv", RP.levels_csv(result))
    if result["grid"]:
        _write(out / "grid.csv", RP.grid_csv(result))
    info = {"schema": "indooro-sensitivity-run/1", "origin": "simulated", "study": study.id, "recordings": len(results),
            "strategies": list(strategies), "jobs": a.jobs, "wallSeconds": round(time.perf_counter() - t0, 3),
            "replaySha256": identity["sha256"] if identity else None, "python": platform.python_version(),
            "platform": platform.platform(), "cpuCount": __import__("os").cpu_count()}
    _write(out / "run.json", dumps(info))
    print(f"ok {study.id}: {len(results)} recordings")
    return EXIT_OK


def cmd_report(a) -> int:
    d = Path(a.dir)
    try:
        result = json.loads((d / "result.json").read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        _err(f"error: cannot read {d / 'result.json'}: {e}")
        return EXIT_INVALID
    if result.get("schema") != RESULT_SCHEMA or result.get("origin") != "simulated":
        _err(f"error: {d / 'result.json'} is not a simulated {RESULT_SCHEMA} result (a report cannot be produced from mixed origins)")
        return EXIT_INVALID
    problems = validate_result(result)
    if problems:
        _err("error: result does not conform to the schema: " + "; ".join(problems[:5]))
        return EXIT_INVALID
    info = None
    if (d / "run.json").is_file():
        info = json.loads((d / "run.json").read_text(encoding="utf-8"))
    out = Path(a.out) if a.out else d / "report.md"
    _write(out, RP.render(result, info))
    print(out)
    return EXIT_OK


def register(sub) -> None:
    p = sub.add_parser("sensitivity", help="sensitivity studies: one-factor and two-factor sweeps (all output is simulated)")
    s = p.add_subparsers(dest="sensitivity_command", required=True)
    l = s.add_parser("list", help="committed studies")
    l.set_defaults(fn=cmd_list)
    v = s.add_parser("validate", help="validate study files (every violation is listed; exit 2 when one is invalid)")
    v.add_argument("study", nargs="+")
    v.set_defaults(fn=cmd_validate)
    r = s.add_parser("run", help="run a study: writes result.json, levels.csv, run.json (and grid.csv)")
    r.add_argument("study")
    r.add_argument("--out", required=True)
    r.add_argument("--replay-bin", help="indooro-replay binary (default $INDOORO_REPLAY_BIN)")
    R.add_option(r)
    r.add_argument("--no-replay", action="store_true", help="radio-only metrics, no estimator and no Swift binary")
    r.add_argument("--strategy", action="append", help="strategy id (repeatable); overrides the study's list")
    r.add_argument("--jobs", type=int, default=1, help="worker processes; results do not depend on it")
    r.add_argument("--max-runs", type=int, default=DEFAULT_MAX_RUNS, help="recording budget (default %(default)s)")
    r.add_argument("--keep-going", action="store_true", help="continue after a failed run (still exits 3)")
    r.add_argument("--work", help="work directory (default $SIMLAB_WORK or tools/sim-lab/.work)")
    r.add_argument("--resamples", type=int, default=AG.RESAMPLES, help="bootstrap resamples (default %(default)s)")
    r.add_argument("--verbose", action="store_true", help="progress on stderr")
    r.set_defaults(fn=cmd_run)
    rp = s.add_parser("report", help="write the Markdown report from a finished run directory")
    rp.add_argument("dir")
    rp.add_argument("--out", help="default DIR/report.md")
    rp.set_defaults(fn=cmd_report)
