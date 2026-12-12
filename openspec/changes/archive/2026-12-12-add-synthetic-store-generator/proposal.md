## Why

The benchmark and the sensitivity studies judge positioning strategies on a handful of store layouts. Today there are two real or hand-made layouts (`backend/indooro_server/src/main/resources/default-layout.json`, 40 x 60 m, 48 shelves, 6 checkouts, 1 entrance; `swift/indooro-EinkaeuferFinal/NavigationFixtures/synthetic/layout-synthetic-testraum.json`, 12 x 10 m) and, once `add-positioning-benchmark-harness` (EP-09) is merged, three layouts `gen-a`, `gen-b`, `gen-c` from `simlab layoutgen`. AD-6 requires that tuning and scoring use different layouts, and EP-09 itself says that a one-layout study is a sensitivity study only. Evidence for the gap (verified in the repository):

- The EP-09 generator (`add-positioning-benchmark-harness` design D5, task 2.1, spec "layoutgen") is one parametric family: rectangular aisle blocks with `--aisles`, `--aisle-width-m`, `--shelf-depth-m`, `--cross-aisles`, `--size`, and only the element types `shelf`, `checkout`, `entrance`. It has no store size classes, no front zone with a checkout row and a placed entrance, no per-store variation of block lengths, no wall shelving, no island layouts and no measure that says whether two generated stores differ in structure. "Structurally distinct" is a sentence in the spec, checked by eye.
- Every aisle of the three corpus layouts has the same orientation and the same block pattern, so a strategy that only works for long parallel aisles passes the scoring suite. The sensitivity studies (EP-26) and plan evaluation (EP-17) take layouts as input and inherit this narrowness.
- The AD-1 metric (correct aisle) depends on the aisle segmentation of the spatial model (`spatial/reference/spatial_model.py`, rule `aisleReach` 3). Store shapes that produce short aisles, dead ends, open islands or aisles wider than 3 m are exactly where aisle segmentation and aisle-based metrics are least tested, and no generator produces them on purpose.
- The Lab's older generators and walkers are hard-coded to one demo market (audit 02 section 1.5): "on another layout the walker would walk through shelves". EP-08 fixed the walkers (they use the derived spatial model); a source of many valid layouts is the missing counterpart.

## What Changes

- New module `tools/sim-lab/indooro_sim/storegen/` and CLI group `simlab storegen generate|family|check|describe`.
- Archetype files `tools/sim-lab/storegen/archetypes/*.json` (schema `indooro-storegen-archetype/1`, JSON Schema, valid and invalid samples): store size ranges, aisle pattern (`parallel`, `grid`, `islands`), aisle width set, shelf block depth and length ranges, cross aisle count, front zone depth, entrance position, checkout count, optional wall shelving. Five archetypes: `convenience`, `discounter`, `supermarket`, `large-store`, `island-market`. Only `supermarket` is anchored in a verified layout (the demo market); all other values are labelled `assumption`.
- Deterministic generator: `(archetype, seed)` gives byte-identical layout JSON (integer metre geometry, element types `shelf`, `checkout`, `entrance` only, unique shelf categories valid under `LayoutDocumentValidator`), plus a sidecar `*.storegen.json` (schema `indooro-storegen-manifest/1`) with generator version, archetype hash, seed, resolved parameters, structural fingerprint, validation results and `origin: synthetic`.
- Validation of every generated store with the spatial model of EP-02 (reachability of every shelf from the entrance, one component, intended aisle widths recovered, no overlap, inside the grid) and a Python re-check of the backend document rules. A candidate that fails is redrawn from the same seeded stream a bounded number of times; exhaustion is an error, never a silent fix.
- Structural fingerprint (feature vector derived from `spatial.derive`: walkable area, shelf count, aisle counts by orientation, aisle width and length statistics, dead-end aisle count, entrance-to-shelf path length statistics, checkout count) and a documented distance. `simlab storegen family` returns N stores of one or several archetypes whose pairwise distance is at least a threshold and writes a family manifest (`indooro-storegen-family/1`) that lists skipped seeds.
- Everything is labelled synthetic: `shopName` starts with `SYNTHETISCH`, no real chain, address or store id, manifest `origin: synthetic`, CLI banner, `describe limits` section "what a generated store cannot represent".
- Small committed fixtures (one per archetype) and tests; documentation `tools/sim-lab/docs/STOREGEN.md`.

## Capabilities

### New Capabilities
- `synthetic-store-generation`: archetype files, deterministic generation, validity under the spatial model and the backend document rules, structural fingerprint and family selection, labelling, command line.

### Modified Capabilities
- none. Layout format and spatial rules stay as in `store-layout-management` and `spatial-store-model`; recording format is untouched.

## Impact

- New files only: `tools/sim-lab/indooro_sim/storegen/*.py`, `tools/sim-lab/storegen/{archetypes,schema,fixtures}/**`, `tools/sim-lab/tests/storegen/*`, `tools/sim-lab/docs/STOREGEN.md`. One-line registration of the `storegen` command group in `tools/sim-lab/indooro_sim/cli.py` (file created by EP-08, shared with EP-09 and EP-26 which add their own groups). No workflow change: `.github/workflows/sim-lab.yaml` (EP-08) already runs `pytest tools/sim-lab/tests` for `tools/sim-lab/**`.
- Lane `simlab` (`tools/sim-lab/**`); one writing change at a time. Hard dependency EP-08 (package, `indooro_sim.spatial`, `indooro_sim.rng`, `cli.py`, `pyproject.toml`). Soft EP-09 (its `layoutgen` and corpus `corpus.json` are the first consumers) and EP-26, EP-17 (consume stores). Queue guess was "EP-08"; verified: EP-08 is enough to build and test, the benchmark wiring waits for EP-09.
- Cloud class 1 (Python on Linux, no network, no Swift).
- Boundaries to the neighbours:
  - EP-08 (`add-simulation-lab-core`): its "worlds" are radio parameter sets (`nominal`, `pessimistic`, `optimistic`) and scenarios. This change generates store layouts only and does not touch signal, walkers, scenarios, worlds or recordings.
  - EP-09 (`add-positioning-benchmark-harness`): owns `simlab layoutgen`, the three corpus layouts `gen-a/b/c`, `benchmark/corpus.json`. This change does not edit them and does not replace `layoutgen`; storegen is the richer, archetype-based generator. Moving corpus layouts to storegen output, or adding family layouts to the scoring suite, is a follow-up edit of EP-09's corpus (not in this change; see design, Open Questions).
  - EP-26 (`add-simulation-sensitivity-studies`) and EP-17: consume layouts; they may reference a family manifest. No edit of their files here.
  - EP-72 (`add-demo-store-seed`, queue idea, no change directory yet): a backend demo store with catalogue and beacons for demos and e2e. This change produces layout geometry for the simulator only: no catalogue, no beacons, no backend seeding, no database, no API.
  - EP-60 (beacon placement optimiser) and EP-59: they may use generated stores later.
- Not in the change: beacon plans for generated stores (planner `scripts/beacon-planner/plan.py` runs at corpus build time, EP-09), catalogue and product data, non-rectangular outline (`boundary`; the Swift client does not read it, verified by search), rotated elements, fractional coordinates, multi floors, real chain names or measured real store statistics, any product code, admin UI import of generated stores, any claim that a generated store represents a real one.
- Shared files that can conflict: `tools/sim-lab/indooro_sim/cli.py` (one registration line), `tools/sim-lab/pyproject.toml` (package data entry for `storegen/**` if EP-08 lists data files explicitly). No Flyway, no OpenAPI, no generated types.
