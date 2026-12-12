## Why

`add-store-staff-roles` (EP-49, merged) added the role `store-viewer`: it may read every store-scoped admin route and is rejected with 403 on every mutation. The admin UI already knows the role (`admin-ui/src/routes.ts`: `StaffRole`, `canWrite(role)`, `canManageStore(role)`, `isStoreScoped(role)`; `visibleRoutes` lists the Layout Editor for all five roles; `StoreDetailPage.tsx` hides its write buttons with `canWrite`). The layout editor does not:

- `admin-ui/src/main.tsx` renders `<EditorRoute api={api} />` without the user's role, and `EditorRoute.tsx` passes no role to `LayoutEditor`. `grep -n "canWrite\|role" admin-ui/src/editor/LayoutEditor.tsx` finds no role logic.
- A viewer therefore sees a fully active editor: drag, resize, delete, templates, floor-plan import, underlay upload, "Speichern", "Veröffentlichen", a local draft autosave and, in `EditorRoute`, "Als Entwurf wiederherstellen" and the publication note. Every write ends in a backend 403 after the viewer has already worked on a draft. EP-49 design.md accepts this ("a viewer sees a 403 message on save", risk list) and names the fix as open question 3: "Should the layout editor open read-only for the viewer (needs a change in lane `editor`)?" This change is that follow-up, queue row EP-85.
- A read-only viewer still has a real use for the editor: seeing the plan, zoom and pan, selecting an element to read its properties, the coverage, reachability and route preview overlays, the plan review, JSON export.

Verified on `origin/eng/integration` (1de8abe7): `LayoutEditor` has these write paths, all going through `setEditor` with a changed `document` (`dispatch`, `groupActions`, `insertTemplate`, `applyTemplate`, `startNewLayout`, `importDocument`, `importPlan`, `applyFloorplan`, the two repair buttons, `changeNumber`, the keyboard handler for Delete, arrows, Ctrl+Z/Y/D/V, and the gestures started by `onBackgroundDown` and `onElementDown`), plus two network writers inside the editor tree (`UnderlayPanel`: `api.put`, `api.delete`) and the local draft (`LocalDraftController`, EP-54). Selection, pan, zoom and the analysis panels do not change the document.

## What Changes

- New pure module `admin-ui/src/editor/readOnly.ts`: `READ_ONLY_REASON` (German text), `isEditorReadOnly(role)` (true unless `canWrite(role)`; an unknown or missing role is read-only), `guardReadOnly(readOnly, current, next)` (returns `current` when `readOnly` and `next.document` is not `current.document`, else `next`), `readOnlyReasonFor(role)`.
- `LayoutEditor.tsx`: new optional prop `readOnly?: boolean` (default `false`, so the legacy editor and every current caller stay as they are).
  - One guard at the single choke point: the state setter used by every document change is wrapped with `guardReadOnly`, reading the flag from a ref (the keyboard effect has empty dependencies and runs on the first render's closures). A document change that slips past a disabled button is dropped there. Undo and redo are dropped by the same guard.
  - Interaction: `onElementDown` and `onBackgroundDown` start no `move`, `resize`, `rotate`, `create` or `moveMany` gesture; selection, marquee selection, pan and zoom keep working. The keyboard handler returns before any mutating key (Delete, Backspace, arrows with a selection, Ctrl/Cmd+Z, Y, D, V) and before the `window.confirm` of `confirmCriticalDelete`; Ctrl/Cmd+C, Ctrl/Cmd+A, V (select tool), Space and Escape keep working.
  - Chrome: save and publish buttons, "JSON importieren", "Grundriss importieren", "Neues Layout", templates, `TemplatePanel`, `RepeatLinePanel`, `PlanImportBlock`, the element library, the two repair buttons, the clipboard row (Kopieren, Einfügen), the undo and redo buttons of the canvas toolbar, the align row and the editing controls of the inspector (number inputs, label and category fields, 90° drehen, Duplizieren, Löschen) are not rendered; the inspector shows the selected element's values as plain text. `UnderlayPanel` is not rendered, so no `PUT` or `DELETE` of the underlay can start. The save indicator is replaced by a visible banner with `role="status"`: "Nur Lesen: Ihre Rolle darf das Layout ansehen, aber nicht ändern." (wording is a proposal, design open question 1). Kept: Zurück, JSON exportieren, zoom, grid toggle, layers list, validation panel, coverage, reachability, route preview, plan review panels.
  - `LocalDraftController` is not mounted (no draft is read, offered or written in the viewer's browser); the `beforeunload` guard stays (it only fires when dirty, which can no longer happen).
- `EditorRoute.tsx` takes a `role: string` prop and passes `readOnly={isEditorReadOnly(role)}` and no `onSaveDraft`/`onPublish` when read-only; hides the "Notiz zur Veröffentlichung" field and the "Als Entwurf wiederherstellen" button (other rows keep "Öffnen" and "Vergleichen", both `GET`). `main.tsx` passes `role={user.role}` (one prop on one line).
- `LegacyEditorRoute.tsx` is not changed: it renders only for `admin` and never sets `readOnly`.
- Tests: `readOnly.test.ts` (pure, `node --test`, includes the guard driven by the real `applyCommand`, `undo`, `redo`, `replaceDocument` of `model.ts`), Playwright `editor-read-only.spec.ts` with a `store-viewer` profile that proves no request other than `GET` leaves the page and no write control exists.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `store-layout-management`: one ADDED requirement block (read-only editor for roles that cannot write). The EP-49 requirement "Admin UI reflects store staff roles" (change `add-store-staff-roles`, capability `admin-role-access-control`, not yet archived) says the layout editor is not touched; this change extends the UI side and does not rewrite it, so nothing is MODIFIED.

## Impact

- Files: `admin-ui/src/editor/LayoutEditor.tsx`, `admin-ui/src/editor/LayoutEditor.css` (banner, read-only inspector values), new `admin-ui/src/editor/readOnly.ts` and `readOnly.test.ts`, `admin-ui/src/EditorRoute.tsx`, `admin-ui/src/main.tsx` (one prop), `admin-ui/tests/browser/editor-read-only.spec.ts`, `admin-ui/tests/browser/editor-roles.spec.ts` (add `store-viewer` to the `Role` type only if the new spec reuses its helpers; design D7).
- API: none. No backend, no OpenAPI, no generated types, no Flyway. The backend stays the only authority (EP-49 D7); this change is convenience and clarity, and a bypass of the UI still ends in a 403.
- Dependencies by EP id: EP-49 (merged: roles, `canWrite`, `isStoreScoped`). Soft: EP-112 `lazy-load-store-only-editor-panels` (lane `editor`, in progress, rewrites the same JSX block of `LayoutEditor.tsx` that this change gates; the lane runs one writing change at a time, so EP-85 starts after EP-112 merged and re-reads the file, task 0.2), EP-54 (local draft, merged), EP-20 and EP-52 (save and publish behaviour, merged), EP-23, EP-24 (panels and key handling this change gates, merged).
- Shared gates: admin-ui bundle gate (`admin-ui/scripts/bundle-budget.json`, decision D-14 in `docs/engineering/CLOUD-ROUTINE.md` section 3d): `initialJS` raw 300000 and gzip 100000, never raised by the routine; no lazy chunk above 150000 bytes raw without a note in the PR; budgets `totalJS` 805000, `css` 120000, `chunkJS` 120000 raw. The new code is about 60 lines of TypeScript and about 25 lines of CSS (planner estimate, not measured) and lands in the editor chunk group that contains `LayoutEditor.tsx`; the entry chunk is not touched (`EditorRoute` is a lazy route). Task 4.2 measures `npm run check:bundle` before and after and writes both numbers into the PR; the expected change is below 2 KB raw (guess, replaced by the measurement). Visual baselines of the editor change only for the viewer profile, which has no baseline yet; existing baselines must stay unchanged (`(Mensch: Baselines prüfen)` only if a diff appears).
- Shared files that can conflict: `LayoutEditor.tsx` (lane `editor`; EP-112 and any later editor change; resolve at the JSX gates), `EditorRoute.tsx` and `main.tsx` (lane `admin-ui`; one line each).
- Lane: `editor` (the two lane-`admin-ui` files are touched by one prop each).
- Cloud class: 1 (unit tests with `node --test`, Playwright functional project with mocked API, typecheck, lint, build, bundle check all run on Linux).
- NOT in this change: any backend or contract change; a read-only mode for `store-editor` partial rights (the editor may save and publish, EP-49 D2); hiding other pages; a role-specific layout or reduced panel set beyond read-only; the legacy global editor; real-time collaboration or "someone else is editing" locking; offering the viewer a "request edit rights" flow; changing local draft behaviour for roles that can write.

## Acceptance summary

The change is done when all of these hold (each maps to a scenario and a task):

- A `store-viewer` opens `/admin/next/editor/?storeId=<own store>` and sees the plan, the banner and no write control (tasks 2.2, 2.3, 3.1).
- The page sends only `GET` requests and writes no local draft (tasks 2.2, 3.1).
- Drag, Delete, arrows, undo, redo and duplicate leave the document unchanged; the guard test with the real `model.ts` functions proves the net (tasks 1.1, 3.1, 3.5).
- An unknown role is read-only; the four writing roles and the legacy editor behave as before (tasks 1.1, 3.2).
- `npm test`, `typecheck`, `lint`, `build`, `test:browser` and `check:bundle` pass on Linux; `initialJS` stays within the budget (tasks 4.1, 4.2).
- Open items stay open and are named in the PR: banner wording (design question 1), underlay view for viewers (question 2), draft versions of other people (question 3), and the real Keycloak check (task 4.4, `(Mensch: Rollen prüfen)`).
