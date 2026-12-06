"""`simlab benchmark html` (design D1). Exit codes: 0 written, 2 invalid input, 3 self-check failed (nothing is written)."""
from __future__ import annotations

import json
import os
import sys
from pathlib import Path

from .load import InputError
from .page import SelfCheckError, build_report

EXIT_OK, EXIT_INVALID, EXIT_SELFCHECK = 0, 2, 3


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def _read_json(path: str, what: str) -> dict:
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise InputError(f"cannot read {what} {path}: {e}") from e


def cmd_html(a) -> int:
    try:
        from .load import load_result
        loaded = load_result(a.result)
        run_json = _read_json(a.run_json, "run.json") if a.run_json else None
        html = build_report(loaded, a.replay_dir, run_json, a.corpus, a.title)
    except InputError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    except SelfCheckError as e:
        _err(f"error: {e}")
        return EXIT_SELFCHECK
    out = Path(a.out)
    tmp = out.with_name(out.name + ".tmp")
    try:
        out.parent.mkdir(parents=True, exist_ok=True)
        tmp.write_text(html, encoding="utf-8", newline="\n")
        os.replace(tmp, out)
    except OSError as e:
        _err(f"error: cannot write {out}: {e}")
        tmp.unlink(missing_ok=True)
        return EXIT_INVALID
    print(f"{loaded.prov.word} report written to {out}")
    return EXIT_OK


def register(bench_sub) -> None:
    p = bench_sub.add_parser("html", help="write one self-contained HTML report of a result (labelled with its origin, no verdict)")
    p.add_argument("--result", required=True, help="indooro-benchmark-result/1 file")
    p.add_argument("--replay-dir", metavar="DIR", help="directory of `simlab benchmark run --keep-replay` (error CDF and zone view)")
    p.add_argument("--run-json", metavar="FILE", help="run.json of the same run (job timing, shown under Run identity)")
    p.add_argument("--corpus", help="corpus manifest of the run (only with --replay-dir; default: benchmark/corpus.json)")
    p.add_argument("--out", required=True, help="output .html file")
    p.add_argument("--title", help="report title")
    p.set_defaults(fn=cmd_html)
