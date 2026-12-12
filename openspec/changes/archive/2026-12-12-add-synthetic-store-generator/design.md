## Context

Verified state (worktree base `eng/integration`):

- `tools/sim-lab/` contains the prototype package `indooro_sim` (`signal.py`, `layout.py`, `walker.py`, `estimators.py`, `metrics.py`) and `experiments/`. `add-simulation-lab-core` (EP-08, not merged) turns it into a package with `spatial.py` (derivation by the rules of `spatial-store-model`), `rng.py` (`stream(seed, name, *key)` with `STREAM_ID` table including `layout=7`, `element=8`), `cli.py`, `scenarios/`, `tests/` and `.github/workflows/sim-lab.yaml`.
- `spatial/reference/spatial_model.py` exists on `eng/integration` (EP-02 merged): `derive(layout, params)` and `aisle_at(model, x, y)`; non-blocking types `beacon`, `entrance`, `anchor`, `poi`; a blocking element of type `shelf` is a target; aisle rule with `aisleReach` 3 (a cell belongs to a vertical or horizontal aisle only when the first blocked or outside cells on both sides are at most 3 cells away and at least one is a blocked cell); aisle id `V<x>_<y>` or `H<x>_<y>`; optional `boundary` polygon.
- Layout JSON shape (verified in `default-layout.json` and `layout-synthetic-testraum.json`): `shopName`, `gridSize {width, height}`, `exportDate`, `elements[]` with `id`, `type`, `x`, `y`, `width`, `height`, `label`, `color`, and for shelves `category` (`<dept>/<section>`) and `meter`. The demo market has 48 `shelf` (nine different footprints from 2 x 6 to 9 x 3 m, so no uniform block size), 6 `checkout` (two of 3 x 6 m, four of 2 x 2 m), 1 `entrance` (11 x 7 m at the lower left); the derived aisles have widths 1 to 5 m (verified with `spatial/reference/spatial_model.py`).
- Backend document rules (`LayoutDocumentValidator`): at most 1 MiB, at most 5000 elements, element ids positive safe integers (published layouts, `validateMobileElementIds`), shelf `category` matches `[1-9]\d{0,3}/[1-9]\d{0,2}` and is unique, `meter`, if present, equals the section number, `layoutCode` (optional) must start with the category.
- EP-09 design D5 defines `simlab layoutgen` (aisles, aisle width, shelf depth, cross aisles, size) and three corpus layouts. Its geometry allows fractional aisle widths (`gen-b` uses 1.6 m), which the 1 m rasterisation of the spatial model turns into 1 or 2 cells depending on position.
- The Swift client does not read `boundary` (search under `swift/`: only an unrelated match in `SettingsSheet.swift`), so a non-rectangular outline would be walkable in the app and blocked in the model. That is why this change generates rectangular grids only.

## Goals / Non-Goals

Goals:
- Many valid, structurally different, plausible supermarket layouts from a seed and a small archetype file, usable as held-out scoring layouts, sensitivity-study layouts and plan-evaluation inputs.
- A measurable notion of "structurally different" so that a family is distinct by construction, not by eye.
- Honest labelling: synthetic, plausible in structure, not measured from any real store.

Non-Goals:
- Beacon plans, catalogues, products, backend seeding (EP-72), editor import.
- Replacing or editing EP-09's `layoutgen` and corpus (follow-up).
- Non-rectangular outlines, rotated elements, fractional geometry, multi floor.
- Claiming that a store class is representative of a real chain or market.

## Decisions

### D1 Module and data layout
`tools/sim-lab/indooro_sim/storegen/{archetype,build,validate,fingerprint,family,cli}.py`; data `tools/sim-lab/storegen/archetypes/<id>.json`, `schema/indooro-storegen-archetype-1.schema.json`, `schema/indooro-storegen-manifest-1.schema.json`, `schema/indooro-storegen-family-1.schema.json`, `schema/samples/{valid,invalid}/`, `fixtures/<archetype>-seed1.layout.json` and `.storegen.json`. Pure Python, standard library plus `numpy` (already a dependency of EP-08) only where `rng.stream` needs it. No new dependency. Package data entries added to `pyproject.toml` only if EP-08 lists data files explicitly.

### D2 Archetype file `indooro-storegen-archetype/1`
JSON, unknown keys are errors, all geometry integers in metres (grid unit = 1 m, AD-4):
```
{ "schema": "indooro-storegen-archetype/1", "id": "supermarket", "description": "...",
  "origin": "assumption" | "demo-layout",
  "pattern": "parallel" | "grid" | "islands",
  "orientation": "vertical" | "horizontal" | "either",
  "size": {"widthM": [lo, hi], "heightM": [lo, hi]},
  "aisleWidthM": [2, 3],            // allowed values, subset of {2, 3}
  "crossAisleWidthM": [2, 3],
  "blockDepthM": [2, 3],            // across the aisle
  "blockLengthM": [lo, hi],         // along the aisle, between cross aisles
  "crossAisles": [lo, hi],
  "frontZoneDepthM": [lo, hi],      // free band with entrance and checkouts
  "backZoneDepthM": [lo, hi],
  "entrance": {"widthM": [lo, hi], "depthM": [lo, hi], "position": ["left","centre","right"]},
  "checkouts": {"count": [lo, hi], "widthM": [2, 3], "depthM": [3, 6]},
  "wallShelving": {"probability": 0..1, "depthM": [1, 2]},
  "shelfCount": [lo, hi] }       // plausibility range checked on every candidate (E_RANGE); added during implementation
```
Aisle widths are limited to 2 and 3 m because the spatial model recognises an aisle cell only when both side distances are at most `aisleReach` (3). Checked with the reference implementation on parallel 3 m blocks: aisles of 2 and 3 m are recognised on every cell of the strip with `minWidth = maxWidth` equal to the width; a 4 m aisle is recognised on about half of its cells (the central columns), a 5 m aisle on about one fifth, and 6 m or more not at all (the only aisles left are the horizontal ones). Wider aisles would therefore be only partly segmented and could not be checked. Archetype defaults (all `assumption` except `supermarket`, whose size range contains the demo's 40 x 60 m and whose checkout count range contains its 6 checkouts and whose entrance range contains its 11 x 7 m; `origin: demo-layout` means only this, block depth and length, aisle width, cross aisle count and every other value stay assumptions and the archetype `description` says so):

| id | pattern | size W x H (m) | aisles (m) | block depth x length (m) | cross aisles | checkouts |
|---|---|---|---|---|---|---|
| `convenience` | parallel | 12-18 x 14-22 | 2 | 2 x 3-6 | 0-1 | 1-2 |
| `discounter` | parallel | 24-32 x 34-46 | 3 | 2 x 8-16 | 0-1 | 2-4 |
| `supermarket` | grid | 36-44 x 48-64 | 2 | 3 x 4-16 | 1-2 | 4-6 |
| `large-store` | grid | 56-72 x 64-84 | 2-3 | 2-3 x 6-16 | 2-3 | 8-12 |
| `island-market` | islands | 30-40 x 30-40 | 2-3 | 3 x 4-8 | 2-3 | 3-5 |

These are order-of-magnitude starting values, not data about any chain. The numbers are file content, so the team can change them without code changes; a change of a file changes its hash and therefore every manifest that used it.

### D3 Generation algorithm (deterministic)
Random streams: `rng.stream(seed, "layout", crc32("storegen/" + archetype_id))` for structure and `rng.stream(seed, "element", crc32("storegen/" + archetype_id))` for labels and category numbers (stream names `layout=7` and `element=8` are in the EP-08 table; the `storegen/` prefix keeps the key apart from the beacon-id keys that EP-08 uses with `element`). If the EP-08 stream table is not yet merged the implementer waits (precondition), no private generator is written.
1. Draw structure (all integers): orientation, pattern parameters, aisle width `a`, cross aisle width, block depth `d`, number of block columns `c` (derived from the size range), cross aisle count `k`, block lengths per segment, front zone depth `F`, back zone depth `B`, wall shelving yes/no and depth `w`.
2. Compute the grid: along the aisle axis `H = B + sum(segment lengths) + k * crossWidth + F`; across `W = 2 * wallDepth + c * d + (c + 1) * a` (wall shelving replaces the first and last aisle's outer wall side; without wall shelving the outer aisles stay as they are). If `(W, H)` is outside the archetype size range, adjust the last block length within its range, else redraw (up to 50 draws; then error `E_STOREGEN_NO_FIT`).
3. `parallel`: block columns span the body between back and front zone, cross aisles only count 0 or 1. `grid`: blocks are cut by `k` full-width cross aisles. `islands`: blocks are short (length range) and both the across gaps and the along gaps are aisles, giving an open grid of islands; no block touches a wall except wall shelving.
4. Place `entrance` in the front zone edge (position left, centre or right of the front edge, aligned to the grid), `checkout` elements in a row inside the front zone with 1 m free cell between checkouts (the entrance side stays free), all rows inside the grid. The front zone is open floor; no shelf is generated in it.
5. Emit elements in a fixed order (shelves in row-major order of their top-left cell, then checkouts left to right, then the entrance). Ids `9100000000 + n` (positive safe integers; the base differs from the testroom base 9000000000). Shelf `category` = `<500 + department>/<section>` with unique pairs, `meter` = section, `label` = `Regal <n>`, `color` constant per department. Departments follow the aisle index; sections count blocks along the aisle. No `layoutCode`, no `productPositions`.
6. `shopName` = `SYNTHETISCH <archetype> seed <seed> (keine Messung)`, `exportDate` = constant `2026-01-01T00:00:00.000Z` (no wall clock). Output via `json.dumps(indent=2, ensure_ascii=False)` with fixed key order and one trailing newline.

### D4 Validation (every candidate, no silent repair)
`validate.check(layout, archetype) -> list[Finding]`; `generate` redraws on any finding with severity `error`, at most 50 times in total across structure draws, then fails with the findings of the last attempt.
1. Geometry: all integers; every element inside the grid; no two blocking elements overlap (exact integer rectangles); entrance may touch the grid edge.
2. Spatial model (via `indooro_sim.spatial.derive`, which passes the shared vectors): exactly one component that contains the entrance cells and contains every walkable cell (no enclosed pocket); every shelf `reachable`; every shelf `accessCell` non-null.
3. Aisles: for each intended aisle (known from the construction: orientation, centre line, intended width) the derived aisle at the probe cell `aisle_at(midpoint of the aisle in its first block segment)` exists, has the intended orientation and `minWidth <= intended <= maxWidth`. The probe is placed in the middle of a block segment, away from intersections, where the model returns an aisle (prototype check: intersection cells may return none).
4. Backend document rules re-implemented in Python (`validate_backend_rules`): size at most 1 MiB, at most 5000 elements, ids positive and at most 9007199254740991, category regex and uniqueness, `meter` equals section. A test pins each rule to the Java line it mirrors (comments name `LayoutDocumentValidator` methods). Drift against the Java class is not detected automatically; see Open Questions.
5. Plausibility bounds from the archetype: shelf count, checkout count and sales area (walkable plus shelf cells) inside the declared ranges.
Findings carry a code (`E_OVERLAP`, `E_OUTSIDE_GRID`, `E_UNREACHABLE_SHELF`, `E_POCKET`, `E_AISLE_WIDTH`, `E_BACKEND_RULE`, `E_RANGE`) and a message; exit code 3 prints them.

### D5 Structural fingerprint and distance
`fingerprint.compute(model) -> dict` from the derived model only (never from the generator's own parameters, so it is also usable on the demo layout and on any other layout):
`walkableCells`, `shelfCount`, `verticalAisles`, `horizontalAisles`, `aisleWidthMean`, `aisleWidthMax`, `aisleLengthMean`, `aisleLengthMax`, `deadEndAisles` (aisles whose end cell has a blocked neighbour in the aisle direction), `meanEntranceToShelfSteps` and `maxEntranceToShelfSteps` (4-neighbour BFS from the entrance cells to each shelf access cell), `checkoutCount`, `aspectRatio`.
Distance: for features `f_i` with documented scale `s_i` (a fixed table in `fingerprint.py`, for counts the geometric mean of the archetype range ends, for lengths the grid diagonal) `d(a, b) = (1 / n) * sum(min(1, |f_i(a) - f_i(b)| / s_i))`, values in [0, 1]. The scale table is a documented choice, not data. `family` greedily accepts candidates in the order seed `base, base + 1, ...` (for several archetypes: for each seed all archetypes in the order given) whose distance to every accepted store is at least `--min-distance` (default 0.12, provisional: set by task 4.4 from the observed within-archetype and between-archetype distances and recorded in `STOREGEN.md`), stops at `--count` or after `--max-tries` (default 500, error `E_FAMILY_EXHAUSTED`). The family manifest lists accepted seeds, skipped seeds with the reason and the nearest accepted distance, the archetype hashes, and the full pairwise distance matrix.

### D6 Outputs
`simlab storegen generate --archetype ID|FILE --seed N --out DIR` writes `<id>-seed<N>.layout.json` and `<id>-seed<N>.storegen.json`. Manifest `indooro-storegen-manifest/1`: `schema`, `origin: "synthetic"`, `label: "SYNTHETIC store layout: generated, not measured, not a real store"`, `generator {name: "indooro-sim-lab/storegen", version}`, `archetype {id, sha256}`, `seed`, `resolved` (every drawn parameter), `layoutSha256`, `fingerprint`, `findings: []`, `draws` (number of redraws). No absolute path, no timestamp. `family` writes all layouts, manifests and `family-<id>.json`. `check FILE...` validates existing layout files (including the demo layout, with `--no-archetype`, for fingerprint and spatial checks only). `describe archetypes|limits|schema`.
Exit codes: 0 ok, 2 invalid input (archetype file, arguments), 3 generation or validation failure, 4 family exhausted.

### D7 Limits (also printed by `describe limits` and in `STOREGEN.md`)
Rectangular outline only; integer metre geometry only, so 1.6 m aisles and sub-metre shelf depths are not generated (EP-09's `gen-b` does); no pillars, no pallets or promotion stands, no coolers as a separate type (a cooler wall is a `shelf`), no rotated elements, no real department structure or product placement, no store-specific flow rules such as a forced path along all aisles; sizes and block lengths are order-of-magnitude assumptions; plausibility is structural only and has not been reviewed by a store operator (Open Questions). A generated store ranks estimators on shape variety; it never says how a real store behaves.

## Risks / Trade-offs

- Plausibility is asserted, not measured: five archetypes may still miss real store shapes. Mitigation: archetypes are data files; every output is labelled; a human review task is tagged `(Mensch: ...)`.
- Generator and aisle segmentation share the spatial model: a defect in `aisleReach` handling would affect generation checks and benchmark metrics alike. Mitigation: the aisle check compares the model's output with the construction (independent of the model), the fingerprint is computed on the model output, and the shared vectors guard the model itself.
- Distance weights are a design choice and the default threshold is provisional. Mitigation: threshold and scale table are recorded and tested for monotonic behaviour; family manifests expose the full matrix.
- Redraw loops hide bad archetypes: counted in `draws`, an archetype whose mean draws exceed 5 over 100 seeds fails a test.
- Overlap with EP-09 `layoutgen`: two generators exist. Mitigation: boundary stated; EP-09's stays the corpus tool until the team decides (Open Questions).

## Migration Plan

Additive. No existing file changes except one registration line in `cli.py`. Rollback: delete the module, data directory and the line. No data migration.

## Test Strategy

- Linux cloud (all): `pytest tools/sim-lab/tests/storegen`: schema samples, determinism (byte identity, seed change changes output, archetype id change changes output), per-archetype generation for seeds 1 to 200 with zero findings and mean draws at most 5, aisle width recovery, backend rule checks (including negative tests that break each rule), fingerprint units (identical layouts distance 0, symmetric, bounded, demo layout computable), family selection (distance threshold honoured, deterministic, exhaustion error), CLI exit codes, fixtures equal to regenerated output, no real names (a test scans outputs for a deny list of the demo shop name and chain terms).
- Consumer smoke on the committed fixtures: `python3 -I scripts/beacon-planner/plan.py <fixture> --out <tmp>` exits 0 for each (stdlib consumer of the layout format).
- macOS/Xcode and devices: not needed.

## Definition of Done

- `pytest tools/sim-lab/tests/storegen` green without network; fixtures regenerate identically.
- Five archetypes generate 200 seeds each without findings.
- A 12-store family across archetypes with the default threshold is produced twice with identical output.
- `docs/STOREGEN.md` lists archetype values with their origin class, the fingerprint features and the limits.
- `npx -y @fission-ai/openspec@1.3.1 validate add-synthetic-store-generator --strict` passes.

## Open Questions

- Which values per archetype are plausible? A store operator or the team should review the size and block ranges `(Mensch: plausibility review)`; non-blocking, all output is labelled synthetic.
- Does the team want generated families inside EP-09's scoring suite, or does `layoutgen` stay? Needs an agreement with the EP-09 owner; this change does not edit the corpus.
- Which default `--min-distance` is useful? Provisional, set from observed distances (task 4.4).
- Do non-rectangular outlines matter? The Swift client ignores `boundary`, so this needs an iOS decision first.
- Should the Python backend rules be generated from the Java validator or checked against shared vectors? Today they are a mirrored copy with a test per rule; a shared vector file would belong to the layout lane.
