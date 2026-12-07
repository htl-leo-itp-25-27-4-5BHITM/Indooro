"""Generated store families as committed corpus data (EP-83 design D2 to D5, D8).

`build_families` selects stores with the EP-58 generator (distance from each other AND from every `tuning` and
`scoring` layout), produces one beacon plan per store with `scripts/beacon-planner/plan.py`, checks which scenarios
apply and writes layouts, generator manifests, plans and the family manifest `families/store-families-v1.json`.
`verify_families` rebuilds everything in memory and compares the bytes with the committed files. Nothing here is
regenerated silently: `build_families` refuses to overwrite without `force`. Every store is synthetic.

Exit codes of the CLI wrappers: 0 ok, 2 invalid input or refused overwrite, 3 build failure, 5 committed files differ.
"""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

from .. import generate as gen, scenario as sc
from ..storegen import GENERATOR_NAME, LABEL as STORE_LABEL, STOREGEN_VERSION, archetype as AR, fingerprint
from ..storegen.family import DEFAULT_MAX_TRIES, DEFAULT_MIN_DISTANCE
from ..storegen.store import make_store
from ..storegen.validate import StoreGenError
from . import BENCH_ROOT, corpus as C

SUITE = "store-families"
FAMILY_ID = "store-families-v1"
FAMILY_FILE = f"families/{FAMILY_ID}.json"
SCHEMA = "indooro-benchmark-store-families/1"
ARCHETYPES = ("convenience", "discounter", "supermarket", "large-store", "island-market")
COUNT = 8
BASE_SEED = 8001
MIN_APPLICABLE = 11                    # provisional (design D4); decided by the team, Open Question 3
REASONS = C.EXCLUSION_REASONS
PLANNER_REL = "scripts/beacon-planner/plan.py"
EXIT_OK, EXIT_INVALID, EXIT_FAILED, EXIT_DIFFERS = 0, 2, 3, 5


class FamilyError(Exception):
    """Build or verify failure; `code` is the CLI exit code."""

    def __init__(self, code: int, message: str) -> None:
        super().__init__(message)
        self.code = code


@dataclass
class FamilyPlan:
    manifest: dict
    files: Dict[str, bytes]           # path relative to the corpus directory -> bytes


def dumps(doc) -> str:
    return json.dumps(doc, sort_keys=True, indent=1, ensure_ascii=True) + "\n"


def layout_id(archetype: str, seed: int) -> str:
    return f"fam-{archetype}-s{seed}"


def repo_root() -> Path:
    return BENCH_ROOT.parents[2]


def planner_path() -> Path:
    return repo_root() / PLANNER_REL


def blob_sha1(path: Path) -> str:
    """git blob hash of a file (what `git hash-object` prints), computed without git."""
    data = path.read_bytes()
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


# ---- structure facts used by the reason codes -----------------------------------------------------------------

def reason_problem(reason: str, layout_manifest: dict) -> Optional[str]:
    """None when the reason is consistent with the generated layout, else why it contradicts it."""
    if reason == "NO_CROSS_AISLE":
        n = len(layout_manifest.get("resolved", {}).get("crossAisleWidthsM", []))
        return None if n == 0 else f"the generator manifest shows {n} cross aisle(s)"
    if reason == "FEWER_THAN_TWO_AISLES":
        fp = layout_manifest.get("fingerprint", {})
        n = int(fp.get("verticalAisles", 0)) + int(fp.get("horizontalAisles", 0))
        return None if n < 2 else f"the fingerprint shows {n} aisles"
    return None if reason == "NOT_GENERATABLE" else f"unknown reason code {reason!r}"


def suggested_reason(layout_manifest: dict, scenario: str) -> str:
    """`aisle-change` needs a cross aisle and two aisles (EP-08 D8); every other failure is a plan-dependent NOT_GENERATABLE."""
    if scenario == "aisle-change":
        for r in ("NO_CROSS_AISLE", "FEWER_THAN_TWO_AISLES"):
            if reason_problem(r, layout_manifest) is None:
                return r
    return "NOT_GENERATABLE"


# ---- scenario applicability and plans -------------------------------------------------------------------------

def try_generate(m: dict, layout_file: Path, plan_file: Path, scenario: str) -> None:
    """Generates (layout, scenario) with the nominal world, seed 1 and the plan; raises on any generation error."""
    doc = C.resolved_scenario(m, C.RunSpec(SUITE, "x", scenario, "nominal", 1, m["families"][scenario]))
    gen.generate(doc, 1, layout=str(layout_file), plan=str(plan_file))


_COVERAGE = re.compile(r"Abdeckung:\s*([0-9]+(?:\.[0-9]+)?)\s*%")


def run_planner(layout_text: str, name: str, planner: Optional[Path] = None) -> Tuple[bytes, dict]:
    """The plan CSV and its record. Planner exit 0 and 2 (target not reached) are accepted, 1 and 3 fail the build."""
    planner = Path(planner) if planner else planner_path()
    if not planner.is_file():
        raise FamilyError(EXIT_FAILED, f"beacon planner not found: {PLANNER_REL}")
    with tempfile.TemporaryDirectory(prefix="fam-plan-") as tmp:
        lay = Path(tmp) / f"{name}.json"
        lay.write_text(layout_text, encoding="utf-8", newline="\n")
        out = Path(tmp) / "out"
        r = subprocess.run([sys.executable, "-I", str(planner), str(lay), "--out", str(out)], capture_output=True, text=True)
        if r.returncode not in (0, 2):
            raise FamilyError(EXIT_FAILED, f"{name}: beacon planner exit {r.returncode}: {(r.stderr or r.stdout).strip()[:300]}")
        csv = out / "beacons-plan.csv"
        if not csv.is_file():
            raise FamilyError(EXIT_FAILED, f"{name}: beacon planner wrote no beacons-plan.csv")
        data = csv.read_bytes()
    cov = _COVERAGE.search(r.stdout)
    rows = max(0, len(data.decode("utf-8").strip().splitlines()) - 1)
    return data, {"planTargetReached": r.returncode == 0, "plannerExit": r.returncode, "beacons": rows,
                  "coveragePercent": float(cov.group(1)) if cov else None}


# ---- selection ------------------------------------------------------------------------------------------------

def _layout_doc(path: Path) -> dict:
    d = json.loads(Path(path).read_text(encoding="utf-8"))
    return d.get("layout", d)


def existing_fingerprints(m: dict, exclude_suite: str = SUITE) -> Dict[str, dict]:
    """Fingerprints of the layouts of `tuning` and `scoring` (design D2)."""
    ids = sorted({l for name in ("tuning", "scoring") if name in m["suites"] and name != exclude_suite for l in m["suites"][name]["layouts"]})
    return {l: fingerprint.compute(_layout_doc(C.layout_path(m, l))) for l in ids}


def _declared(m: dict, lid: str) -> Dict[str, dict]:
    return {e["id"]: e for e in m["layouts"].get(lid, {}).get("excludeScenarios", [])}


def plan_family(*, corpus: Optional[Path] = None, archetypes: Sequence[str] = ARCHETYPES, count: int = COUNT, base_seed: int = BASE_SEED,
                min_distance: float = DEFAULT_MIN_DISTANCE, max_tries: int = DEFAULT_MAX_TRIES, scenarios: Optional[Sequence[str]] = None,
                min_applicable: int = MIN_APPLICABLE, planner: Optional[Path] = None, manifest: Optional[dict] = None) -> FamilyPlan:
    """Selects the stores and returns every file (bytes) and the family manifest. Writes nothing."""
    m = manifest or C.load_manifest(Path(corpus) if corpus else None)
    scenarios = list(scenarios or m["suites"]["scoring"]["scenarios"])
    try:
        archs = [AR.load(a) for a in archetypes]
    except AR.ArchetypeError as e:
        raise FamilyError(EXIT_INVALID, str(e)) from e
    if count < 1 or max_tries < 1 or not 0.0 <= min_distance <= 1.0 or not 1 <= min_applicable <= len(scenarios):
        raise FamilyError(EXIT_INVALID, "count and max-tries must be >= 1, min-distance within [0, 1], min-applicable within 1..#scenarios")
    existing = existing_fingerprints(m)
    kept: List[dict] = []
    stores = []
    skipped: List[dict] = []
    errors: List[str] = []
    files: Dict[str, bytes] = {}
    tries, seed, exhausted = 0, base_seed, False
    with tempfile.TemporaryDirectory(prefix="fam-build-") as tmp:
        while len(kept) < count and not exhausted:
            for arch in archs:
                if len(kept) >= count:
                    break
                if tries >= max_tries:
                    exhausted = True
                    break
                tries += 1
                lid = layout_id(arch["id"], seed)
                try:
                    store = make_store(arch, seed)
                except StoreGenError as e:
                    skipped.append({"archetype": arch["id"], "seed": seed, "reason": "NO_FIT", "detail": str(e)[:200]})
                    continue
                near_d, near_id = None, None
                for oid, fp in sorted(existing.items()):
                    d = fingerprint.distance(store.fingerprint, fp)
                    if near_d is None or d < near_d:
                        near_d, near_id = d, oid
                for k, s in zip(kept, stores):
                    d = fingerprint.distance(store.fingerprint, s.fingerprint)
                    if near_d is None or d < near_d:
                        near_d, near_id = d, k["layoutId"]
                if near_d is not None and near_d < min_distance:
                    skipped.append({"archetype": arch["id"], "seed": seed, "reason": "NEAR_EXISTING", "nearestDistance": round(near_d, 6),
                                    "nearestId": near_id})
                    continue
                plan_bytes, plan_info = run_planner(store.layout_text, lid, planner)
                lay_file, plan_file = Path(tmp) / f"{lid}.json", Path(tmp) / f"{lid}-default.csv"
                lay_file.write_bytes(store.layout_text.encode("utf-8"))
                plan_file.write_bytes(plan_bytes)
                failures: Dict[str, str] = {}
                for scenario in scenarios:
                    try:
                        try_generate(m, lay_file, plan_file, scenario)
                    except Exception as e:           # any generation error means "does not apply here", decided below
                        failures[scenario] = str(e)[:200]
                applicable = [s for s in scenarios if s not in failures]
                if len(applicable) < min_applicable:
                    skipped.append({"archetype": arch["id"], "seed": seed, "reason": "TOO_FEW_SCENARIOS", "applicable": len(applicable),
                                    "failed": sorted(failures)})
                    continue
                declared = _declared(m, lid)
                for scenario in sorted(failures):
                    if scenario not in declared:
                        errors.append(f"{lid}: scenario {scenario} fails to generate ({failures[scenario]}) and has no exclusion; add to "
                                      f"corpus.json layouts.{lid}.excludeScenarios: "
                                      + json.dumps({"id": scenario, "reason": suggested_reason(store.manifest, scenario), "note": "<why>"}))
                for scenario, e in sorted(declared.items()):
                    if scenario not in scenarios:
                        continue                                   # a partial build (--scenario) does not look at it
                    if scenario not in failures:
                        errors.append(f"{lid}: scenario {scenario} is excluded ({e['reason']}) but generates; remove the exclusion")
                        continue
                    why = reason_problem(e["reason"], store.manifest)
                    if why:
                        errors.append(f"{lid}: exclusion {e['reason']} for {scenario} contradicts the layout: {why}")
                names = {"layout": f"layouts/{lid}.json", "manifest": f"layouts/{lid}.storegen.json", "plan": f"plans/{lid}-default.csv"}
                files[names["layout"]] = store.layout_text.encode("utf-8")
                files[names["manifest"]] = store.manifest_text.encode("utf-8")
                files[names["plan"]] = plan_bytes
                kept.append({"layoutId": lid, "archetype": arch["id"], "seed": seed, "layout": names["layout"], "manifest": names["manifest"],
                             "plan": {"file": names["plan"], **plan_info}, "layoutSha256": store.layout_sha256,
                             "sha256": {k: sha256(files[v]) for k, v in names.items()},
                             "nearestDistance": None if near_d is None else round(near_d, 6), "nearestId": near_id,
                             "applicableScenarios": applicable,
                             "excludeScenarios": [{"id": s, "reason": declared[s]["reason"], "note": declared[s]["note"]}
                                                  for s in sorted(failures) if s in declared]})
                stores.append(store)
            seed += 1
    if errors:
        raise FamilyError(EXIT_FAILED, "\n".join(errors))
    matrix = [[0.0 if i == j else round(fingerprint.distance(a.fingerprint, b.fingerprint), 6) for j, b in enumerate(stores)]
              for i, a in enumerate(stores)]
    planner_file = Path(planner) if planner else planner_path()
    seen: Dict[str, str] = {}
    for a in archs:
        seen.setdefault(a["id"], AR.sha256(a))
    request = {"archetypes": [a["id"] for a in archs], "count": count, "baseSeed": base_seed, "minDistance": min_distance,
               "maxTries": max_tries, "scenarios": scenarios, "minApplicable": min_applicable}
    command = ("simlab benchmark corpus build-families --out tools/sim-lab/benchmark/corpus " + " ".join(f"--archetype {a}" for a in request["archetypes"])
               + f" --count {count} --base-seed {base_seed} --min-distance {min_distance:g} --max-tries {max_tries} --min-applicable {min_applicable}")
    fam = {"schema": SCHEMA, "origin": "synthetic", "label": STORE_LABEL, "id": FAMILY_ID,
           "generator": {"name": GENERATOR_NAME, "version": STOREGEN_VERSION}, "command": command, "request": request,
           "planner": {"path": PLANNER_REL, "gitBlobSha1": blob_sha1(planner_file) if planner_file.is_file() else None,
                       "options": "defaults (target 0.95, max-beacons 200, HDOP 2.5)"},
           "archetypes": [{"id": k, "sha256": v} for k, v in seen.items()], "existingLayouts": sorted(existing),
           "kept": kept, "skipped": skipped, "distanceMatrix": matrix, "complete": len(kept) == count, "tries": tries}
    files[FAMILY_FILE] = dumps(fam).encode("utf-8")
    return FamilyPlan(fam, files)


# ---- commands -------------------------------------------------------------------------------------------------

def _committed(out: Path) -> List[str]:
    found = [p.relative_to(out).as_posix() for sub in ("layouts", "plans") for p in sorted((out / sub).glob("fam-*")) if p.is_file()]
    if (out / FAMILY_FILE).is_file():
        found.append(FAMILY_FILE)
    return sorted(found)


def build_families(out: Path, *, corpus: Optional[Path] = None, force: bool = False, **kw) -> dict:
    out = Path(out)
    present = _committed(out)
    if present and not force:
        raise FamilyError(EXIT_INVALID, f"{len(present)} family file(s) already exist under {out} (first: {present[0]}); pass --force to rebuild")
    plan = plan_family(corpus=corpus, **kw)
    if not plan.manifest["complete"]:
        m = plan.manifest
        raise FamilyError(EXIT_FAILED, f"found {len(m['kept'])} of {m['request']['count']} stores in {m['tries']} tries "
                                       f"({len(m['skipped'])} skipped); nothing was written")
    for rel in present:
        (out / rel).unlink()
    for rel, data in plan.files.items():
        p = out / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)
    return plan.manifest


def verify_families(out: Path, *, corpus: Optional[Path] = None, manifest: Optional[dict] = None, planner: Optional[Path] = None) -> None:
    """Rebuilds in memory and compares bytes with the committed files; FamilyError(5) names the first difference."""
    out = Path(out)
    fam_path = out / FAMILY_FILE
    if not fam_path.is_file():
        raise FamilyError(EXIT_DIFFERS, f"{FAMILY_FILE} is missing under {out}")
    req = json.loads(fam_path.read_text(encoding="utf-8"))["request"]
    plan = plan_family(corpus=corpus, manifest=manifest, archetypes=req["archetypes"], count=req["count"], base_seed=req["baseSeed"],
                       min_distance=req["minDistance"], max_tries=req["maxTries"], scenarios=req["scenarios"],
                       min_applicable=req["minApplicable"], planner=planner)
    have = {rel: (out / rel).read_bytes() for rel in _committed(out)}
    for rel in sorted(set(have) | set(plan.files)):
        if rel not in have:
            raise FamilyError(EXIT_DIFFERS, f"{rel} is not committed but the generator produces it")
        if rel not in plan.files:
            raise FamilyError(EXIT_DIFFERS, f"{rel} is committed but the generator does not produce it")
        if have[rel] != plan.files[rel]:
            raise FamilyError(EXIT_DIFFERS, f"{rel} differs from the regenerated file")


# ---- audit check (design D8) -----------------------------------------------------------------------------------

def store_family_held_out(m: dict, suite: str = SUITE, verify: bool = True) -> dict:
    s = m["suites"][suite]
    problems: List[str] = []
    min_d = float(s.get("minDistance", DEFAULT_MIN_DISTANCE))
    others = {name: set(m["suites"][name]["layouts"]) for name in ("tuning", "scoring") if name in m["suites"]}
    shared_ids = sorted(set(s["layouts"]) & set().union(*others.values()) if others else set())
    if shared_ids:
        problems.append(f"layout ids shared with tuning or scoring: {shared_ids}")
    tuning_seeds = set(m["suites"]["tuning"]["seeds"]) if "tuning" in m["suites"] else set()
    shared_seeds = sorted(set(s["seeds"]) & tuning_seeds)
    if shared_seeds:
        problems.append(f"seeds shared with tuning: {shared_seeds}")
    existing = existing_fingerprints(m, suite)
    own = {l: fingerprint.compute(_layout_doc(C.layout_path(m, l))) for l in s["layouts"]}
    nearest: Dict[str, dict] = {}
    for i, l in enumerate(s["layouts"]):
        best = None
        for oid, fp in [*sorted(existing.items()), *((x, own[x]) for x in s["layouts"] if x != l)]:
            if oid == l:
                continue
            d = fingerprint.distance(own[l], fp)
            if best is None or d < best[0]:
                best = (d, oid)
            if d < min_d:
                problems.append(f"{l} is too close to {oid}: distance {d:.4f} < {min_d}")
        nearest[l] = {"distance": None if best is None else round(best[0], 4), "id": None if best is None else best[1]}
    exclusions = []
    fam_doc = None
    if s.get("familyManifest"):
        fam_doc = json.loads((C.root(m) / s["familyManifest"]).read_text(encoding="utf-8"))
    min_app = int(fam_doc["request"]["minApplicable"]) if fam_doc else MIN_APPLICABLE
    for l in s["layouts"]:
        spec = m["layouts"][l]
        side = None
        if spec.get("manifest"):
            side = json.loads((C.root(m) / spec["manifest"]).read_text(encoding="utf-8"))
            if side.get("origin") != "synthetic":
                problems.append(f"{l}: generator manifest origin is {side.get('origin')!r}, not synthetic")
        else:
            problems.append(f"{l}: no generator manifest (layouts.{l}.manifest)")
        excl = spec.get("excludeScenarios", [])
        for e in excl:
            exclusions.append({"layout": l, "id": e["id"], "reason": e["reason"]})
            why = reason_problem(e["reason"], side) if side else None
            if why:
                problems.append(f"{l}: exclusion {e['reason']} for {e['id']} contradicts the layout: {why}")
        if fam_doc and len(s["scenarios"]) - len({e["id"] for e in excl}) < min_app:
            problems.append(f"{l}: fewer than {min_app} applicable scenarios")
    if fam_doc:
        kept = {k["layoutId"]: k for k in fam_doc["kept"]}
        if sorted(kept) != sorted(s["layouts"]):
            problems.append("the layouts of the suite differ from the kept layouts of the family manifest")
        for l in s["layouts"]:
            mine = sorted(({"id": e["id"], "reason": e["reason"], "note": e["note"]} for e in m["layouts"][l].get("excludeScenarios", [])),
                          key=lambda e: e["id"])
            if l in kept and mine != kept[l]["excludeScenarios"]:
                problems.append(f"{l}: excludeScenarios in corpus.json differ from the family manifest")
    details = {"layouts": len(s["layouts"]), "minDistance": min_d, "nearest": nearest, "sharedLayoutIds": shared_ids, "sharedSeeds": shared_seeds,
               "exclusions": exclusions, "verifyFamilies": "skipped"}
    if verify and fam_doc:
        try:
            verify_families((C.root(m) / s["familyManifest"]).parent.parent, manifest=m)
            details["verifyFamilies"] = "passed"
        except FamilyError as e:
            details["verifyFamilies"] = "failed"
            problems.append(f"verify-families: {e}")
    elif verify:
        problems.append("the suite has no familyManifest to verify")
    return {"id": "store-family-held-out", "passed": not problems, "details": {**details, "problems": problems} if problems else details}
