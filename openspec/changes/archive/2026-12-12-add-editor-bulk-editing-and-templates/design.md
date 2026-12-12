## Context

The editor state (`admin-ui/src/editor/model.ts`) is `{ document, past, future, savedSignature, selectedId }`. All edits go through `applyCommand`, which clones the document into `past` (80 steps) when the document signature changes, so one command is one undo step. `LayoutEditor.tsx` (557 lines) owns pointer gestures (`Gesture` union: pan, create, move, resize, rotate), the key handler (arrows, Delete, Ctrl+D, Ctrl+Z/Y, Escape), the layer list and the inspector. Shelf addresses are `category = "CODE/SECTION"` with `meter = SECTION` (`metadata.ts`, `shelfMetadata`); the editor rule `shelf-address-duplicate` (`validation.ts`) and the publish rule in `LayoutDocumentValidator.validatePublishedShelfRouting` (backend) require a unique address per shelf. Real layouts use one shelf element per section (for example `category 510/4`, 3 × 5 m in `backend/indooro_server/src/main/resources/default-layout.json`). Only `type: "shelf"` takes part in product routing (backend validator, customer `shelf-text.js`); `cooler` is drawn but has no address.

## Goals / Non-Goals

Goals: select several elements and edit them as a group with one undo step per operation; copy and paste without creating invalid shelf addresses or duplicate QR anchors; insert a numbered shelf row from three parameterised templates; keep the persisted JSON unchanged; keep every operation reachable by keyboard and by buttons.

Non-Goals: group resize/rotate, distribute, snap to other elements, a saved or shared template library, system clipboard, a 0.5 m snap step, changing the single-element `duplicate` command, aisles or labels, backend changes, persistence of drafts (EP-54), line tracing on an underlay (EP-13).

## Decisions

### 1. Selection state

`EditorState` gets `selectedIds: ElementId[]` (selection order). `selectedId` stays and always equals the last entry of `selectedIds` or `null`; every function that writes one writes both through one helper `withSelection(state, ids)`. Existing callers and tests that read `selectedId` keep working (`editor-edge-cases.test.ts` asserts it). Selection changes are not history steps, as today. `createEditorState`, `replaceDocument`, `create`, `duplicate`, `delete`, `undo`, `redo` set or filter the selection through the helper (undo/redo keep only ids that still exist). New pure functions `selectMany(state, ids)`, `toggleSelection(state, id)`, `selectAll(state)`; ids not in the document are dropped. Locked elements can be selected (to inspect or use as alignment reference) but are skipped by every mutating group command.

Alternative: replace `selectedId` by a `Set`. Rejected: breaks three readers for no gain.

### 2. Pointer and keyboard rules

- Click on an element: selects only it (as today). Shift, Ctrl or Cmd + click toggles it in the selection and starts no gesture. Same in the layer list.
- Pointer down on an element that is in a selection of two or more: starts gesture `moveMany` (all selected move). Pointer down on an unselected element replaces the selection and moves that one.
- Pointer down on empty canvas with the select tool starts gesture `marquee`. On release, if the pointer moved less than 4 screen pixels it behaves like today (clears the selection, unless Shift/Ctrl/Cmd is held). Otherwise the selection becomes (or with a modifier: is extended by) all elements whose `elementBounds` rectangle (geometry.ts) intersects the marquee. Beacons count as points.
- Ctrl/Cmd+A selects all. Escape clears. Arrow keys move the group by 1 m (10 m with Shift) through `moveMany`. Delete asks one confirmation `„N Elemente“ löschen? Rückgängig bleibt möglich.` and dispatches `deleteMany`. Ctrl/Cmd+C copies, Ctrl/Cmd+V pastes, Ctrl/Cmd+D duplicates a selection of two or more as copy plus paste of that set; with exactly one selected element Ctrl+D keeps the existing `duplicate` command (see Open questions). The key handler's existing guard (ignore keys inside inputs, buttons, selects) stays the first check, so text copy/paste in fields is untouched.
- Resize and rotate handles show only when exactly one element is selected.

### 3. Reducer commands (all pure, in `model.ts`)

```
{ type: "moveMany";   ids: ElementId[]; dx: number; dy: number }
{ type: "deleteMany"; ids: ElementId[] }
{ type: "align";      ids: ElementId[]; mode: "left"|"centerX"|"right"|"top"|"centerY"|"bottom" }
{ type: "createMany"; elements; select?: boolean }   // existing, new optional flag
```

`moveMany`: movable = existing, not `locked`; none movable returns the same state. `dx, dy` are snapped to the step when snapping is on (a delta, so fractional import coordinates keep their fraction). Let `U` be the union of `elementBounds` of the movable elements. The delta is clamped per axis to `[min(0, -U.left), max(0, W - U.right)]` (same for y with `H`), so the group keeps its shape, never leaves the grid, and an already out-of-bounds group can still be moved inward. The same clamp function `clampGroupDelta` is exported and used for the drag preview, so preview and result agree. Beacons move like other elements (`x`, `y`).

`align`: needs at least two selected elements and at least one movable; reference rectangle is the union of the bounds of all selected elements (locked ones count as reference but do not move). `left`: each movable element shifts by `U.left - bounds.left`; `right`, `top`, `bottom` analogous; `centerX`: shifts so its bounds centre equals the union centre. Shifts are applied to `x` or `y` only, rotation is not touched, results are not snapped, and elements stay inside the grid because the union lies inside the grid whenever its members do. No change returns the same state (no empty history entry; `applyCommand` already compares signatures).

`deleteMany`: removes all existing unlocked ids in one step, removes them from the selection.

`createMany` with `select: true` sets the selection to the added ids. Plan import keeps calling it without the flag.

### 4. Copies (`selection.ts`, pure)

`prepareCopies(document, sources, shift) -> { elements, skippedBeacons }`:

1. Sources are taken in document order. Beacons are skipped and counted (a beacon identity belongs to one placement; an unassigned copy would only produce `beacon-unassigned`). Alternative: copy them without identity as `duplicate` does for one element. Rejected for groups because a pasted row would add a visible error per beacon.
2. `shift` is `(k, k)` metres for the k-th paste of the same clipboard (k starts at 1), then clamped with the same rule as `clampGroupDelta` on the union of the sources, so a group at the border is not distorted. If no shift is possible, the copy lands on the original (overlap warning, user can move it; the pasted group is selected).
3. Each copy is a `structuredClone` with a new numeric id from `newElementIds(document, n)` (positive 53-bit safe integers, unique within document and batch, as `newElementId` today), `locked: false`, shifted `x`, `y`.
4. Anchors get `nextAnchorId` computed against the document plus the copies already prepared (`A<n>`).
5. Shelves: `layoutCode` and `productPositions` are removed (products bind to the original); if the shelf has a category code, the copy gets the lowest unused section of that code taking the document and prior copies into account (`shelfMetadataChanges`), so `category` and `meter` stay consistent. A shelf without category stays without.
6. All other fields (type, size, rotation, label, colour, accessAngle) are kept.

Paste dispatches `createMany` with `select: true`: one step, rejected as a whole when ids collide or 5000 elements would be exceeded (existing rule); the editor then shows `Limit von 5000 Elementen erreicht.` The clipboard is an in-memory ref of cloned elements `{ elements, pastes }` filled by copy; it lives as long as the editor component. Nothing is written to the system clipboard.

### 5. Shelf row templates (`shelfTemplates.ts`, pure)

```
type ShelfTemplateId = "gondola" | "wall" | "cooler";
interface ShelfTemplateParams { id; count: number; length: number; depth: number; orientation: "horizontal"|"vertical"; code: string; firstSection: number | null }
buildShelfRow(document, params, center: Point) -> { ok: true; elements: LayoutElement[] } | { ok: false; error: string }
```

| id | label | element type | rows | defaults count / length / depth |
|---|---|---|---|---|
| gondola | Gondel (zweiseitig) | `shelf` | 2, back to back, no gap | 4 / 3 m / 1 m |
| wall | Wandregal | `shelf` | 1 | 4 / 3 m / 1 m |
| cooler | Kühlregal | `cooler` | 1 | 4 / 3 m / 1 m |

The defaults are editor defaults chosen from the module sizes in existing layouts (3 m sections); they are not measurements of any store and the operator edits them.

Geometry, horizontal: module `i` (0 ≤ i < count) of row `r` has `x = x0 + i·length`, `y = y0 + r·depth`, `width = length`, `height = depth`, `rotation` 0. Vertical swaps axes: `x = x0 + r·depth`, `y = y0 + i·length`, `width = depth`, `height = length`. Footprint is `count·length × rows·depth` (swapped for vertical). `(x0, y0)` places the footprint centre at `center` (centre of the visible canvas in layout units), rounded to whole metres, then shifted to fit the grid. All modules keep `accessAngle: 90` like every new element today (TD-9).

Validation of parameters (returned as `error`, shown German, button stays enabled so the message is visible): `1 ≤ count·rows ≤ 60`; `0.5 ≤ length ≤ 10`; `0.5 ≤ depth ≤ 3`; footprint must fit the grid; `code`, when not empty, must match `^[1-9]\d{0,3}$` (the `category` rule of `validation.ts`); the section must stay ≤ 999.

Numbering (types `shelf` with a code only): the modules are numbered in creation order (row 0 along the line, then row 1). The first section is `firstSection` or, when empty, the lowest unused section of that code; every next module takes the lowest unused section greater than the previous one, where "used" includes the document's shelves of the same code (`shelfMetadata`). Each module gets `category: "CODE/SECTION"` and `meter: SECTION` through `shelfMetadataChanges`. An empty code writes neither (existing `metadata` warning remains until the operator assigns it). The cooler template never writes `category` or `meter`, because only `shelf` is addressed by the routing code today (open question 2).

Insertion: `createMany` with `select: true`, one step. The editor panel sits in the left column below "Vorlagen" with the heading "Regalreihen", labelled inputs, and an "Einfügen" button; tool switches to select.

Alternative considered: reuse EP-13's `floorplanRepeat.ts`. Rejected: it works on a line drawn on an underlay with gap and calibration inputs and does not exist yet; coupling would make this change wait for EP-13. The two helpers solve different input (point + count versus line + length).

### 6. Multi-selection panel

Selection of two or more replaces the inspector body with: heading `N Elemente ausgewählt`, six align buttons (accessible names `Links ausrichten`, `Horizontal zentrieren`, `Rechts ausrichten`, `Oben ausrichten`, `Vertikal zentrieren`, `Unten ausrichten`), `Kopieren`, `Duplizieren`, `Löschen`, `Auswahl aufheben`. The left column gets `Kopieren` and `Einfügen` buttons next to the shortcuts hint, so copy and paste do not depend on a keyboard. The existing single-element inspector is shown only for exactly one selected element. Validation list, save and publish are unchanged.

## Error cases

- Paste with an empty clipboard: message `Zwischenablage ist leer.`; copy with nothing selected: nothing happens.
- Group of only locked elements: move, align, delete do nothing and the message says `Gesperrte Elemente wurden nicht verändert.`
- Group copy skipped beacons: message `N Beacons wurden nicht kopiert.`
- Template error or limit: message from `buildShelfRow` or `Limit von 5000 Elementen erreicht.`; the document is unchanged.
- A cancelled pointer gesture (`onPointerCancel`) discards the preview as today.

## Risks

- `LayoutEditor.tsx` is a hot file for EP-12, EP-13, EP-14, EP-19, EP-20, EP-24, EP-54. Mitigation: logic in new files, small local edits, one lane (`editor`), rebase on merge.
- Group drag preview re-renders all elements per pointer move (as the single drag does for one). With 5000 elements this is the existing rendering cost; the task list includes a 500-element Playwright smoke check with a time limit measured on the CI runner, not a promised number.
- The document size limit of the backend is 1 MiB (`LayoutDocumentValidator.MAX_DOCUMENT_BYTES`), reached before 5000 large elements. The editor has no size check today; bulk operations make it easier to reach. Not solved here (open question 5).
- Existing validation (`validateLayout`) is quadratic in the number of fixtures for overlaps; pasting 60 modules is fine, nothing is changed.

## Migration

None. Stored layouts do not change; old drafts open as before. `selectedIds` exists only in memory.

## Open questions for the team

1. Single-element Ctrl+D (`duplicate`) keeps the copied `category`, which creates `shelf-address-duplicate`. Should it use the same fresh-address rule as paste? Changing it alters an existing tested behaviour (`editor-edge-cases.test.ts`), so this change leaves it.
2. Should the "Kühlregal" template create `cooler` (drawn only, no product address) or `shelf` with a cooler colour so products in chilled units are routable?
3. `accessAngle` of 90 for all modules: for back-to-back gondolas the open side differs per row. Meaning of the angle is TD-9; the templates follow the current editor default.
4. Are 3 m × 1 m modules right for the pilot store? The defaults are placeholders until a real plan exists.
5. Should the editor warn when the serialised layout approaches the backend limit of 1 MiB?
