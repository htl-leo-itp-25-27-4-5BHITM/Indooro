## Context

Verified starting points:

- Routing: `staffRoutes` and `candidateAccess` in `admin-ui/src/routes.ts`; `main.tsx` picks the page by `window.location.pathname.includes(...)`, the more specific `/stores/readiness` and `/stores/detail` branches come before `/stores`. Store-scoped pages are not in the navigation; they are reached from `StoreDetailPage.tsx` (button "Pilot-Bereitschaft"). `candidateAccess` for `stores/readiness`: store manager only with `requestedStoreId === scopeStoreId`.
- API client: `ApiClient.get<T>(path, { signal })`, errors as `ApiClientError` with kinds (`unauthorized`, `forbidden`, ...), German messages through `describeError` in `PageState.tsx`; pure helpers with tests next to pages (`searchIndex.ts`, `readiness.ts`).
- Layout: `GET /api/stores/{storeId}/layout/current` returns `StoreLayoutResponse { layoutId, storeId, versionNo, status, createdAt, activatedAt, layout }`. `layout` is the shared `LayoutDocument` (`editor/model.ts`: `gridSize`, `elements` with `x`, `y` top left, `width`, `height`, `rotation` degrees around the centre; type `beacon` is a point). `editor/MobileCurrentPreview.tsx` shows how elements are drawn in SVG.
- Grid: cells are `floor(width)` by `floor(height)`; cell `(i, j)` covers `[i, i+1) x [j, j+1)` (AD-4, `editor/spatialModel.test.ts`).
- EP-46 response (planned, not yet in the code base): per week `walks` (only when at least k), `suppressed`, `cells`, plus `rangeCells`; closed weeks only; at most 26 weeks; `Cache-Control: private, no-store`. Names of the OpenAPI schemas (`PathHeatmapResponse`, `PathHeatmapWeek`, `PathHeatmapCell`) come from EP-46 task 5.1.

## Goals / Non-Goals

Goals: a store manager sees where walks went in the store, drawn on the layout, in words that cannot be read as a count of people; the page cannot be used to defeat the server's k-anonymity; the page works with mocked responses on Linux.

Non-goals: any change to the backend, contract or counters; export, download, print, share links; time-of-day or weekday views; week-to-week comparison or a difference layer; arrows or ordered paths; cross-store views; legal text; the app-side collector (EP-76).

## Decisions

### D1 Route, access, entry point

`/admin/next/stores/heatmap/?storeId=<id>`, same shape as `stores/readiness`. `candidateAccess` gets one branch with the readiness rule (admin and region-manager allowed, store-manager only for the own store, no `storeId` means forbidden for store-manager; for admin and region-manager without `storeId` the page shows the existing "Store auswählen" style hint with a link to `/admin/next/stores/`). `main.tsx` gets `window.location.pathname.includes("/stores/heatmap")` before `/stores`. `StoreDetailPage.tsx` gets a button "Laufwege" next to "Pilot-Bereitschaft". No navigation entry, because the page is store-specific.

Alternatives: a tab inside the layout editor (rejected: lane `editor`, the editor edits, this page only reads, and the editor loads much more code); a global page with a store picker (rejected for now: the picker needs the store list and the store manager case differs; the link from the store detail covers all roles).

### D2 Data the page reads, and the assumption on field names

Two requests, in parallel, each with an `AbortController`:

1. `GET /api/stores/{id}/layout/current` -> `{ versionNo, status, layout }`; the page validates `layout.gridSize.width/height` finite and positive and `layout.elements` an array (the checks of `validDocument` in `admin-ui/src/EditorRoute.tsx`, copied and made stricter for the positive grid, because that function is not exported and `EditorRoute.tsx` belongs to other changes; `shopName` is not needed for drawing).
2. `GET /api/stores/{id}/path-analytics/heatmap?from=YYYY-MM-DD&to=YYYY-MM-DD`.

`api/pathHeatmap.ts` declares the types the page needs and validates the body at runtime (unknown shape is an `invalid-response` error, not a crash):

```ts
interface HeatCell { x: number; y: number; walks: number }          // integers, x,y >= 0, walks >= 1
interface HeatWeek { weekStart: string; suppressed: boolean; walks?: number; cells?: HeatCell[] }
interface HeatmapResponse { weeks: HeatWeek[]; rangeCells: HeatCell[] }
```

These names are the planner's reading of EP-46 (D3 of that design names `walks`, `suppressed`, `cells`, `rangeCells`; the cell field names are not fixed there). Task 0.2 compares them with the merged OpenAPI schema; if they differ, only `api/pathHeatmap.ts` changes, and a type-level check (`satisfies ApiSchemas["PathHeatmapCell"]`, pattern of `api/contract-types.test.ts`) fails the build when the contract drifts. The page ignores any field it does not know and never reads an identifier (there is none).

"Current layout" instead of "released layout": the admin endpoint returns the active layout, or the default template when none is active. The page shows the layout `versionNo` and status label next to the figure. EP-46 counters are not keyed by layout version (EP-46 open question 5), so after a layout change old counters may not match the shelves; a fixed note says so.

### D3 Range selection and closed weeks

Choice (radio group or select): last 1, 4 (default), 13 or 26 closed weeks, plus "Einzelwoche" with a select of the weeks of the last 26. `pathHeatmap.ts` computes, with UTC arithmetic only (no `Date` local time, no `Intl` time zone): `lastClosedWeekStart(now)` (the Monday `m` with `m + 7 days <= today`, same rule as EP-46 D3), `rangeFor(weeks, now)` -> `{ from, to }` (`from` Monday, `to` Sunday of the last closed week), `weekOptions(now)`. The server clamps anyway; the client rule only keeps the page from asking for the open week. `Date.now()` is injected (`now: Date` parameter) so tests are deterministic.

### D4 What is drawn

- Base: layout elements as light rectangles with `rotate(rotation, cx, cy)`, like `MobileCurrentPreview`, neutral grey, `aria-hidden`; beacons omitted (the figure is not about them).
- Heat: published cells only, from `rangeCells` for a range and from the selected week's `cells` for a single week. Five classes by quantile-free fixed breaks computed from the published values: `pathHeatmap.classify(cells)` returns `{ classes: [{ min, max }], classOf(walks) }` with breaks at equal thirds of the value range on a square-root scale (to keep one hot cell from flattening the rest), the lowest class starting at the smallest published value (published values are at least the server's k by construction; the client does not know k). One SVG `<path>` per class built from merged horizontal runs (pattern `coveragePathData`), so 1000 by 1000 grids stay cheap: only published cells are runs.
- Colours: one sequential hue, five steps, defined as CSS custom properties in `PathHeatmapPage.css` with light and dark values and checked for 3:1 contrast against the base fill (non-text contrast); text and the table carry the numbers, so colour alone is not required (task 4.3 checks it with the existing axe gate).
- Legend: five swatches with numeric limits ("10 bis 24 Läufe", ...), title "Läufe durch diese Zelle".
- Cells outside `floor(width) x floor(height)` are dropped before classification and counted: "n Zelle(n) liegen außerhalb des aktuellen Layouts und werden nicht gezeigt".
- Text alternative: table of the ten highest cells (`topCells(cells, 10)`, ties by y then x, deterministic), caption "Zellen mit den meisten Läufen", columns "Zelle (x, y)" and "Läufe durch diese Zelle". SVG has `role="img"` and an `aria-label` that states the range, the number of drawn cells and points to the table.
- No hover tooltips as the only access path; focus is not placed on cells (they are not interactive).

### D5 Wording and what the page refuses to show

Fixed note (German): "Ein Wert zählt die Läufe, die diese Zelle berührt haben. Ein Gerät kann mehrere Läufe beitragen, die Zahl sagt deshalb nichts über die Anzahl Personen. Zellen mit zu wenigen Läufen werden aus Datenschutzgründen nicht angezeigt." All strings live in `pathHeatmap.ts` (`HEATMAP_TEXT`), and a test walks every string and rejects "Personen", "Besucher", "Kunden", "Nutzer", "Geräte" in count labels (the fixed note is the one place allowed to say "Personen" and "Gerät" in the negation, and the test whitelists exactly that sentence by key).

Refusals, each tested: no client-side sum, difference or percentage change of published values (the page contains no arithmetic on `walks` except ranking and class breaks); no request that includes the open week; no `localStorage`, `sessionStorage`, IndexedDB, `document.cookie`, download, `navigator.clipboard` or `history` write with counts; no logging of the response (`console.*` not used with the data). A suppressed week in "Einzelwoche" shows only "zu wenige Läufe für eine Anzeige".

### D6 States

Loading (both requests pending), partial failure (layout fails: error state, no cells; heat map fails: layout drawn, error with retry), 401 (existing "Sitzung abgelaufen" handling through `ErrorState`, link to `/admin/`), 403 ("Zugriff verweigert"), empty (`rangeCells` empty or single week with no cells), suppressed. The empty state text does not claim "kein Besuch": "Für diesen Zeitraum liegen keine anzeigbaren Daten vor. Entweder wurden keine Läufe empfangen oder alle Zellen liegen unter dem Schwellenwert." Until the collector exists (EP-76) this is what every store sees.

### D7 Size and performance

The response holds at most (26 weeks x cells above k) plus `rangeCells`; each cell is two small integers and a count. The page builds one pass over cells, no per-cell DOM node. `check:bundle` budget (`admin-ui/scripts/bundle-budget.json`) is checked in task 6; if the page does not fit, it is loaded lazily with `lazy()` like `EditorRoute` (decision at implementation, measured, not assumed).

## Error cases

- Response with a cell having non-integer or negative `x`/`y`, or `walks < 1`: the whole response is rejected as invalid (`invalid-response`), nothing is drawn.
- `weeks` or `rangeCells` missing: invalid response.
- Layout has zero elements: valid; heat drawn on a blank grid.
- 400 from the server (range): the page shows the server message and keeps the controls; it cannot happen with the fixed range choices except at a clock skew edge, where the server's clamp wins.

## Risks

- EP-46 field names may differ (D2): contained in one module and caught by a type-level check.
- Same-lane conflicts on `routes.ts`, `main.tsx`, `StoreDetailPage.tsx` with EP-55, EP-56, EP-81, EP-82: each edit here is one small branch; the second change rebases.
- A reader may still take a hot cell for popular among people. Mitigated by wording, the fixed note and the text alternative; not removable by UI alone (open question 2).
- Layout changed after the walks (D2): the heat may sit on the wrong shelf. Stated in a note; real fix is EP-46 open question 5.

## Migration

None. Additive page and three one-line edits. Rollback: delete the new files and revert the three branches.

## Open questions for the team

1. TD-14 (EP-46): the page is only meaningful if the data may be collected. Answer first.
2. Is "Läufe durch diese Zelle" understood by store managers, or does the team want a plain-language title such as "Wo wird im Markt gegangen"? Wording is a team task; the page uses the strings in `HEATMAP_TEXT` so it is one file to change.
3. Should the page show the weekly store total (`walks` of a non-suppressed week) at all? It is a count of walks, not people, but it is the figure most easily misread. Default in this change: shown only in the single-week view, labelled "Läufe im Markt".
4. Show a visible layout version mismatch warning when EP-46 later keys counters by layout version.
5. Should region managers get a cross-store overview (separate change, needs a decision on comparing stores)?
