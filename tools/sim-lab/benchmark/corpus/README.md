# Benchmark corpus: layouts and beacon plans

Everything here is **synthetic** (generated layouts, planner output); nothing is measured and none of it is a real store.
The corpus manifest is `../corpus.json`; its hash covers the manifest and every file below. The files are committed and
never regenerated silently: the corpus builder does not exist, regenerate only with the commands below and bump
`corpusVersion` and re-baseline in the same reviewed commit.

## Layouts (`layouts/`)

Generated with `simlab layoutgen` (deterministic; see `docs/BENCHMARK.md`). Geometry is on the 1 m raster of the spatial
model, so the aisle width is floored to whole metres (`gen-b` asks for 1.6 m and gets 1 m).

```bash
simlab layoutgen --seed 9001 --aisles 6 --aisle-width-m 2   --shelf-depth-m 3-5 --cross-aisles 1 --size 44x52 --name gen-a --out benchmark/corpus/layouts/gen-a.json
simlab layoutgen --seed 9002 --aisles 7 --aisle-width-m 1.6 --shelf-depth-m 3-5 --cross-aisles 2 --size 42x50 --name gen-b --out benchmark/corpus/layouts/gen-b.json
simlab layoutgen --seed 9003 --aisles 4 --aisle-width-m 2   --shelf-depth-m 3-5 --cross-aisles 0 --size 32x44 --name gen-c --out benchmark/corpus/layouts/gen-c.json
```

`gen-a`, `gen-b` and `gen-c` are used only by the `scoring` suite (`scoringOnly`); `demo-supermarket` and `testroom`
(built-in layouts of the simulator) are used by `smoke` and `tuning`.

## Beacon plans (`plans/`)

Planner output (`scripts/beacon-planner/plan.py`, standard library only, deterministic), copied as
`<layout>-planner.csv`. `demo-supermarket` and `testroom` use the scenario's own plan (`beacons.plan: auto`).

```bash
for l in gen-a gen-b gen-c; do
  python3 -I scripts/beacon-planner/plan.py tools/sim-lab/benchmark/corpus/layouts/$l.json --out /tmp/plan-$l
  cp /tmp/plan-$l/beacons-plan.csv tools/sim-lab/benchmark/corpus/plans/$l-planner.csv
done
```

Run from the repository root; `simlab` from the `tools/sim-lab` directory with the package installed.

## Store families (`layouts/fam-*`, `families/`, `plans/fam-*-default.csv`)

Eight generated stores of the suite `store-families` (EP-83): layout `layouts/fam-<archetype>-s<seed>.json`, its generator
manifest `layouts/fam-<archetype>-s<seed>.storegen.json` (origin `synthetic`), the beacon plan
`plans/fam-<archetype>-s<seed>-default.csv` and the family manifest `families/store-families-v1.json` (selection, skipped
seeds with reason, distances, planner result per store, sha256 of every file). Synthetic: generated, not measured, no real store.

```bash
# from the repository root, simlab from tools/sim-lab; the exact command is also stored in the family manifest
simlab benchmark corpus build-families --out tools/sim-lab/benchmark/corpus --archetype convenience --archetype discounter \
  --archetype supermarket --archetype large-store --archetype island-market --count 8 --base-seed 8001 --min-distance 0.12 \
  --max-tries 500 --min-applicable 11
simlab benchmark corpus verify-families      # regenerates in memory, exit 5 on any differing byte
```

- Existing files are never overwritten without `--force`. A rebuild changes the corpus hash: bump `corpusVersion`, record a
  baseline revision (`simlab benchmark baseline`) and say so in `BASELINE.md`, in the same reviewed commit.
- Plans: `python3 -I scripts/beacon-planner/plan.py <layout> --out <dir>` with the planner defaults (target 0.95, max 200 beacons,
  HDOP 2.5); `beacons-plan.csv` is copied as `<layout>-default.csv`. Planner version: git blob hash of `plan.py`
  `59543045fc082dc663d033866c28a2c213136254` (also in the family manifest). Exit 2 (target not reached) is accepted and recorded as `planTargetReached: false`.
- Scenario applicability: `build-families` generates every (layout, scenario) with the nominal world and seed 1. A failure needs an
  entry `excludeScenarios` (reason `NO_CROSS_AISLE`, `FEWER_THAN_TWO_AISLES` or `NOT_GENERATABLE`, plus a note) of the layout in
  `corpus.json`; the build names every unexplained failure and prints the entry to add. At least 11 of 13 scenarios must apply.
- Seeds 8001 and up (generation) are disjoint from the simulation seeds 1 to 10 (tuning) and 1001 to 1010 (scoring, families) and from
  the `layoutgen` seeds 9001 to 9003.
