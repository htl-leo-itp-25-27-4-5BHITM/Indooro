## Why

Operators draw a layout but cannot see what route a shopper would get. Whether a shelf is reachable is only
answered per shelf and from the entrance (EP-12), never as "which way does the app walk from A to B, and how long
is it". Wrong wall or shelf placement shows up only on a phone after activation.

Evidence (verified in the code of this branch):

- `admin-ui/src/editor/LayoutEditor.tsx` renders the draft, the beacon coverage layer (`CoverageLayer`,
  `useCoverageOverlay`, `coverage.worker.ts`) and an inspector. No route or walkable-area layer exists.
- The app routes with `IndoorGraph.shortestRoute` in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/IndoorGraph.swift`:
  A* over (node, direction) states on the 4-neighbour 1 m grid, `turnPenalty` 1.5 m (`RouteStabilityConfig.defaultTurnPenaltyMeters`,
  `StabilizedNavigationConfig.swift`), deterministic tie-break on f, g, node id, direction, no route returns nil.
  `NavigationSessionCore.makeRoute` treats a route without edges as no route.
- Audit `docs/engineering/audit/03-backend-and-digitalization.md` section 6.1 hotspot 2 (invisible walkable area)
  and section 10 item 7 (entrance-to-shelf preview). `docs/engineering/ARCHITECTURE-DECISIONS.md` AD-4 (one spatial
  model, derived, never stored) and AD-11 (reachability belongs to stage ROUTABLE).
- EP-12 (`add-layout-reachability-validation`) adds findings and an overlay, but only entrance to shelf and
  without a drawn path or lengths. It also delivers the TypeScript derivation of the spatial model.

An earlier unreviewed draft on `eng/support-plan-drafts` was used as raw material. It assumed a "single entrance" and a
Playwright spec name that already exists (`tests/browser/editor-route.spec.ts` tests the URL route cutover); both
are corrected here.

## What Changes

- Editor-only, read-only route preview layer. The operator picks a start and an end (entrance, a shelf or other
  target element by its access cell, or a click on the floor); the editor draws the cell path, shows its length
  in metres and number of turns, and says clearly when there is no route.
- The preview uses the same routing rule as the app (4-neighbour grid, A* with turn penalty 1.5 m, same tie-break),
  on the walkable grid of the spatial model (EP-02 rules as implemented in EP-12's TypeScript derivation). It does
  not define a second blocking rule.
- Unreachable targets from the chosen start are listed and marked (shape and text, not colour only).
- The preview follows the draft including drag previews and is never stale: a result is shown only for the
  current elements and endpoints; deleted endpoint elements clear the endpoint with a message.
- Conformance fixture `admin-ui/src/editor/fixtures/route-preview-vectors.json`, so the TypeScript A* can be
  compared with the Swift one on macOS later.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-layout-management`: ADDED requirements for the editor route preview (the existing "Routing uses walkable
  areas" requirement is not changed; the preview reflects it).

## Impact

- Admin UI only, directory `admin-ui/src/editor/`: new `routePreview.ts`, `routePreview.worker.ts`,
  `useRoutePreview.ts`, `routePreviewView.ts`, `RoutePreviewPanel.tsx` (with the SVG layer) and their tests; small
  edits in `LayoutEditor.tsx` (mount the layer and panel) and `LayoutEditor.css`; fixture file; Playwright spec
  `admin-ui/tests/browser/editor-route-preview.spec.ts`.
- Dependency by EP id: hard EP-12 (TypeScript spatial derivation, worker pattern, limits; EP-12 itself depends on
  EP-02, merged). Soft EP-13 and EP-23 (they change draft geometry; the preview treats it as ordinary input).
  Soft EP-04 (app switches its route target from the shelf centre to the EP-02 access cell; see design, open
  question 1).
- Shared files that can conflict: `LayoutEditor.tsx`, `LayoutEditor.css` (EP-12, EP-13, EP-14, EP-16, EP-23). Lane
  `editor`; serialise with those. Rebase on whichever merges first; mount points are one import and one JSX line
  each to keep the diff small.
- Cloud class 1 (Linux: `npm test`, Playwright). One optional task `(Lokal: macOS/Xcode)` compares the fixture
  with the Swift router; it is not needed for merge.
- No API, no migration, no new dependency, no stored data. Estimated 600 to 800 changed lines including tests.
- NOT in this change: readiness, validation or release rules; findings (EP-12); proposals of imports (EP-13);
  multi-stop or tour planning; routing profiles (wheelchair, cart); live position; route display from the app's
  real position; legacy/global editor mode (`mode === "legacy"` shows no preview); mobile route parity claims
  beyond the stated rule; any change in the Swift code.
