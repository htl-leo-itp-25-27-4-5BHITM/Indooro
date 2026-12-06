# Conformance vectors

Format `indooro-spatial-vectors/1`, described by `vectors.schema.json` and in `../README.md`. Each case holds a
`layout` and the `expected` derived model. Parameters of a file: `aisleReach` (3), `entranceSnapMaxMeters` (2.0).

| File | Topic |
|---|---|
| `grid-and-blocking.json` | Grid size and degenerate grids, blocking per element type, invalid and missing sizes, anchors over floor |
| `footprints.json` | Unrotated fractional and thin elements, rotated footprints (90, 45, 180 degrees), diagonal obstacle, exact edge contact, clipping, outline polygon, partial plans |
| `components-and-access.json` | Components, entrance snapping, targets by type and category, unreachable shelves, access cells, `accessAngle` sides and tie-breaks |
| `aisles.json` | Aisle segmentation, widths, stable ids, orientation ties, `aisleAt` probes |
| `reachability.json` | Own schema `indooro-reachability-vectors/1` (layout, target shelf ids, expected findings), consumed by `LayoutReachabilityAnalyzer` (Java) and `reachability.ts` (admin-ui), not by `run_vectors.py`; `rule` equals `readiness/reachability-rule.json` |
| `route-order.json` | Own format `indooro-route-order-vectors/1` (layout, request, expected route order), consumed by the Java `RouteOrderVectorTest`, not by `run_vectors.py`; `rule` equals `routing/route-order-rule.json` |
| `real-layouts.json` | Generated from `default-layout.json`, `store-layout-current.json` (layout member of the mobile response) and `spar-markt-layout.json` |

## Provenance

- `hand-derived`: the geometry and the cells, components, access cells or aisles named in the description were
  derived on paper from the specification before the reference ran. The fields the case is not about (for example
  `components` of an aisle case) were completed by the reference and reviewed. Hand-derived cases are never
  regenerated.
- `reference-generated`: written by `reference/export_cases.py` from a real layout file named in `source`. Only
  these cases are rewritten, only by the script, never by hand. The reviewed numbers (cells, components, entrance,
  aisles) are in the pull request.

## Adding a case

1. Write the layout and derive the expected values by hand from the specification.
2. Add the case to the matching file (`id` unique across all files, pattern `^[a-z0-9-]+$`); the description
   states the geometry and the derivation.
3. Run `python3 -I spatial/reference/run_vectors.py --case <id>`; if the reference disagrees, decide by the
   specification text which side is wrong and fix it.
4. Run the commands of `../README.md`.
