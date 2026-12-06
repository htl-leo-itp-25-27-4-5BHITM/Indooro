## 0. Preconditions

- [x] 0.1 Confirm `add-layout-reachability-validation` (EP-12) is merged: `ls admin-ui/src/editor/` lists `reachability.ts`, `reachability.worker.ts`, `useReachability.ts`, `ReachabilityPanel.tsx`. If not, stop; do not re-implement the blocking rule here.
- [x] 0.2 Record the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run lint && npm run typecheck` pass; note the result in the PR description.
- [x] 0.3 Read EP-12's real exports (walkable mask, components, entrance cells, access cells, cell limit). Adapt the `RouteGrid` interface and `gridFromDocument` of design decision 1 to them; change this change's design text, not EP-12.
- [x] 0.4 Re-read `IndoorGraph.swift` (`shortestRoute`, `nearestNode`, `directionSector`, `IndoorGraphBuilder.fromLayout` edge order) and `StabilizedNavigationConfig.swift` (`defaultTurnPenaltyMeters`). If the rule differs from design decision 2, correct design and spec first and say so in the PR.
- [x] 0.5 Create branch `eng/add-editor-route-preview` from `eng/integration`; check that no other open change edits `LayoutEditor.tsx` at the same time (lane `editor`), else rebase on it first.

## 1. Fixture and tests first

- [x] 1.1 Write `admin-ui/src/editor/fixtures/route-preview-vectors.json` (design decision 7) with at least 8 hand-derived cases; derive each expected length, turns and cost by hand and write the derivation in a `description` field. Add `path` only where the minimum-cost path is unique.
- [x] 1.2 Write `admin-ui/src/editor/routePreview.test.ts` (flat file; the `npm test` glob is `src/editor/*.test.ts`): fixture cases, same result with reversed `elements`, endpoint resolution (entrance, target access cell, clicked point incl. 2.0 m limit and tie to smaller node id), unreachable list, same-cell, null cells. Expected to fail until section 2.
- [x] 1.3 Write `admin-ui/src/editor/routePreviewView.test.ts` for the German texts and SVG path data (design decision 6). Expected to fail until section 3.

## 2. Pure module

- [x] 2.1 `admin-ui/src/editor/routePreview.ts`: `RouteGrid`, `gridFromDocument`, `resolveEndpoint`, `findRoute` (A* over (node, direction), neighbour order up, left, right, down, order f, g, node, direction, `Math.fround`), `unreachableTargets` (flood fill). Constant `ROUTE_TURN_PENALTY_M = 1.5` with a comment naming `RouteStabilityConfig.defaultTurnPenaltyMeters`.
- [x] 2.2 Make `routePreview.test.ts` green: `cd admin-ui && node --import tsx --test src/editor/routePreview.test.ts`.
- [x] 2.3 Measure the worst case on a 1000 x 1000 open grid in a local script (not committed) and set the main-thread/worker threshold and the limit text accordingly; record the time in the PR.

## 3. Worker, hook, view helpers

- [x] 3.1 `routePreview.worker.ts` and `useRoutePreview.ts` following `coverage.worker.ts` and `useCoverageOverlay.ts` (one request in flight, stale replies dropped, result carries its input key, worker failure gives "Routenvorschau nicht verfügbar").
- [x] 3.2 `routePreviewView.ts` (pure): result line, no-route text, same-cell text, path points for the SVG, label list. Make `routePreviewView.test.ts` green.

## 4. Editor integration

- [x] 4.1 `RoutePreviewPanel.tsx`: toggle "Routenvorschau", selects for start and end (entrances, targets by label and layout code), button "Punkt im Plan wählen" for canvas picking, result line with `aria-live="polite"`, unreachable list, clear button.
- [x] 4.2 `RoutePreviewLayer` (same file or beside it): path polyline, markers "A" and "B" with letters, dashed outlines for unreachable targets; mount in `LayoutEditor.tsx` next to `CoverageLayer` (one import, one JSX line each for panel and layer); hidden when `mode === "legacy"`; picking uses the viewport transform and never starts a drag or changes the selection.
- [x] 4.3 Styles in `LayoutEditor.css` using existing tokens (check dark mode as in commit 43c2b33e); pattern plus text, not colour only.
- [x] 4.4 Clear an endpoint when its element id disappears from the document (message in the panel).

## 5. Browser tests

- [x] 5.1 `admin-ui/tests/browser/editor-route-preview.spec.ts` (new name: `editor-route.spec.ts` already tests the URL route cutover): enable preview, choose entrance and a shelf, see path and length text; close an aisle by moving a shelf, see "Kein Weg zwischen A und B"; unreachable list; keyboard-only selection; axe check as in `editor-accessibility.spec.ts`; legacy mode has no panel.
- [x] 5.2 Run `cd admin-ui && npm run test:browser`; update visual baselines only through the documented workflow if screenshots change.
- [ ] 5.3 (Mensch: Baselines prüfen) Die fünf Visual-Tests `layout-editor` (390, 768, 1440, dark 390, dark 1440) weichen in der Cloud von den Baselines ab, schon vor dieser Änderung (Fonts/Layout der Cloud-Umgebung). Die neue Route-Vorschau-Karte im linken Panel verändert das Bild zusätzlich; Baselines nicht regeneriert, bitte lokal prüfen und über den dokumentierten Workflow aktualisieren.

## 6. Optional parity with the app

- [ ] 6.1 (Lokal: macOS/Xcode) Add a Swift test in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Tests/IndooroNavigationTests` that loads `route-preview-vectors.json`, builds the graph with `IndoorGraphBuilder.fromLayout`, runs `shortestRoute(fromNodeID:toNodeID:)` with turn penalty 1.5 and compares cost and path including the tie case. On a mismatch correct the TypeScript order rules and the fixture, not the Swift code. Not needed for merge; record the result in the PR or leave the task open.

## 7. Verification

- [x] 7.1 `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run test:browser`.
- [x] 7.2 `npx -y @fission-ai/openspec@1.3.1 validate add-editor-route-preview --strict` and `validate --all --strict`.
- [ ] 7.3 (Mensch) Operator look at three real or demo layouts: is the drawn route what a person would walk? Note surprises for EP-04.
- [x] 7.4 Tick completed checkboxes, write the status note (open questions answered, measured worst-case time) and push on branch `eng/add-editor-route-preview`.
