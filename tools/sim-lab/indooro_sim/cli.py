"""`simlab` command line (design D11). Exit codes: 0 ok, 2 invalid input, 3 generation error.

This module must not import the research prototypes (`indooro_sim.estimators`, `indooro_sim.metrics`).
All output is simulated and deterministic: no absolute paths, no generation time.
"""
from __future__ import annotations

import argparse
import json
import sys
from typing import List, Optional

from . import __version__, limits, params
from . import generate as gen
from . import scenario as sc
from .walker import WalkError
from .storegen import cli as storegen_cli

try:  # the benchmark group is optional: `simlab generate` and `simlab storegen` must work without it
    from .bench import cli as bench_cli
    from .bench import layoutgen as layoutgen_cli
    from .plan_eval import cli as plan_eval_cli
except ImportError as _e:  # pragma: no cover - exercised by tests/storegen/test_cli.py with a blocking import hook
    if "indooro_sim.bench" not in f"{getattr(_e, 'name', '')} {_e}":
        raise
    bench_cli = layoutgen_cli = plan_eval_cli = None

EXIT_OK, EXIT_INVALID, EXIT_GENERATION = 0, 2, 3


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def _cmd_generate(a) -> int:
    try:
        scenario = sc.load_scenario(a.scenario)
        resolved = sc.resolve(scenario, a.layout, a.plan, a.world, a.motion)
    except sc.ScenarioError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    try:
        out = gen.run(resolved, a.seed)
    except sc.ScenarioError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    except WalkError as e:
        _err(f"error: {e}")
        return EXIT_GENERATION
    except (ValueError, ArithmeticError) as e:
        _err(f"error: E_GENERATION: {e}")
        return EXIT_GENERATION
    for p in gen.write(out, a.out):
        print(p.name)
    return EXIT_OK


def _cmd_validate(a) -> int:
    try:
        doc = json.loads(open(a.scenario, encoding="utf-8").read())
    except (OSError, ValueError) as e:
        _err(f"error: cannot read {a.scenario}: {e}")
        return EXIT_INVALID
    errs = sc.validate_scenario(doc)
    for path, message in errs:
        _err(f"{path or '$'}: {message}")
    if errs:
        return EXIT_INVALID
    print("ok")
    return EXIT_OK


def _cmd_describe(a) -> int:
    fmt = "markdown" if a.markdown else a.format
    if a.what == "params":
        print(params.markdown_table() if fmt == "markdown" else json.dumps(params.registry_json(), indent=1), end="\n" if fmt != "markdown" else "")
    elif a.what == "limits":
        print(limits.markdown() if fmt == "markdown" else json.dumps(limits.as_json(), indent=1), end="" if fmt == "markdown" else "\n")
    else:
        rows = []
        for sid in sc.catalogue_ids():
            doc = sc.load_scenario(sid)
            rows.append({"id": sid, "description": doc.get("description", ""), "walker": doc["walker"]["kind"],
                         "tags": doc.get("tags", [])})
        if fmt == "markdown":
            print("| id | walker | description |\n|---|---|---|")
            for r in rows:
                print(f"| `{r['id']}` | {r['walker']} | {r['description']} |")
        else:
            print(json.dumps(rows, indent=1))
    return EXIT_OK


def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog="simlab", description="Indooro simulation lab. All output is simulated.")
    ap.add_argument("--version", action="version", version=f"simlab {__version__}")
    sub = ap.add_subparsers(dest="command", required=True)
    g = sub.add_parser("generate", help="write recording, replay layout and world files for a scenario")
    g.add_argument("scenario", help="catalogue id or path to a scenario JSON file")
    g.add_argument("--seed", type=int, required=True)
    g.add_argument("--out", required=True)
    g.add_argument("--layout", help="builtin:demo-supermarket, builtin:testroom or a layout JSON file")
    g.add_argument("--plan", help="beacon plan CSV (minor,x_m,y_m,mount,notes)")
    g.add_argument("--world", help="named world set: nominal, pessimistic, optimistic")
    g.add_argument("--motion", metavar="PROFILE|off",
                   help="add step and heading lines: nominal, pessimistic, optimistic, or off (overrides the scenario)")
    g.set_defaults(fn=_cmd_generate)
    d = sub.add_parser("describe", help="print scenarios, parameters or limits")
    d.add_argument("what", choices=["scenarios", "params", "limits"])
    d.add_argument("--format", choices=["json", "markdown"], default="json")
    d.add_argument("--markdown", action="store_true", help="shorthand for --format markdown")
    d.set_defaults(fn=_cmd_describe)
    v = sub.add_parser("validate", help="validate a scenario file against indooro-sim-scenario/1")
    v.add_argument("scenario")
    v.set_defaults(fn=_cmd_validate)
    storegen_cli.register(sub)
    if bench_cli is not None:
        layoutgen_cli.register(sub)
        bench_cli.register(sub)
        plan_eval_cli.register(sub)
    return ap


def main(argv: Optional[List[str]] = None) -> int:
    try:
        args = build_parser().parse_args(argv)
    except SystemExit as e:
        return EXIT_OK if e.code in (0, None) else EXIT_INVALID
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
