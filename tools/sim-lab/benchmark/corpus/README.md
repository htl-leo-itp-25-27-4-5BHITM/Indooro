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
