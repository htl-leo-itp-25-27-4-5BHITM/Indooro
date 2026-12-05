# Spatial store model

One written definition of "where can a customer walk" for every Indooro component (decision AD-4). The capability
is `spatial-store-model` (OpenSpec change `define-spatial-store-model`).

## The rule

The layout JSON (`gridSize`, `elements`, optional `boundary`) is the **only stored source**. Everything else,
that is walkable cells, the 4-neighbour graph, connected components, entrance cells, shelf access cells and
aisle segments, is derived deterministically by the rules of the capability. Nothing derived is stored in a
layout document, a database or an API response.

Frame: 1 layout unit = 1 m, origin top left, x right, y down, rotation in degrees clockwise on screen about the
element centre. Grid: `cols = floor(width)`, `rows = floor(height)`, cell `(i, j)` covers `[i, i+1) x [j, j+1)`,
node id `j * cols + i`.

## Files

| Path | Content |
|---|---|
| `vectors/*.json` | Conformance vectors (layout in, derived model out), schema `indooro-spatial-vectors/1` |
| `vectors/vectors.schema.json` | JSON Schema (draft 2020-12) of the vector files |
| `vectors/README.md` | What each vector file covers, how to add a case |
| `reference/spatial_model.py` | Reference implementation (Python standard library only): `derive(layout, params)`, `aisle_at(model, x, y)` |
| `reference/run_vectors.py` | Vector runner and schema validator (`--check`, `--case <id>`) |
| `reference/export_cases.py` | Writes `vectors/real-layouts.json` (reference-generated cases from real layouts) |
| `reference/compare_legacy.py` | Counts differing cells between the reference and the legacy iOS and Java rules |
| `reference/test_spatial_model.py` | Unit tests (one per spec scenario) |
| `DIVERGENCES.md` | How each existing implementation differs and which change adopts the rule |

## Output shape (`expected` of a vector case)

Only integers, strings, booleans and null (no floating-point numbers), so cross-language comparison is exact.

| Field | Shape |
|---|---|
| `grid` | `{cols, rows, cellSize}` (`cellSize` is 1; `cols` and `rows` are 0 for a grid without cells) |
| `blockedRows` | `rows` strings of `cols` characters, `#` not walkable (blocked or outside the outline), `.` walkable |
| `components` | `[{id, size, firstCell [x,y]}]`, ids `k0, k1, ...` by first cell in row-major order |
| `entrances` | `[{index, cell [x,y] or null, componentId or null}]`, `index` = position in `elements` |
| `targets` | `[{index, reachable, accessCell [x,y] or null, accessComponentId or null, candidateCount}]` |
| `aisles` | `[{id, orientation, cellCount, minWidth, maxWidth, componentId, runs [[y,x0,x1]]}]`, ordered by the first cell in row-major order |
| `aisleAt` (optional) | `[{point [cellX, cellY], aisleId or null}]`: probes of `aisle_at` at the centre of the given cell |

An implementation passes only if all cases of all files pass. A change to a rule changes vectors, reference and
every adopted implementation together.

## Commands (repository root)

```bash
python3 -I -m unittest discover -s spatial/reference -p 'test_*.py' -v
python3 -I spatial/reference/run_vectors.py --check
python3 -I spatial/reference/export_cases.py && git diff --exit-code -- spatial/vectors/real-layouts.json
python3 -I spatial/reference/compare_legacy.py
```

CI: `.github/workflows/spatial-model.yaml` runs these on pull requests. Swift, Java, TypeScript and Python adopters
add their own runner over the same files in their adoption change.
