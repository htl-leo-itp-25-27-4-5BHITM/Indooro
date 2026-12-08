## Why

`add-anonymous-path-analytics` (EP-46) ships the backend for a k-anonymous heat map of walked cells (`GET /api/stores/{storeId}/path-analytics/heatmap`) but explicitly leaves the admin page out ("Not in this change: admin-ui heat map page (separate idea, `admin-ui` lane)", `openspec/changes/add-anonymous-path-analytics/proposal.md`). Without a page the figures are unreachable for store managers, and the wording of the figure (EP-46 design open question 2: "walks through this cell", not people) has no owner.

Evidence (verified in the code base):

- The admin UI has no analytics page. Store-scoped pages follow one pattern: `/admin/next/stores/readiness/?storeId=...` (`ReadinessPage.tsx`, `candidateAccess` in `admin-ui/src/routes.ts`, a branch in `main.tsx`, a link button in `StoreDetailPage.tsx` line 121).
- The store layout is readable by the same roles through `GET /api/stores/{storeId}/layout/current` (`StoreLayoutAdminResource.getCurrentLayout`, response `LayoutDtos.StoreLayoutResponse` with `status`, `versionNo`, `layout`). The editor already draws a layout document as SVG (`admin-ui/src/editor/MobileCurrentPreview.tsx`, rotated rectangles) and a per-cell overlay as merged SVG path runs (`editor/coverageView.ts` `coveragePathData`).
- Cell (i, j) covers `[i, i+1) x [j, j+1)`, origin top left (AD-4, `define-spatial-store-model`), the same frame the heat map cells use, so no coordinate conversion exists.

## What Changes

- New admin page "Laufwege" at `/admin/next/stores/heatmap/?storeId=<id>` (roles `admin`, `region-manager`, `store-manager`; a store manager only for the own store, same rule as `stores/readiness`). Reached from a new button on the store detail page. No new top-level navigation entry.
- The page reads the current layout of the store and the heat map of closed weeks and draws the cells as a sequential heat layer over the layout (shelves, walls and entrances as a light base). Choice of range (last 1, 4, 13 or 26 closed weeks, or one single week), legend with numeric class limits, a text and table alternative (top cells), and clear states for loading, error, 403, no layout, suppressed weeks and "no data".
- Wording: the figure is always "Läufe durch diese Zelle" (walks through this cell). The page never says people, visitors, customers or users, and never shows a person-like unit. A fixed explanatory note says that one device can contribute several walks and that cells with too few walks are hidden.
- Privacy rules in the client: the page never sums, subtracts or compares published values itself (it shows `rangeCells` as the server computed it), never shows the open week, never re-derives suppressed numbers, never stores the response outside component state (no `localStorage`, no export or download, no URL parameters carrying counts).
- Pure module `admin-ui/src/pathHeatmap.ts` (classes, legend, week arithmetic in UTC, text) and `admin-ui/src/api/pathHeatmap.ts` (request and response validation), tests first.

## Capabilities

- New: `admin-path-heatmap`.
- Related, not modified: `path-analytics` (EP-46, the response contract), `admin-role-access-control` (roles and store scope are reused, no requirement text changes), `store-layout-management` (read only).

## Impact

- New files: `admin-ui/src/PathHeatmapPage.tsx`, `admin-ui/src/PathHeatmapPage.css`, `admin-ui/src/pathHeatmap.ts`, `admin-ui/src/pathHeatmap.test.ts`, `admin-ui/src/api/pathHeatmap.ts`, `admin-ui/src/api/pathHeatmap.test.ts`, `admin-ui/tests/browser/path-heatmap.spec.ts`.
- Edited shared admin-ui files (lane `admin-ui`, one writing change at a time): `admin-ui/src/routes.ts` and `routes.test.ts` (one `candidateAccess` branch), `admin-ui/src/main.tsx` (one route branch before `/stores`), `admin-ui/src/StoreDetailPage.tsx` (one link button). No change to `style.css`.
- API: none added. The page consumes `getPathAnalyticsHeatmap` (EP-46) and `getStoreCurrentLayout` (exists). If EP-46 names schema fields differently from the assumption in `design.md` D2, only `api/pathHeatmap.ts` adapts.
- Dependencies: hard EP-46 (`add-anonymous-path-analytics`: route and contract schemas must exist on `eng/integration`). Soft EP-55 (`improve-admin-ui-accessibility`, same lane and shared pages, `document.title` and error association; second one rebases), EP-56 (browser e2e suite, same lane), EP-81 and EP-82 (same lane, `StoreDetailPage.tsx` and `routes.ts`). No new library, no Flyway migration.
- Status `blocked-team`: team decision `TD-14` (EP-46) is not answered. Showing data about walks in the admin only makes sense once the data may be collected at all. Implementation MUST NOT start before TD-14 is answered; if the answer is no, this change is dropped.
- Cloud class 1 (pure tests with `node --test`, browser specs against mocked routes). Real data needs the app-side collector (EP-76, `swift` lane, `(Lokal: macOS/Xcode)`); until then the page shows its empty state.
- Not in this change: any backend or contract change, CSV or image export, per-hour or per-weekday views, comparison of weeks, product or shelf attribution, a cross-store overview, dwell time, paths or arrows between cells, legal text (privacy notice, consent wording).
