## Context

Inventory of generators that write committed files (verified 2026-12-07, environment: Python 3.13.18 in a venv (caveat: CI uses 3.12; the implementer repeats the measurements of group 1 with python3.12, task 0.3) from `tools/sim-lab/constraints.txt`: numpy 2.5.5, scipy 1.18.1, matplotlib 3.11.2, pandas 3.1.2; CI uses Python 3.12).

| id | command (repo root unless noted) | inputs | committed outputs | deterministic? | runtime | existing check |
|---|---|---|---|---|---|---|
| research-sim | `python tools/sim-lab/experiments/sprint_beacon_signal.py --out <dir>` | `indooro_sim` (signal, estimators, layout, metrics, walker), `backend/indooro_server/src/main/resources/default-layout.json`, seeds 20261209 | `docs/engineering/research/beacon-signal/sprint_simulation_results.json`, `figures/sim_{rssi_distance,time_and_filters,distance_estimation,positioning,walk_map}.png` | seeded; no timestamp in the files (duration only on stdout); JSON `indent=1`, `default=float`; PNG determinism: see D4 | 656.5 s on one core (measured) | none; committed files are stale (see proposal) |
| research-uji | `python tools/sim-lab/experiments/uji_library.py --data <UJI> --out <dir>` | UJI dataset under `research-data/` (not committed) | `uji_library_results.json`, `figures/uji_*.png` | not reproducible in CI: input absent by design | n/a | none, excluded |
| corpus-layouts | three commands `simlab layoutgen --seed 900x ... --out <dir>/gen-X.json` (`benchmark/corpus/README.md`) | seed, sizes | `benchmark/corpus/layouts/gen-{a,b,c}.json` | yes, byte equal (gen-a checked, 0.4 s) | about 1 s | corpus hash only |
| corpus-plans | per layout `python3 -I scripts/beacon-planner/plan.py <layout> --out <dir>/gen-X`, which writes `beacons-plan.csv`; committed as `plans/gen-X-planner.csv` (`corpus/README.md`) | layouts above, `plan.py` (stdlib) | `benchmark/corpus/plans/gen-{a,b,c}-planner.csv` | yes, byte equal (gen-a checked) | about 1 s | corpus hash only; `plan.py` outside all `paths:` filters |
| corpus-families | `simlab benchmark corpus build-families ...` | archetypes, seeds 8001+ | `layouts/fam-*`, `plans/fam-*-default.csv`, `families/store-families-v1.json` | byte equal (`verify-families` ok, 42 s measured) | about 40 s | `test_committed_families_audit_and_verify` (marker `corpus`, runs in `sim-lab.yaml`) |
| storegen-fixtures | `make_store(archetype, 1)` | `storegen/archetypes/*.json` | `storegen/fixtures/*-seed1.{layout,storegen}.json` | byte equal | seconds | `test_fixtures.py::test_regeneration_equals_committed_bytes` |
| html-report-sample | `simlab benchmark html --result <fixture> --out ...` | `tests/htmlreport/fixtures/result-simulated.json` | `docs/samples/benchmark-report-fixture.html` | byte equal | seconds | `test_report.py::test_committed_sample_is_current` |
| docs-generated | `simlab describe params --markdown`, `simlab dataset list --format markdown` | registries | tables in `MODEL.md`, `DATASETS.md` | yes | seconds | `test_model_doc.py`, `test_registry_doc.py`, step in `sim-lab.yaml` |
| plan-eval-goldens | `UPDATE_GOLDEN=1 pytest tests/plan_eval/test_report_golden.py` | mini layout | `tests/plan_eval/golden/*` | yes | seconds | `test_report_golden.py` |
| channel-profile | `python channel/reference/export_sim_default.py` | param registry | `channel/profiles/indooro-channel-profiles.json` (`sim-default`, `sim-crowd-busy`) | yes | seconds | `test_channel_profile_drift.py` |
| spatial-vectors | `python3 -I spatial/reference/export_cases.py` | real layouts | `spatial/vectors/real-layouts.json` | yes | seconds | `spatial-model.yaml` (`git diff --exit-code`) |
| planner-vectors | `export_vectors.py`, `export_plan_fixtures.py` | planner | `scripts/beacon-planner/fixtures/*` | yes | seconds | `test_units.py`, `extra-tests.yaml` |
| baseline | `simlab benchmark baseline --from RESULT --reason ...` | real replay run | `benchmark/baseline.json` | by design a reviewed human update | n/a | EP-09 gate, not duplicated |
| studies | `simlab sensitivity run studies/<id>.json` | Swift `indooro-replay` | `studies/results/**` | binary sha256 recorded; binary not byte-reproducible (EP-107) | long, needs Swift | none; README says "go stale"; excluded |
| ep17 samples | benchmark plan evaluation with real replay | Swift binary | `admin-ui/src/editor/fixtures/plan-report-ep17-sample.json` | same as studies | long | consumers parse it; excluded |

The audit sentence "four generators" counts four different physics models (TS Lab, two Python scripts, planning sim, a Node test), not four writers of committed files. The real picture: one class without any check (research-sim), two partly checked (corpus layouts and plans), the rest checked by scattered tests, and nothing that notices a new generator.

## Goals / Non-goals

Goals: (1) every committed file that a generator writes is either regenerated and compared in CI, or listed as `covered` by a named test, or `excluded` with a reason; (2) the one unchecked class (research-sim) and the partly checked class (corpus layouts and plans) get a real regenerate-and-diff; (3) a new unregistered output under a claimed root fails CI; (4) all handled honestly: pinned environment, no hidden tolerance, every output stays labelled `simulated`.

Non-goals: duplicating the EP-09 benchmark gate or the existing tests; making generators faster; any change of the simulation model; regenerating anything that needs external data or the Swift binary; claiming any measurement.

## Decisions

**D1. One register plus one checker, not one step per generator.** The register `tools/sim-lab/generated-outputs.json` is data; the checker is generic. Alternative considered: a workflow step per generator, as `spatial-model.yaml` does with `git diff --exit-code`. Rejected: path filters, commands and the list of what is gated would live in YAML where no test can read them, and a new generator would again need someone to remember a step. Alternative: pytest in `sim-lab`. Rejected for the slow tier (11 minutes inside the 15-minute `pytest` job would nearly double it) and because the register must also be checked from `scripts/ci/` without installing the simulator.

Register entry fields: `id`, `tier` (`pr`, `slow`, `covered`, `excluded`), `label` (`simulated` or `external`, informational and checked in JSON outputs that carry `label` or `origin`), `commands` (list of argv lists, run in order, so one entry can hold one command per layout; no loop wrapper; placeholder `{out}` for the output directory, `{repo}` for the repository root; run with `cwd` = repo root; no shell), `inputs` (globs, used for path filters), `outputs` (list of `{committed, generated, compare}` where `generated` is relative to `{out}` and may have another name than `committed`, e.g. `generated: gen-a/beacons-plan.csv`, `committed: tools/sim-lab/benchmark/corpus/plans/gen-a-planner.csv`), `runtimeSeconds` (measured, with date), and for `covered` the field `coveredBy` (`path::test_name`), for `excluded` the field `reason` (at least 20 characters). `roots` lists directories whose every committed file must be claimed by an output, a `coveredBy` entry's `claims` glob or an `excluded` entry's `claims` glob.

**D2. Compare modes.** `bytes` (default): exact. `json`: parse both sides and compare structurally with exact float equality; the failure message shows the first differing JSON path and both values. `png`: decode both images and compare the pixel arrays exactly (the embedded metadata is ignored); needs numpy and matplotlib, imported only when such an entry runs. An entry may carry `floatTolerance` (relative, for `json` only) but only with a `toleranceReason`; none of the planned entries uses it (see D4 and open question 2).

**D3. Tiers and triggers.** `pr` entries run in a fast job (target under 2 minutes including `pip install`, budget `timeout-minutes: 10`) on pull requests whose changed paths match the union of `inputs` and `outputs` of `pr` entries plus the checker, the register and the workflow (research outputs are not among them), and nightly (spec requirement "The research results are regenerated in CI on a defined schedule"). `slow` entries run in a second job, nightly (`cron: '47 2 * * *'`), on `workflow_dispatch`, with the label `run-regenerate-gate`, and on pull requests that change the research outputs, `experiments/sprint_beacon_signal.py` or the register. A pull request that changes only the simulator internals (`indooro_sim/**`) does not pay the 11 minutes; the nightly run finds the drift and the failure message names the commit range by listing `git log --since` of the inputs (informational). Alternative: run the slow job on every `tools/sim-lab/**` change. Rejected for cost (every simlab PR plus 11 minutes, `timeout-minutes: 25` budget; runner speed is unmeasured, task 6.3 measures it). The job decides "needed or not" in a first step from `git diff --name-only` against the base, so there is no third-party paths action. `timeout-minutes: 25` for the slow job.

Why not cut the runtime instead: the script has `--quick` (3 seeds instead of 10) but the committed file is the full run; a second committed quick output would double the surface. Changing the script's work is outside this change (open question 3).

**D4. Non-determinism, handled in this order.**
1. *Pinned environment.* The checker compares the installed versions of numpy, scipy, matplotlib and pandas with `tools/sim-lab/constraints.txt` before it runs a Python generator. A mismatch exits 2 with "environment not pinned: numpy 2.6.0 != 2.5.5" and never reports a diff, so an unpinned machine cannot produce a false failure or a false pass. The existing golden digest tests in `tools/sim-lab/tests/test_recording.py` fail on non-pinned numpy for the same reason (`constraints.txt` comment); the CI installs with `-c tools/sim-lab/constraints.txt` like every other simlab job.
2. *No wall-clock content.* The checker compares only listed output files. The research script prints `duration_seconds` to stdout only; the JSON has no timestamp (verified: top-level keys `label`, `seed`, `params`, `E1`..`E4`). If an output ever gains a timestamp or absolute path, the register entry must list a `normalise` rule (regex replaced by a fixed token, named in the entry); none is planned.
3. *Floats.* Exact comparison first. Python's `json.dumps` writes the shortest repr, which is stable for equal doubles; cross-machine differences could still come from libm or BLAS paths inside scipy. Whether they occur is measured in task 6.3 (same job twice, and local against runner). Only if the measurement shows differences does an entry get `floatTolerance` with the measured maximum and a reason; no tolerance is guessed in advance.
4. *PNG.* Matplotlib output depends on freetype and font versions. Two local runs on the same machine are compared in task 1.4 (measured before the design is frozen: result in the PR). Decision rule written into the register: if the PNGs are equal across two runs locally and on the CI runner, they are compared by pixels; if only the CI runner differs from local, the five figures get tier `excluded` with the reason "freetype/font rendering differs between machines" and the JSON stays gated (the figures are drawn from the JSON numbers' sources; the JSON is the evidence).
5. *Different Python minor version.* CI uses 3.12; the committed refresh must be produced with the same version (task 6.1 regenerates on the CI runner through the slow job's artefact, not on a developer laptop).

**D5. Refresh of the stale research outputs.** The committed JSON and PNGs differ from the current simulator (proposal). The gate cannot be introduced green without a refresh, so the change contains one commit that regenerates exactly these six files with the pinned environment, taken from the artefact of the slow job (so the committed bytes are the CI bytes). `RESULTS.md` gets a dated note ("regenerated 2026-12-DD after EP-25 and EP-59; simulated") and the numbers of section 2 are re-read against the new JSON (task 6.2); `SPRINT-BEACON-RESULTS.md` is the German report that was handed in; it is not rewritten (open question 1), but `RESULTS.md` says which numbers moved. Both files already say that nothing in them was measured; that sentence stays and the figures keep the label `SIMULIERT (Modell, keine eigene Messung)`.

**D6. `covered` is checked, not trusted.** The checker verifies that the `coveredBy` file exists and contains `def <test_name>` (or the unittest method); renaming a test without updating the register fails (exit 2). It does not run these tests: they run in their own workflows. Alternative: run them again here. Rejected: duplicated minutes (families alone 40 s) and a second red check for one cause.

**D7. Completeness (exit 3).** For each directory in `roots`, `git ls-files` is listed and every file must match an `outputs[].committed`, or a `claims` glob of a `covered` or `excluded` entry, or an `ignore` glob of the register (for hand-written files such as READMEs, schemas, samples, with the reason in the register). A new generated file under a root that nobody claims fails, and the message tells which entry to add. Roots: `docs/engineering/research/beacon-signal`, `tools/sim-lab/benchmark/corpus`, `tools/sim-lab/storegen/fixtures`, `tools/sim-lab/studies/results`, `tools/sim-lab/docs/samples`. Not rooted: whole `tools/sim-lab` (too many hand-written files; open question 4).

**D8. Failure output.** One block per entry: `DIFF <id>: <committed path> differs from regenerated output`, the first difference, the regeneration command (`python3 -I scripts/ci/check_simulated_outputs.py --regenerate <id>`), and the reminder "this output is simulated; if the change is intended, commit the regenerated file in a reviewed commit". The checker never writes into the work tree except with `--regenerate`, which CI does not call (a unit test asserts the workflow file does not contain the flag).

**D9. Labels.** For `json` outputs the checker reads the committed and regenerated file and requires that a top-level `label` or `origin`, when present in the committed file, is unchanged and not `measured`. The register entry states `label: simulated` and `corpus-layouts` and `corpus-plans` keep the `SYNTHETISCH` wording of the layout names. The change adds no measured claim.

## Data shapes

```json
{
  "schema": "indooro-generated-outputs/1",
  "label": "simulated",
  "roots": ["docs/engineering/research/beacon-signal", "tools/sim-lab/benchmark/corpus"],
  "ignore": [{"glob": "tools/sim-lab/benchmark/corpus/README.md", "reason": "hand-written documentation"}],
  "entries": [
    {"id": "research-sim", "tier": "slow", "label": "simulated",
     "commands": [["python", "tools/sim-lab/experiments/sprint_beacon_signal.py", "--out", "{out}"]],
     "inputs": ["tools/sim-lab/indooro_sim/**", "tools/sim-lab/experiments/sprint_beacon_signal.py", "backend/indooro_server/src/main/resources/default-layout.json"],
     "outputs": [{"committed": "docs/engineering/research/beacon-signal/sprint_simulation_results.json", "generated": "sprint_simulation_results.json", "compare": "json"}],
     "runtimeSeconds": {"value": 657, "measured": "2026-12-07, 1 core"}}
  ]
}
```

Exit codes: 0 all compared entries equal, 1 at least one difference, 2 unusable (register invalid, command failed, environment not pinned, covering test missing), 3 unclaimed committed file under a root.

## Risks

- The slow job is expensive and can fail for reasons outside the change (runner variance). Mitigation: it is not a required check on PRs without research changes; failure of the nightly run is reported, not blocking merges. Open question 5 asks whether it should be required.
- A register can drift from reality like any list. Mitigated by D6 and D7, not eliminated: a generator in a new directory is only noticed if its directory is in `roots`.
- Refreshing the research outputs changes published numbers (simulated). The note in `RESULTS.md` says so; nothing is a measurement.

## Migration

None for the repository layout. After merge, the first nightly run is the baseline for the runtime figure in the register.

## Open questions for the team

1. The committed research results are stale (p1m -65 vs -66 dBm, EP-59 parameters, E1/E3/E4 numbers). Refresh them now (this change does it) and leave the delivered German sprint report `SPRINT-BEACON-RESULTS.md` as the 2026-12-05 snapshot, or update the report too (Mensch, it was handed in)?
2. Accept an exact-equality gate for floats and pixels, and fall back to `excluded` for figures only if the runner differs (D4), or allow tolerances from the start?
3. Is an 11-minute research run acceptable nightly, or should the script be sped up or reduced to a smaller committed result (a different change)?
4. Should the whole of `tools/sim-lab` become a claimed root (stricter, more register entries for hand-written files)?
5. Should the slow job become a required check once it has run green ten times?
