"""`simlab benchmark run|check|baseline|report|audit|html` (design D1; `html` lives in `htmlreport/cli.py`).

Exit codes: 0 ok, 2 invalid input or schema (also a failed hard audit check of a run), 3 generation or replay failure,
4 regression, 5 baseline stale. Everything written here is labelled SIMULATED.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import List, Optional

from . import BENCH_ROOT, ORIGIN, audit as A, corpus as C, families as FM, history, regression as G, replay_adapter as R, report as RP, runner as RN

EXIT_OK, EXIT_INVALID, EXIT_FAILED, EXIT_REGRESSION, EXIT_STALE = 0, 2, 3, 4, 5


def _err(msg: str) -> None:
    print(msg, file=sys.stderr)


def dumps(doc: dict) -> str:
    return json.dumps(doc, sort_keys=True, indent=1, ensure_ascii=True) + "\n"


def _load_json(path: str) -> dict:
    return json.loads(Path(path).read_text(encoding="utf-8"))


def validate_result(doc: dict) -> List[str]:
    try:
        import jsonschema
    except ImportError:                                   # runtime dependency is numpy only; the schema test runs in dev
        return []
    schema = json.loads((BENCH_ROOT / "schema" / "indooro-benchmark-result-1.schema.json").read_text(encoding="utf-8"))
    return [f"{'/'.join(str(p) for p in e.absolute_path) or '$'}: {e.message}" for e in jsonschema.Draft202012Validator(schema).iter_errors(doc)]


def _manifest(a) -> dict:
    return C.load_manifest(Path(a.corpus) if getattr(a, "corpus", None) else None)


def cmd_run_external(a) -> int:
    """`--suite external-static --dataset <id>`: static points of an external dataset (indooro_sim.datasets.static_points)."""
    from ..datasets import DatasetError, static_points as SP
    from ..datasets.convert import DEFAULT_OUT_ROOT
    try:
        if not a.dataset:
            raise DatasetError("E_INVALID", "--suite external-static needs --dataset <id>", EXIT_INVALID)
        SP.refuse_unless_positioning(a.dataset)                       # E_NO_POSITIONING before anything else
        binary = R.discover(a.replay_bin)
        provenance = R.verify(binary, a.replay_provenance)
        known = R.known_strategies(binary)
        strategies = a.strategy or None
        unknown = [s for s in (strategies or []) if s not in known]
        if unknown:
            raise R.ReplayUsageError(f"unknown strategy {', '.join(unknown)}; the replay binary knows: {', '.join(known)}")
        converted = Path(a.converted) if a.converted else DEFAULT_OUT_ROOT / a.dataset
        progress = (lambda i, n: print(f"\r{i}/{n} units", end="", file=sys.stderr, flush=True)) if a.progress else None
        result, info, failures = SP.run(a.dataset, converted, binary, strategies, seed=a.hold_seed, hold=a.hold_epochs, jobs=a.jobs,
                                        work=Path(a.work) if a.work else None, resamples=a.resamples, progress=progress,
                                        provenance=provenance)
    except DatasetError as e:
        _err(f"error: {e}")
        return e.exit_code
    except (R.ReplayUsageError, OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    if a.progress:
        print(file=sys.stderr)
    if failures:
        for f in failures:
            _err(f"error: {f}")
        return EXIT_FAILED
    hard = A.failed_hard(result["audit"]["checks"])
    if hard:
        _err(f"error: audit check failed: {', '.join(hard)}")
        return EXIT_INVALID
    problems = validate_result(result)
    if problems:
        _err("error: result does not conform to the schema: " + "; ".join(problems[:5]))
        return EXIT_INVALID
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "result.json").write_text(dumps(result), encoding="utf-8", newline="\n")
    (out / "run.json").write_text(dumps(info), encoding="utf-8", newline="\n")
    print(f"{a.suite}: {info['recordings']} units, {A.summary(result['audit']['checks'])}, written to {out / 'result.json'}")
    return EXIT_OK


def cmd_run(a) -> int:
    if a.suite == "external-static":
        return cmd_run_external(a)
    try:
        m = _manifest(a)
        if a.suite not in m["suites"]:
            raise C.CorpusError(f"unknown suite {a.suite!r}; available: {', '.join(m['suites'])}")
        binary = R.discover(a.replay_bin)
        provenance = R.verify(binary, a.replay_provenance)
        known = R.known_strategies(binary)
        strategies = a.strategy or m["suites"][a.suite]["strategies"]
        unknown = [s for s in strategies if s not in known]
        if unknown:
            raise R.ReplayUsageError(f"unknown strategy {', '.join(unknown)}; the replay binary knows: {', '.join(known)}")
        external = _load_json(a.external_result) if a.external_result else None
    except (C.CorpusError, R.ReplayUsageError, OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    if a.suite == "scoring":                              # hard audit rule: held-out must hold before anything is generated
        bad = A.held_out(m)
        if not bad["passed"]:
            _err("error: audit check held-out failed: " + json.dumps(bad["details"], sort_keys=True))
            return EXIT_INVALID
    if a.suite == "store-families":                       # the same hard rule for the store families: held out by structure
        bad = A.store_family_held_out(m, a.suite, verify=not a.no_verify)
        if not bad["passed"]:
            _err("error: audit check store-family-held-out failed: " + json.dumps(bad["details"], sort_keys=True))
            return EXIT_INVALID
    progress = (lambda i, n: print(f"\r{i}/{n} recordings", end="", file=sys.stderr, flush=True)) if a.progress else None
    result, info, failures = RN.run_suite(m, a.suite, binary, strategies, a.seeds, a.jobs, Path(a.work) if a.work else None,
                                          Path(a.keep_replay) if a.keep_replay else None, a.keep_going, external, a.resamples, progress,
                                          verify_families=not a.no_verify, provenance=provenance)
    if a.progress:
        print(file=sys.stderr)
    if failures:
        for f in failures:
            _err(f"error: {f}")
        return EXIT_FAILED
    hard = A.failed_hard(result["audit"]["checks"])
    if hard:
        _err(f"error: audit check failed: {', '.join(hard)}")
        return EXIT_INVALID
    problems = validate_result(result)
    if problems:
        _err("error: result does not conform to the schema: " + "; ".join(problems[:5]))
        return EXIT_INVALID
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "result.json").write_text(dumps(result), encoding="utf-8", newline="\n")
    (out / "run.json").write_text(dumps(info), encoding="utf-8", newline="\n")
    print(f"{a.suite}: {info['recordings']} recordings, {A.summary(result['audit']['checks'])}, written to {out / 'result.json'}")
    return EXIT_OK


def cmd_check(a) -> int:
    try:
        result = _load_json(a.result)
        baseline = G.load_baseline(Path(a.baseline) if a.baseline else None)
        rule = G.load_rule(Path(a.rule) if a.rule else None)
    except (OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    problems = validate_result(result)
    if problems:
        _err("error: result does not conform to the schema: " + "; ".join(problems[:5]))
        return EXIT_INVALID
    code, lines = G.check(result, baseline, rule)
    for l in lines:
        print(l, file=sys.stderr if code in (G.EXIT_REGRESSION, G.EXIT_STALE) else sys.stdout)
    return code


def cmd_baseline(a) -> int:
    try:
        results = [_load_json(p) for p in a.source]
        base_path = Path(a.baseline) if a.baseline else BENCH_ROOT / "baseline.json"
        previous = json.loads(base_path.read_text(encoding="utf-8")) if base_path.is_file() else None
        doc = G.make_baseline(results, a.reason, previous)
    except (OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    base_path.write_text(dumps(doc), encoding="utf-8", newline="\n")
    report_md = "\n\n".join(RP.render(r) for r in results)
    history.update(Path(a.history) if a.history else base_path.with_name("BASELINE.md"), doc["revision"], doc["changeReason"],
                   results[0]["corpus"]["sha256"], [r["suite"] for r in results], sorted({s["id"] for r in results for s in r["strategies"]}), report_md)
    print(f"baseline revision {doc['revision']} written to {base_path}")
    return EXIT_OK


def cmd_report(a) -> int:
    try:
        results = [_load_json(p) for p in a.result]
    except (OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    origins = {r.get("origin") for r in results}
    if len(origins) > 1:
        _err(f"error: origins must not be merged: {', '.join(sorted(str(o) for o in origins))}")
        return EXIT_INVALID
    info = _load_json(a.run_info) if a.run_info else None
    text = "\n\n".join(RP.render(r, info) for r in results)
    Path(a.out).write_text(text if text.endswith("\n") else text + "\n", encoding="utf-8", newline="\n")
    print(f"report written to {a.out}")
    return EXIT_OK


def cmd_audit(a) -> int:
    try:
        m = _manifest(a)
        if a.suite not in m["suites"]:
            raise C.CorpusError(f"unknown suite {a.suite!r}")
    except C.CorpusError as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    strategies = a.strategy or m["suites"][a.suite]["strategies"]
    checks = A.static_checks(m, a.suite, strategies, verify_families=not a.no_verify)
    failed = False
    for c in checks:
        print(f"{c['id']}: {'passed' if c['passed'] else 'FAILED'}")
        if not c["passed"]:
            failed = True
            print("  " + json.dumps(c["details"], sort_keys=True), file=sys.stderr)
    return EXIT_INVALID if failed else EXIT_OK


def cmd_corpus_build_families(a) -> int:
    try:
        manifest = FM.build_families(Path(a.out), corpus=Path(a.corpus) if a.corpus else None, force=a.force,
                                     archetypes=a.archetype or FM.ARCHETYPES, count=a.count, base_seed=a.base_seed, min_distance=a.min_distance,
                                     max_tries=a.max_tries, scenarios=a.scenario or None, min_applicable=a.min_applicable,
                                     planner=Path(a.planner) if a.planner else None)
    except FM.FamilyError as e:
        _err(f"error: {e}")
        return e.code
    except (C.CorpusError, OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    print("SYNTHETIC store families: generated, not measured, not real stores")
    for k in manifest["kept"]:
        p = k["plan"]
        print(f"{k['layoutId']}: {len(k['applicableScenarios'])} scenarios apply, plan {p['beacons']} beacons, coverage {p['coveragePercent']} %, "
              f"target {'reached' if p['planTargetReached'] else 'NOT reached'}, nearest {k['nearestId']} at {k['nearestDistance']}")
        for e in k["excludeScenarios"]:
            print(f"  excluded {e['id']}: {e['reason']} ({e['note']})")
    for sk in manifest["skipped"]:
        print(f"skipped {sk['archetype']} seed {sk['seed']}: {sk['reason']}")
    print(f"{FM.FAMILY_FILE}: {len(manifest['kept'])} stores, {len(manifest['skipped'])} skipped")
    return EXIT_OK


def cmd_corpus_verify_families(a) -> int:
    try:
        FM.verify_families(Path(a.out), corpus=Path(a.corpus) if a.corpus else None)
    except FM.FamilyError as e:
        _err(f"error: {e}")
        return e.code
    except (C.CorpusError, OSError, ValueError) as e:
        _err(f"error: {e}")
        return EXIT_INVALID
    print("store families reproduce byte for byte")
    return EXIT_OK


def register(sub) -> None:
    b = sub.add_parser("benchmark", help="positioning benchmark: run|check|baseline|report|audit|html (all output is simulated)")
    bs = b.add_subparsers(dest="bench_command", required=True)
    r = bs.add_parser("run", help="run a suite through the real indooro-replay and write result.json and run.json")
    r.add_argument("--suite", required=True)
    r.add_argument("--strategy", action="append", help="strategy id, repeatable (default: the suite's strategies)")
    r.add_argument("--seeds", type=int, help="use only the first N seeds of the suite")
    r.add_argument("--jobs", type=int, default=1)
    r.add_argument("--out", required=True)
    r.add_argument("--keep-replay", metavar="DIR", help="keep <base>.jsonl, <base>.layout.json and <base>.comparison.json per run")
    r.add_argument("--replay-bin", help="path to indooro-replay (default: $INDOORO_REPLAY_BIN)")
    R.add_option(r)
    r.add_argument("--work", help="work directory (default: $SIMLAB_WORK or tools/sim-lab/.work)")
    r.add_argument("--keep-going", action="store_true", help="collect all failures, still exit 3")
    r.add_argument("--external-result", metavar="FILE", help="result of origin external for the cross-check status")
    r.add_argument("--corpus", help="corpus manifest (default: benchmark/corpus.json)")
    r.add_argument("--resamples", type=int, help="bootstrap resamples (default: the manifest's 2000; lower only for quick local tries)")
    r.add_argument("--progress", action="store_true")
    r.add_argument("--no-verify", action="store_true", help="store-families only: skip verify-families inside the audit check (tests only)")
    r.add_argument("--dataset", help="external-static only: dataset id of the registry (converted evaluation units, origin external)")
    r.add_argument("--converted", help="external-static only: conversion directory (default research-data/converted/<dataset>)")
    r.add_argument("--hold-epochs", type=int, default=60, help="external-static only: epochs per point drawn with replacement")
    r.add_argument("--hold-seed", type=int, default=1, help="external-static only: seed of the resampling")
    r.set_defaults(fn=cmd_run)
    c = bs.add_parser("check", help="compare a result with the baseline (exit 4 regression, 5 stale)")
    c.add_argument("--result", required=True)
    c.add_argument("--baseline")
    c.add_argument("--rule")
    c.set_defaults(fn=cmd_check)
    k = bs.add_parser("baseline", help="write baseline.json (revision + 1) and BASELINE.md from result files")
    k.add_argument("--from", dest="source", action="append", required=True, metavar="RESULT")
    k.add_argument("--reason", required=True)
    k.add_argument("--baseline")
    k.add_argument("--history")
    k.set_defaults(fn=cmd_baseline)
    p = bs.add_parser("report", help="write the Markdown report of one or more results of the same origin")
    p.add_argument("--result", action="append", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--run-info")
    p.set_defaults(fn=cmd_report)
    u = bs.add_parser("audit", help="run the anti-circularity checks that need no replay")
    u.add_argument("--suite", required=True)
    u.add_argument("--strategy", action="append")
    u.add_argument("--corpus")
    u.add_argument("--no-verify", action="store_true", help="store-families only: skip verify-families in the audit check")
    u.set_defaults(fn=cmd_audit)
    cp = bs.add_parser("corpus", help="build or verify committed corpus data")
    cs = cp.add_subparsers(dest="corpus_command", required=True)
    bf = cs.add_parser("build-families", help="write the generated store families (layouts, manifests, plans) into the corpus directory")
    default_out = str(BENCH_ROOT / "corpus")
    bf.add_argument("--out", default=default_out, help="corpus directory (default: tools/sim-lab/benchmark/corpus)")
    bf.add_argument("--force", action="store_true", help="overwrite existing family files (needs a corpus version bump and a baseline revision)")
    bf.add_argument("--corpus", help="corpus manifest (default: benchmark/corpus.json)")
    bf.add_argument("--archetype", action="append", help="repeatable (default: the five archetypes)")
    bf.add_argument("--count", type=int, default=FM.COUNT)
    bf.add_argument("--base-seed", type=int, default=FM.BASE_SEED)
    bf.add_argument("--min-distance", type=float, default=FM.DEFAULT_MIN_DISTANCE)
    bf.add_argument("--max-tries", type=int, default=FM.DEFAULT_MAX_TRIES)
    bf.add_argument("--scenario", action="append", help="repeatable (default: the scenarios of the scoring suite)")
    bf.add_argument("--min-applicable", type=int, default=FM.MIN_APPLICABLE)
    bf.add_argument("--planner", help=argparse.SUPPRESS)
    bf.set_defaults(fn=cmd_corpus_build_families)
    vf = cs.add_parser("verify-families", help="regenerate the families in memory and compare every byte with the committed files (exit 5)")
    vf.add_argument("--out", default=default_out)
    vf.add_argument("--corpus")
    vf.set_defaults(fn=cmd_corpus_verify_families)
    from .htmlreport import cli as html_cli
    html_cli.register(bs)
