# Synthetic store generator (`simlab storegen`)

**Every store produced here is synthetic: generated, not measured, not a real store.** `shopName` starts with
`SYNTHETISCH` and ends with `(keine Messung)`, the manifest says `origin: synthetic`, and every `generate` and `family`
run prints the label. No real chain, address or store id appears in any output.

Purpose: many valid, structurally different store layouts from a seed and a small archetype file, as held-out layouts for
benchmarks, sensitivity studies and plan evaluation. The generator uses only the existing layout format (`shelf`,
`checkout`, `entrance`, integer metres) and does not touch `simlab layoutgen` or any product code.

## Commands

```bash
simlab storegen generate --archetype supermarket --seed 7 --out DIR   # DIR/supermarket-seed7.{layout,storegen}.json
simlab storegen family --archetype supermarket --archetype discounter --count 6 --base-seed 100 \
       --min-distance 0.12 --max-tries 500 --out DIR                   # stores + family-<id>.json
simlab storegen check FILE... [--archetype ID|FILE | --no-archetype]   # findings (exit 3) and fingerprint
simlab storegen describe archetypes|limits|schema [--markdown]
```

Exit codes: 0 ok, 2 invalid input (archetype file, arguments), 3 generation or validation failure
(`E_STOREGEN_NO_FIT`, findings of `check`), 4 family exhausted (`E_FAMILY_EXHAUSTED`; nothing is written).
`--archetype` takes an id or the path of an archetype file. Output goes only into `--out`; the same input gives
byte-identical files. The family manifest is `family-<id>.json` (id = archetype id or `mixed`, count, base seed and a hash
of the request).

## Archetypes

Files `tools/sim-lab/storegen/archetypes/<id>.json` (schema `indooro-storegen-archetype/1`; the JSON Schema is in
`storegen/schema/`). All values are class `assumption`, except that `supermarket` has `origin: demo-layout`, which means
only: its size range contains the 40 x 60 m of `default-layout.json`, its checkout count range contains the 6 checkouts and
its entrance range the 11 x 7 m entrance. Everything else (aisle widths, block sizes, cross aisles, zones, wall shelving,
shelf count) is an assumption, in every archetype. Changing a file changes its hash and so every manifest that used it.

| id | origin | pattern | size W x H (m) | aisle (m) | block depth x length (m) | cross aisles | checkouts | shelves |
|---|---|---|---|---|---|---|---|---|
| `convenience` | assumption | parallel, vertical | 12-18 x 14-22 | 2 | 2 x 3-6 | 0-1 | 1-2 | 3-30 |
| `discounter` | assumption | parallel, vertical | 24-32 x 34-46 | 3 | 2 x 8-16 | 0-1 | 2-4 | 8-50 |
| `supermarket` | demo-layout | grid, either | 36-44 x 48-64 | 2 | 3 x 4-16 | 1-2 | 4-6 | 20-120 |
| `large-store` | assumption | grid, either | 56-72 x 64-84 | 2-3 | 2-3 x 6-16 | 2-3 | 8-12 | 40-260 |
| `island-market` | assumption | islands, either | 30-40 x 30-40 | 2-3 | 3 x 4-6 | 2-3 | 3-5 | 10-60 |

Aisle widths are limited to 2 and 3 m: the spatial model (`aisleReach` 3) recognises an aisle cell only when the first
blocked or outside cell on both sides is at most 3 cells away.

How a store is built: structure draw in an abstract frame (columns of shelf rows, aisle widths, cross aisles, back and
front zone, optional wall shelving, shelf pieces per row segment), checkout row and entrance in the front zone, then a
transpose for horizontal stores. Streams: `rng.stream(seed, "layout", "storegen/<id>")` and `"element"`. A candidate with
a finding is redrawn from the same stream (at most 50 draws in total) and never repaired.

## Validation

Findings: `E_OVERLAP`, `E_OUTSIDE_GRID`, `E_UNREACHABLE_SHELF`, `E_POCKET`, `E_AISLE_WIDTH`, `E_BACKEND_RULE`, `E_RANGE`.
Checks: integer geometry inside the grid and no overlap; the EP-02 model (`spatial.derive`): one component, every shelf
reachable with an access cell, entrance in that component; the EP-12 reachability rules re-implemented independently
(reference set from the entrance expanded by one cell, `SHELF_UNREACHABLE`, `CHECKOUT_NOT_CONNECTED`, isolated regions);
the intended aisles (orientation and width at a probe cell); the backend document rules
(`LayoutDocumentValidator`, a copy pinned to the backend by the parity check, see "Backend rules"); archetype ranges (size, shelf count, checkouts).

Aisle probe (task 2.5): vertical aisles are probed in the middle of the first row segment at the aisle's centre column,
cross aisles in the middle of the first block column at the cross aisle's centre row. On the first fixtures and the whole
200-seed batch the spatial model returns the intended aisle with the intended width at every probe; no pattern needed a
different probe rule.

## Backend rules

`validate_backend_rules` is a hand-written copy of the publish sequence of the backend `LayoutDocumentValidator`
(`validate`, `validateMobileElementIds`, `validatePublishedShelfRouting`, `validateAnchors`). It is pinned to the original
by `storegen/parity/layout-document-parity.json` (EP-94): shared cases with the expected verdict of both sides, run by
`LayoutDocumentParityTest` (Java) and `tests/storegen/test_layout_parity.py` (Python), and an inventory of the exact final
literal of every `throw badRequest(...)` in the Java source. A new, removed or reworded Java rejection fails the Python
run until it is registered. A difference between the copy and the backend must be a registered divergence; a registered
divergence that no longer diverges fails as stale. There is no skip mechanism. Details: `storegen/parity/README.md`.

| Id | What the copy does not mirror | Generator impact | Closes by |
|---|---|---|---|
| D-01 | `validateBeacon` (beaconId, uuid/major/minor, identityKey, text and int types, alias duplicates of one beacon: beaconId trimmed, beaconCode, identityKey) | none, no beacon elements | mirror when an archetype places beacons, or forbid the type |
| D-02 | `validateAnchors` (anchorId pattern, uniqueness) | none, no anchor elements | same as D-01 |
| D-03 | geometry inside `validate` (x, y, width, height, rotation, area inside the grid); `check()` covers it more strictly | none | add a backend-like geometry function, or compare `check(...)` |
| D-04 | 200-character limit of `beaconId` | none | rides with D-01 |

How to add a rule or a case: when the backend rule changes, edit the case (or add one at the boundary) and the
`javaMessages` entry in the fixture, then run both
`cd backend/indooro_server && ./mvnw -B test -Dtest=LayoutDocumentParityTest` and
`cd tools/sim-lab && python3 -m pytest tests/storegen/test_layout_parity.py`; make the copy follow the backend (the
backend is the reference) or register a divergence with reason, impact and closing step.

## Fingerprint and distance

Features (from the derived model only): `walkableCells`, `shelfCount`, `verticalAisles`, `horizontalAisles`,
`aisleWidthMean` (cell-weighted mean of (min+max)/2), `aisleWidthMax`, `aisleLengthMean`, `aisleLengthMax`,
`deadEndAisles` (an end row or column whose neighbours in the aisle direction are all blocked or outside),
`meanEntranceToShelfSteps`, `maxEntranceToShelfSteps` (4-neighbour BFS from the entrance cells to each shelf access cell),
`checkoutCount`, `aspectRatio` (long side / short side, so a transposed store is equal).
Distance: mean over the 13 features of `min(1, |a-b| / scale)`; scale table (a documented choice, not data):

| feature | scale | feature | scale |
|---|---|---|---|
| walkableCells | 2000 | deadEndAisles | 10 |
| shelfCount | 60 | meanEntranceToShelfSteps | 30 |
| verticalAisles, horizontalAisles | 30 | maxEntranceToShelfSteps | 60 |
| aisleWidthMean, aisleWidthMax | 1 | checkoutCount | 6 |
| aisleLengthMean | 20 | aspectRatio | 1 |
| aisleLengthMax | 40 | | |

### Choosing the default distance (provisional)

Computed from the generated synthetic stores themselves (100 seeds per archetype, seeds 1 to 100), not from any
field or store measurement: pairwise fingerprint distances between generated stores, quantiles 5 / 25 / 50 / 75 / 95 %.
They describe how much the generator varies, not how real stores differ:

| within archetype | 5 % | 25 % | 50 % | 75 % | 95 % |
|---|---|---|---|---|---|
| convenience | 0.066 | 0.114 | 0.158 | 0.187 | 0.228 |
| discounter | 0.067 | 0.130 | 0.174 | 0.213 | 0.266 |
| supermarket | 0.111 | 0.175 | 0.223 | 0.271 | 0.346 |
| large-store | 0.144 | 0.216 | 0.272 | 0.332 | 0.419 |
| island-market | 0.089 | 0.151 | 0.193 | 0.233 | 0.292 |
| between archetypes (first 30 seeds) | 0.263 | 0.362 | 0.472 | 0.644 | 0.771 |

The default `--min-distance` is **0.12**: it removes roughly the closest tenth of the pairs of one archetype and almost
never rejects a store of another archetype (smallest observed between-archetype distance 0.078, discounter vs
island-market). A generator setting, provisional until the team has seen families; the full matrix is in every family manifest.

## Limits (also `simlab storegen describe limits`)

- Plausible in structure only; not measured from any real store; not a real store.
- Rectangular outline only (the iOS client ignores `boundary`).
- Integer metre geometry only (no 1.6 m aisles, no sub-metre shelf depth, no rotation).
- Aisle widths 2 or 3 m only.
- Element types shelf, checkout and entrance only: no pillars, pallets, promotion stands, separate coolers, counters,
  catalogue, beacons.
- No real department structure or product placement, no store-specific flow rules.
- Sizes, block lengths and counts are order-of-magnitude assumptions.
- A generated store ranks estimators on shape variety; it never says how a real store behaves.

## Add an archetype

Copy an archetype file, change `id` and values, run `simlab storegen generate --archetype FILE --seed 1 --out DIR`
(validates against the schema first). Put the file in `storegen/archetypes/` to make it a catalogue id; then update the
tests that list the five ids (`ARCHETYPE_IDS` in `indooro_sim/storegen/archetype.py`) and add a fixture.
`shelfCount` is a plausibility range checked on every candidate; if it is too tight the generator redraws and the batch
test (mean draws at most 5) fails.

## Review status

Open: `(Mensch: store operator or team)` plausibility review of the five archetypes (task 4.8). No reviewer is named, so
the archetypes are unreviewed.
