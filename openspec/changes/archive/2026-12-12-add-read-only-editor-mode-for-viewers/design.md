## Context

Verified state of the code (`origin/eng/integration` 1de8abe7, files in `admin-ui/src`):

- `routes.ts` (EP-49): `canWrite(role)` is false for `store-viewer` and for unknown or empty roles; `canManageStore`; `isStoreScoped`; `candidateAccess` lets a store-scoped role open the editor only for its own store (`requestedStoreId === scopeStoreId`).
- `main.tsx` line 96: `<EditorRoute api={api} />` for a store editor (query has `storeId`), `<LegacyEditorRoute api={api} role={user.role} />` otherwise. `user` has `role` and `scope`.
- `EditorRoute.tsx`: loads `GET .../layout/editor-context`, `.../versions`, `.../publications` (all reads), builds `saveDraft` (POST versions), `publish` (POST activate), `restore` (POST restore) and renders `LayoutEditor` with `draftScope`.
- `LayoutEditor.tsx` (787 lines): state `editor` from `useState(createEditorState)`, mutated through `setEditor` everywhere. The keyboard effect (line 320) has an empty dependency list and reads refs (`editorRef`, `toolRef`, `groupActionsRef`); the pointer handlers `onBackgroundDown` and `onElementDown` start gestures with `startGesture`; the header holds save, publish and import buttons; the left sidebar holds templates, `UnderlayPanel`, `RepeatLinePanel`, `PlanImportBlock`, the element library; the right inspector holds the property inputs. `LocalDraftController` is lazy (EP-54) and is mounted when `draftScope` is set.
- `UnderlayPanel.tsx` loads the underlay with `api.get` in an effect and writes with `api.put` and `api.delete`.
- Analysis panels (`CoveragePanel`, `ReachabilityPanel`, `RoutePreviewPanel`, `PlanReviewPanel`) read the document and never call `setEditor` with a new document (selection only through `selectElement`).
- Tests: `admin-ui/package.json` `test` runs `node --import tsx --test src/api/*.test.ts src/*.test.ts src/editor/*.test.ts`; Playwright specs in `admin-ui/tests/browser/` with a mocked API (`editor-roles.spec.ts` shows the profile and route-mock pattern; its `Role` type has three roles).

## Goals / Non-Goals

**Goals:**
- A `store-viewer` can open the editor of its store, look at everything, and cannot start any change; the reason is visible and announced.
- No request other than `GET` is sent by the page in read-only mode, and no local draft is written.
- Deny by default: an unknown role is read-only.
- Small, central, testable: one guard plus gated JSX, not a rewrite.

**Non-Goals:** backend or contract changes; partial rights (editor without publish); the legacy editor; new roles; changing how writers use the editor.

## Decisions

### D1. One boolean prop, derived from the role by one pure function

`LayoutEditor` gets `readOnly?: boolean`. It does not know roles. `EditorRoute` computes `isEditorReadOnly(role) = !canWrite(role)` from `routes.ts`. Alternative: pass `role` into the editor. Rejected: the editor stays reusable and testable without role strings, and the legacy route needs no change. Alternative: a React context. Rejected: one consumer level, no gain.

### D2. A guard at the state setter, plus gates at the sources

Gating only the buttons is fragile: the editor has keyboard shortcuts, gestures and many write paths (list in the proposal). Decision: wrap the setter once.

```ts
// readOnly.ts
export function guardReadOnly(readOnly: boolean, current: EditorState, next: EditorState): EditorState {
  return readOnly && next.document !== current.document ? current : next;
}
// LayoutEditor.tsx
const readOnlyRef = useRef(readOnly); readOnlyRef.current = readOnly;
const [editor, setEditorRaw] = useState(...);
const setEditor = useCallback((update: SetStateAction<EditorState>) =>
  setEditorRaw((current) => guardReadOnly(readOnlyRef.current, current, typeof update === "function" ? update(current) : update)), []);
```

Selection-only updates (`selectElement`, `selectMany`, `toggleSelection`) create a new state object with the same `document` reference, so they pass. `applyCommand`, `undo`, `redo`, `replaceDocument` and `markSaved` produce a new `document` reference or change history and are dropped; `markSaved` is unreachable because saving is not offered. Check in task 1.x: `applyCommand`/`undo`/`redo` must return a different `document` object when they change anything and the same object when they do not (verify in `model.ts`; if `undo` swaps `past`/`future` entries it changes `document`, so it is dropped). The setter stays stable (`useCallback` with empty dependencies) so the keyboard effect, which captured the first render's closures, still reads the current flag through the ref.

The guard is the safety net. The gates below are the user experience (nothing that looks clickable does nothing).

### D3. Gates at the sources

- Pointer: in `onElementDown` and `onBackgroundDown`, when `readOnlyRef.current`: keep `routePreview.picking`, pan and the select-tool marquee, selection by click and modifier click; never call `startGesture` with `move`, `moveMany`, `resize`, `rotate` or `create`; the resize and rotate handles are not rendered. The tool `create` is not selectable (library not rendered) and a stale `tool === "create"` is reset to `select` when the flag turns on.
- Keyboard: in `keyDown`, an early branch for read-only that only lets pass `v`, Space, Escape, Ctrl/Cmd+C, Ctrl/Cmd+A and the placement-free navigation; every other mutating key returns without `preventDefault` of normal browser shortcuts and before `window.confirm`.
- Chrome: JSX of the mutating controls is wrapped in `{!readOnly && ...}` (list in proposal). Not "disabled": a disabled button invites the question why; the banner answers it once. Exception: the inspector keeps its layout, showing values as `<dl>` text so a viewer can read x, y, size, rotation, category, label (design D5).
- Network: `UnderlayPanel` is not rendered in read-only mode. Consequence: the viewer does not see the underlay image in the panel; the underlay is a drawing aid for editing, not part of the layout the app shows (spec `editor-floorplan-underlay`: it is not part of layout JSON). Open question 2.

### D3a. Gate inventory (verified on `eng/integration` after the merge of 2026-12-07; line numbers drift, names do not)

Every row is one place where the viewer could start a change. The guard of D2 is the net for all of them; the gate is the visible behaviour. Task 0.3 re-greps the file and adds rows for any new writer.

| Source in `LayoutEditor.tsx` | Writes through | Read-only behaviour |
|---|---|---|
| `onBackgroundDown`, tool `create` branch (`startGesture` kind `create`) | `setEditor` on pointer up | tool reset to `select`; branch not reached |
| `onElementDown` (`move`, `moveMany`) | `setEditor` on pointer move | selection only; no gesture object is created |
| Resize and rotate handles (`le-handle`, `le-rotate`) | `startGesture` kinds `resize`, `rotate` | not rendered |
| Keyboard `keyDown`: Delete, Backspace, arrows, Ctrl/Cmd+Z, Y, D, V | `setEditor`, `groupActionsRef` | early return before `window.confirm` |
| Keyboard Ctrl/Cmd+C, Ctrl/Cmd+A, `v`, Space, Escape | selection, clipboard copy, tool | kept |
| `groupActions` (`remove`, `move`, `align`, `duplicate`, `paste`) | `setEditor` | only reachable from the keyboard and the rows below |
| Clipboard row (Kopieren, Einfügen), align row, inspector actions | `groupActions`, `dispatch` | not rendered; inspector shows `<dl>` |
| Toolbar undo and redo buttons | `setEditor(undo)`, `setEditor(redo)` | not rendered; keyboard path dropped by the guard |
| `insertTemplate`, `applyTemplate`, `TemplatePanel`, `startNewLayout` | `replaceDocument`, `applyCommand` | not rendered |
| `importDocument` (file input), `importPlan`, `applyFloorplan`, `FloorplanImportPanel`, `PlanImportBlock`, `RepeatLinePanel` | `replaceDocument`, `applyCommand` | not rendered |
| The two repair buttons | `replaceDocument` | not rendered |
| Save and publish buttons, `onSaveDraft`, `onPublish` | `api.post` in `EditorRoute` | not rendered; callbacks not passed |
| `UnderlayPanel` | `api.put`, `api.delete` | not rendered |
| `LocalDraftController` `onRestore`, draft write | `localStorage`, `replaceDocument` | not mounted |

Read-only paths that stay (no `document` change, checked in `model.ts`: `selectElement`, `selectMany`, `toggleSelection`, `selectAll` return `withSelection(...)` or the same state; none touches `document`): layers list, canvas selection, marquee, pan, zoom, fit, grid and snapping toggles, validation panel, `CoveragePanel`, `ReachabilityPanel`, `RoutePreviewPanel`, `PlanReviewPanel`, JSON export (a download of the current document, no request).

`snapping` stays visible and togglable: it is a view preference with no effect when nothing can be placed. Hiding it would be churn without a safety gain.

### D3b. Keyboard matrix in read-only mode

The keyboard effect runs once with the first render's closures, so the early branch reads `readOnlyRef.current`, never a captured prop.

| Key | Writer mode | Read-only mode |
|---|---|---|
| Delete, Backspace | deletes the selection, asks `window.confirm` for critical types | returns; no dialog |
| Arrow keys with a selection | moves the selection (Shift: faster) | returns; the browser default (page scroll) is not prevented |
| Arrow keys without a selection | places or pans per tool | pan only, as before |
| Ctrl/Cmd+Z, Ctrl/Cmd+Shift+Z, Ctrl/Cmd+Y | undo, redo | returns |
| Ctrl/Cmd+D | duplicate | returns |
| Ctrl/Cmd+V | paste | returns |
| Ctrl/Cmd+C | copy | works (no document change) |
| Ctrl/Cmd+A | select all | works |
| `v`, Space, Escape | tool select, pan while held, clear selection and tool | work |
| Enter on the canvas | places an element for tool `create` | returns (tool `create` is not reachable) |

Browser shortcuts (Ctrl+S and others) are not touched; the editor never handled them.

### D3c. Scenario to test map

| Spec scenario | Unit test (`readOnly.test.ts`) | Browser test (`editor-read-only.spec.ts`) |
|---|---|---|
| Viewer opens the editor | none | banner with `role="status"`, absent buttons by name |
| Drag and keyboard do not change the layout | guard with `applyCommand` and `undo` | drag, Delete, arrow, Ctrl+Z, Ctrl+D, export equals loaded JSON, no dialog event |
| Viewer can still inspect | guard passes `selectElement` | select, zoom, export, route preview |
| No write request, no draft | none | request log holds only `GET`; `localStorage` has no key with `DRAFT_KEY_PREFIX` |
| Unknown role is read-only | `isEditorReadOnly("intern")`, `null`, `undefined`, `""` | profile role `intern` shows the banner |
| Writers and legacy editor unchanged | `isEditorReadOnly` false for four roles | `store-editor` saves with a `POST`; `store-manager` shows no banner; existing editor specs unchanged |
| Version list offers no restore | none | list rows and note field |
| Toolbar and inspector offer no edit action | none | absent buttons, `<dl>` values |
| A change that slips past the UI is dropped | guard with `replaceDocument`, `redo` | not needed |
| Reason is announced | `READ_ONLY_REASON` non-empty | axe run; canvas `aria-describedby` points at the banner id |

### D4. Local draft

`LocalDraftController` is not mounted when `readOnly`. Without it no `localStorage` record is read, offered or written. Reason: a record written by an editor on a shared computer must not be restorable by a viewer, and a viewer cannot dirty the document anyway (EP-54 design: draft is written only when dirty).

### D5. Visible reason and accessibility

A banner `<p className="le-readonly" role="status">` right under the header, always present in read-only mode (not a transient toast), text from `READ_ONLY_REASON`. The `le-save-indicator` is replaced by the same short text "Nur Lesen". The canvas (`svg` with `tabIndex={0}`) gets `aria-describedby` pointing at the banner, so a screen-reader user who tabs to the canvas hears the reason (`aria-readonly` is not used: it is not valid on that element; the axe run in task 3.3 decides). Keyboard help text `le-keyboard-help` is replaced by a read-only variant (select, pan, zoom). The inspector values are `<dl>` so screen readers read them as definitions, not as disabled inputs. Colours use existing tokens in `LayoutEditor.css`; dark theme checked in task 3.3.

### D6. `EditorRoute`

`role` becomes a required prop (`main.tsx` passes `user.role`). When `isEditorReadOnly(role)`: no `onSaveDraft`, no `onPublish`, no "Notiz zur Veröffentlichung", no "Als Entwurf wiederherstellen". `Öffnen` and `Vergleichen` stay (both `GET`). A viewer who opens `?layoutId=` of a DRAFT sees it read-only; the status line shows the status as today. Alternative: redirect viewers to the preview page. Rejected: the editor view is the useful picture of the layout and all data is already readable by the role.

### D7. Tests

- `readOnly.test.ts` (pure): `isEditorReadOnly` for the five roles, `null`, `undefined`, `""`, `"unknown"`; `guardReadOnly` passes selection-only changes and drops a changed document in read-only, passes everything when not read-only; the `READ_ONLY_REASON` text is non-empty German.
- A model-level test that drives the guard with the real `applyCommand`, `undo`, `redo`, `replaceDocument` from `model.ts` on the fixture `admin-ui/src/editor/fixtures/*` (check names in task 0.3): every one is dropped in read-only.
- Playwright `editor-read-only.spec.ts` (functional project, mocked API as in `editor-roles.spec.ts`): profile `store-viewer` with scope store-1; assertions: no write control by role/name ("Speichern", "Veröffentlichen", "JSON importieren", "Grundriss importieren", "Neues Layout", library buttons), banner text present with `role="status"`; recorded requests contain only `GET`; a drag on an element and Delete/Ctrl+Z do not change the document (JSON export equals the loaded layout, no dirty indicator); no `localStorage` key with the draft prefix; a writer profile (`store-editor`) in the same spec still saves (regression guard). An axe check of the editor page in read-only mode (pattern of `tests/browser/a11y.spec.ts`).
- Test sources: every number in a test comes from `admin-ui/src/editor/fixtures/store-layout.json` or from the profile mock; no test depends on a measured value of this change.
- The existing editor specs run unchanged (they use `admin`/`store-manager` profiles, so `readOnly` is false).

## Risks / Trade-offs

- A future write path added to `LayoutEditor` that does not use `setEditor` (for example a direct `api.post`) bypasses the guard. Mitigation: the Playwright "only GET" assertion catches network writers; a code comment at the wrapper; the backend 403 remains.
- EP-112 changes the JSX of the same sidebar block (lazy store-only panels). Mitigation: lane order, task 0.2 re-reads the file; with EP-112 merged the read-only mode simply does not render the lazy panels, so a viewer never downloads the `editor-import` chunk (a small saving, not claimed as measured).
- Hiding instead of disabling changes the layout of the sidebar for viewers. Accepted; the viewer's picture is the plan, not the tools.
- Role from `/api/admin/me` is trusted by the UI only for presentation. A stale role (assignment changed during a session) shows the wrong mode until reload; the backend decides every write.

- A viewer who relies on the keyboard help text finds fewer shortcuts. Accepted; the read-only help lists exactly the keys that still work (select, pan, zoom, copy, select all, Escape).
- `isEditorReadOnly` duplicates no role list: it calls `canWrite`, so a new role added to `routes.ts` is read-only until `canWrite` allows it (deny by default). A unit test fails if `StaffRole` gains a member that the test table does not cover.

## Migration

None. No data, no API, no flag. The default `readOnly={false}` keeps every existing screen identical.

## Open Questions

1. Wording of the banner and the short indicator ("Nur Lesen: Ihre Rolle darf das Layout ansehen, aber nicht ändern."). The team confirms or rewords; texts live in one constant.
2. Should a viewer see the floor-plan underlay image as a drawing aid (read-only `GET`)? This change hides the panel; showing it needs a read-only variant of `UnderlayPanel`.
3. Should the viewer be allowed to open DRAFT versions of other people (they can read them through the API per EP-49)? Allowed here; a stricter rule is an EP-49 backend decision.
4. EP-49 open question 1 (may an editor activate a layout?) is unchanged: the editor role keeps "Veröffentlichen" here.
