## Context

The editor holds a `LayoutDocument` (`gridSize`, `elements`; `admin-ui/src/editor/model.ts`) and shows derived
overlays computed on the fly (coverage: `coverage.ts`, `coverage.worker.ts`, `useCoverageOverlay.ts`,
`coverageView.ts`, `CoveragePanel.tsx`). EP-12 adds the same shape for reachability and a TypeScript derivation of
the EP-02 spatial model (walkable mask, components, entrance cells, shelf access cells). The app's router is
`IndoorGraph.shortestRoute` (Swift). The preview must not invent a rule; it reuses EP-02 for "what is walkable" and
copies the app's search rule for "which path".

Facts checked in code:

- Graph: node id `y * cols + x`, node centre `(x + 0.5, y + 0.5)`, edges to right and down neighbours, cost 1.0
  (`IndoorGraphBuilder.fromLayout`). Adjacency order of a node follows edge creation: up, left, right, down.
- Search: states `(node, direction)`, direction 0 at start, sectors 1..8 from `atan2(dy, dx)` in 45 degree steps;
  for the 4-neighbour grid: right 1, down 3, left 5, up 7. A change of direction (when the previous direction is not
  0) adds `turnPenalty` (default 1.5). Heuristic: Euclidean distance between node centres. Open list order: f, then g,
  then node id, then direction. A state is closed when popped; a neighbour is updated only on a strictly smaller
  tentative cost.
- Endpoints: `nearestNode` (squared distance to node centres, ties within 1e-6 go to the smaller node id), no
  distance limit. Start and end on the same node give a route without edges, which `makeRoute` treats as no route.
- Costs are `Float` (32 bit); all costs here are multiples of 0.5 and small, so they are exact; the heuristic is a
  float square root of an integer.

## Goals / Non-Goals

Goals:

- Show the route the app's search would produce between two points on the draft, its length and turns, or an
  explicit no-route state.
- Show which targets cannot be reached from the chosen start.
- Work for every layout the editor opens (limits as EP-12), without blocking the UI.

Non-goals: see proposal "NOT in this change". The preview does not claim to equal what a phone shows today (open
question 1) and never writes to the document.

## Decisions

### 1. Pure module on an abstract grid, adapter to EP-12

`routePreview.ts` is pure (no React, no DOM) and works on an interface it defines:

```ts
interface RouteGrid {
  cols: number; rows: number;
  walkable(x: number, y: number): boolean;            // inside outline and not blocked (EP-02)
  entranceCells: Array<{ elementId: ElementId; cell: [number, number] | null }>;
  targets: Array<{ elementId: ElementId; label: string; accessCell: [number, number] | null }>;
}
```

A small adapter `gridFromDocument(doc)` builds it from EP-12's derivation. Alternative: call EP-12 internals
directly. Rejected: the exact EP-12 export names are not known at planning time, so one adapter file absorbs
the difference (task 0.3).

### 2. Same search rule as the app, written down once

Function `findRoute(grid, startCell, endCell, options)` implements the rule above literally: states
`(node, direction)`, `turnPenalty` 1.5 (constant `ROUTE_TURN_PENALTY_M`, comment names the Swift source), neighbour
order up, left, right, down, open list order (f, g, node, direction), `Math.fround` on heuristic and sums to
mirror `Float`. Result:

```ts
type RouteResult =
  | { status: "route"; cells: Array<[number, number]>; lengthM: number; turns: number; cost: number }
  | { status: "same-cell" }
  | { status: "no-route" }
```

`lengthM` is `cells.length - 1`; `turns` counts direction changes; `cost` is `lengthM + 1.5 * turns`. Alternative:
BFS shortest path without turn penalty. Rejected: it would draw routes the app does not take (zig-zag in open areas).
Alternative: port Dijkstra from the beacon planner. Rejected: different rule.

### 3. Endpoints

`RouteEndpoint = { kind: "entrance", elementId } | { kind: "target", elementId } | { kind: "point", x, y }`.

- entrance: the EP-02 entrance cell (null means no cell: message "Der Eingang liegt nicht auf begehbarer Fläche").
- target: the EP-02 access cell of the element (null: "Kein begehbarer Zugang zu diesem Element").
- point: nearest walkable cell centre by the app's rule (ties to smaller node id), accepted only within 2.0 m
  (EP-02 `entranceSnapMaxMeters`); farther gives "Kein begehbarer Bereich in der Nähe". This limit is an editor
  decision (the app has none) so that a click far out in a wall area does not draw a route from somewhere else.

The default start is the entrance only when there is exactly one (as the spec requires); with several entrances or none the operator
chooses (EP-02 allows several or none). Alternative: only click-to-pick. Rejected: not usable by keyboard. The panel
therefore offers selects (entrance, targets listed by label) and, additionally, a pick-on-canvas mode.

### 4. Unreachable targets

Flood fill (4-neighbour) from the start cell gives a visited set. A target is unreachable when its access cell is
null or not visited. Listed with label and layout code, marked on the canvas with a dashed outline and the text
"nicht erreichbar" in the list. This is "unreachable from this start". The entrance-based findings with severity
stay EP-12's; a target that is unreachable from the entrance appears in both, with the same cell rule. Targets are
the EP-02 target elements (blocking shelf, or blocking non-wall element with a category).

### 5. Invalidation and limits

State: `endpoints` (two, in the hook), the current document elements (including the drag preview, like coverage).
The route result is computed by `useRoutePreview(gridSize, elements, endpoints, enabled)` and carries the input key
it was computed for; the layer renders only when `result.key === currentKey`, otherwise shows "wird berechnet".
The route module (`routePreview.ts`) is loaded with a dynamic import on first use of the preview, so that it stays out of the shared editor chunk (bundle gate D-14). Worker above 5000 walkable cells (same constant as `COVERAGE_WORKER_THRESHOLD`), at most one request in flight,
stale replies dropped, same pattern as `useCoverageOverlay.ts`. Above the EP-12 cell limit: "Route nicht berechnet"
(never "kein Weg"). When an endpoint element no longer exists, the endpoint is cleared and the panel says so.

### 6. Presentation

SVG layer inside the existing canvas `<svg>` (the way `CoverageLayer` is mounted): path as polyline through cell
centres, solid stroke plus start marker "A" and end marker "B" (letters, not only colour), unreachable targets
dashed outline. Toggle "Routenvorschau" in the left panel (off by default, not stored). Panel text, German:

- route: "Weg: 23 m, 4 Abbiegungen"
- same cell: "Start und Ziel liegen in derselben Zelle."
- no route: "Kein Weg zwischen A und B. Prüfen Sie, ob Regale oder Wände den Gang schließen."
- error: "Routenvorschau nicht verfügbar."

The panel has `aria-live="polite"` for the result line. Layer is hidden in `mode === "legacy"`.

### 7. Fixture and parity

`fixtures/route-preview-vectors.json`: `{ schema: "indooro-route-preview-vectors/1", turnPenaltyM: 1.5, cases: [...] }`
with `layout` (`gridSize`, `elements`), `start`, `end` (cells), and expected `status`, `lengthM`, `turns`, `cost` and
`path` only when the minimum-cost path is unique. Cases: open room straight line, open room diagonal (turn penalty
picks one turn), detour around a wall, gap of one cell, fully enclosed target, same cell, start on blocked cell,
tie case (equal cost, `path` omitted). TS test checks the numbers; the optional Swift test (Lokal) feeds the
same layouts to `IndoorGraphBuilder.fromLayout` and `shortestRoute` and compares cost and path including the tie
cases. A mismatch there means the TypeScript order rules are corrected, not the Swift code.

## Risks / Trade-offs

- App differs today: shelf centre snapping instead of access cell (open question 1). Mitigation: label in the panel
  "Regeln wie in der App; Ziel ist die Zugangszelle des Regals" and parity task. Never states "so läuft die App".
- Float rounding in tie cases. Mitigation: `Math.fround` and the Swift parity task.
- Large layouts: worker and limit as above.
- Merge conflicts in `LayoutEditor.tsx` with four other changes. Mitigation: lane `editor`, one import and one JSX
  line.

## Migration

None. No data, API or stored state. Rollback: revert the commit.

## Open Questions (for the team)

1. The app currently routes to the nearest free node of the shelf centre (`stop.mapPoint` in
   `NavigationSessionCore.makeRoute`); EP-04 plans the switch to the EP-02 access cell. Should the preview show the
   access cell rule from the start (planned behaviour) or wait for EP-04? This plan shows the access cell.
2. Is the 2.0 m snap limit for clicked points acceptable, or should clicks on blocked cells snap without limit like
   the app?
3. Should the preview later also show the route of an existing product (layout code to shelf) from the catalogue?
   Not planned here.
